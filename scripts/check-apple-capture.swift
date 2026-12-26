import Foundation
import Vision

// Evidence readiness only: this does not exercise navigation, Bluetooth or playback.
func readiness(_ rawLines: [String], heading rawHeading: String) -> (ready: Bool, count: Int, tabs: Bool) {
    let heading = rawHeading.lowercased()
    let lines = rawLines.map { $0.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }
    // Vision reads the adjacent volume icon as a bullet in the observed fixture.
    // Accept only those specific control-label spellings; navigation titles stay exact.
    let allowed = heading == "volume up" ? [heading, "• " + heading, "· " + heading, "» " + heading] : [heading]
    let songs = heading == "songs-result" || heading == "songs-empty"
    let playlist = heading == "playlist-actions"
    let count = lines.filter {
        if songs { return $0 == "songs" }
        if playlist { return $0 == "evening mix" }
        return allowed.contains($0)
    }.count
    let requiredCount = songs || playlist || ["dx340", "volume up", "playlists"].contains(heading) ? 1 : 2
    let tabs = ["player", "library", "queue", "setup"].allSatisfy { lines.contains($0) }
    if ["music-partial", "music-waiting", "music-return"].contains(heading) {
        // Ignore punctuation in extensions, the storage separator and the
        // reconnecting ellipsis. Titles, actions and tab labels stay exact.
        let labels = lines.map { $0.filter(\.isLetter) }
        let first = labels.contains("ambercoastflac") && labels.contains("bluehazewav")
        // Vision can join the leading folder icon to this button as a bullet.
        // Do not strip arbitrary punctuation from actions, titles or tabs.
        let expand = lines.contains("show entire folder") || lines.contains("• show entire folder")
        let partial = expand && labels.contains("nighttrainflac")
        // Vision sometimes reads the antenna as "((p))". Require the actual
        // instruction as well. Neither a single icon nor connecting text can
        // substitute for an interrupted folder with both rows intact.
        let reconnecting = lines.contains {
            ["reconnecting", "reconnecting…", "reconnecting...", "((p)) reconnecting..."].contains($0)
        }
        let instruction = lines.contains("choose a song once your player reconnects.")
        let waiting = reconnecting || instruction
        let restored = labels.contains("internalstoragemusic")
        let content: Bool
        switch heading {
        case "music-partial": content = partial && !waiting && !first
        case "music-waiting": content = first && reconnecting && instruction && !partial && !restored
        default: content = first && restored && !waiting && !partial
        }
        let titleCount = lines.filter { $0 == "harbor sessions" }.count
        return (tabs && titleCount == 1 && content, titleCount, tabs)
    }
    if heading == "apple-return" {
        // The ordinary tabs also say Library. Only this empty recovery screen
        // offers a fresh Albums read alongside three other destinations.
        let titleCount = lines.filter { $0 == "library" }.count
        let otherSections = ["playlists", "artists", "songs"].allSatisfy { name in
            // The simulator's note icon is sometimes read as a lowercase
            // d. Match that exact Songs row only on the expired Albums page.
            if name == "songs" && lines.contains("page expired. reload albums.") &&
                lines.contains("d songs") { return true }
            // Vision can include a musical icon or chevron beside a row.
            return lines.contains { line in
                line == name || (line.count <= name.count + 4 &&
                    line.filter(\.isLetter) == name)
            }
        }
        let content = lines.contains("open albums") && lines.contains("other downloads") &&
            otherSections && !lines.contains("play from start") && !lines.contains("shuffle")
        return (tabs && titleCount == 2 && content, titleCount, tabs)
    }
    if heading == "lyrics-save" {
        let cues = ["blue water", "open channel", "first light"].filter { lines.contains($0) }
        // "Saved version" is in the song. It can be visible even after a
        // failed save. Require independent evidence from the reader too.
        let saved = lines.contains { $0.contains("saved on this phone") || $0.contains("offline") }
        let failed = lines.contains { $0.contains("update saved lyrics") || $0.contains("check space") }
        return (saved && !failed && lines.contains("night crossing") && lines.contains("saved version") && !cues.isEmpty, cues.count, tabs)
    }
    if heading == "lyrics-reopen" {
        let controls = ["send to apple watch", "remove offline copy"].filter { label in
            lines.contains { $0.contains(label) }
        }
        let claimedDelivery = lines.contains { $0.contains("lyrics opened on your watch") }
        return (!claimedDelivery && lines.contains("night crossing") && controls.count == 2 && lines.contains("lyrics options"), controls.count, tabs)
    }
    if heading.hasPrefix("watch-") {
        let markers = ["watch-start": "paper boats", "watch-changed": "signal fires",
                       "watch-offer": "saved version", "watch-next": "morning bell",
                       "watch-recovered": "return trip", "watch-raised": "daybreak"]
        let present = markers.values.filter { lines.contains($0) }
        let joined = lines.joined(separator: " ")
        let expired = joined.contains("last 06:50")
        let missing = joined.contains("no matching lrc in music")
        if heading == "watch-waiting" || heading == "watch-dimmed" {
            let old = ["00:04", "06:50", "09:54", "ocean air", "sunrise", "early light", "blue sky"]
                .contains { joined.contains($0) }
            let message = heading == "watch-waiting" ? "reconnecting" : "checking player"
            return (joined.contains(message) && !old && !missing && present.isEmpty, present.count, false)
        }
        if heading == "watch-missing" {
            let prior = ["blue water", "open channel", "last marker"].contains { joined.contains($0) }
            return (missing && !prior && !expired && present.isEmpty, present.count, false)
        }
        guard let expected = markers[heading] else { return (false, 0, tabs) }
        let longSong = heading == "watch-changed" || heading == "watch-offer"
        let elapsed = longSong ? expired && !joined.contains("09:54") :
            !expired && joined.contains("00:04")
        return (!missing && elapsed && present.count == 1 && present.first == expected, present.count, false)
    }
    if heading == "lyrics-switch-away" || heading == "lyrics-switch-back" {
        let loading = lines.contains { $0.contains("reading") && $0.contains("from music") }
        let old = lines.contains("glass harbor")
        let next = lines.contains("night crossing")
        let cues = ["first light", "blue water", "signal fires"].filter { lines.contains($0) }
        let invalid = ["cancelled file", "open lyrics again", "open current lyrics"]
            .contains { lines.joined(separator: " ").contains($0) }
        if heading == "lyrics-switch-away" {
            return (loading && old && !next && cues.isEmpty && !invalid, cues.count, tabs)
        }
        return (!loading && !old && next && cues.contains("blue water") && cues.count >= 2 && !invalid,
                cues.count, tabs)
    }
    if heading == "lyrics-change" {
        // The reader must replace the first file without a second tap.
        let cues = ["first light", "blue water", "signal fires", "open channel", "last marker"].filter { lines.contains($0) }
        let old = ["glass harbor", "paper boats", "city lights"].contains { lines.contains($0) }
        let expired = lines.contains { $0.contains("last 6:50") } &&
            lines.contains { $0.contains("timed") } && !lines.contains { $0.contains("synced") }
        return (!old && expired && lines.contains("night crossing") && cues.contains("signal fires") && cues.count >= 2, cues.count, tabs)
    }
    if heading == "lyrics-reader" {
        // This full-screen route replaces the tabs. Match two actual cues.
        let cues = ["paper boats", "city lights", "before dawn", "river stones"].filter { lines.contains($0) }
        return (lines.contains("glass harbor") && cues.count >= 2, cues.count, tabs)
    }
    if heading == "volume-player" || heading == "player-detail" {
        // Vision can group the blue speaker with the label. Allow only
        // spellings seen in the simulator. "Last volume" is a stale state.
        let labels = ["volume", "<)) volume", "()) volume"]
        let controls = lines.filter { labels.contains($0) }
        let expected = heading == "volume-player"
            ? lines.contains("wired headphones") && lines.contains("30")
            : lines.contains("glass harbor") && lines.contains("studio sample")
        return (tabs && !controls.isEmpty && expected, controls.count, tabs)
    }
    // The new collection screen shows Playlists in the title bar and
    // Library only in the tab bar. Require its unique fixture row as well.
    let content: Bool
    switch heading {
    case "playlist-actions":
        // Vision can place the leading play or shuffle symbol in the same
        // text observation. Both full labels and an actual row are required.
        func button(_ label: String) -> Bool {
            lines.contains { $0 == label || ($0.hasSuffix(" " + label) && $0.count <= label.count + 3) }
        }
        content = button("play from start") && button("shuffle") && lines.contains("silver moon")
    case "songs-result":
        content = lines.contains("silver moon") && lines.contains("silver lake") &&
            !lines.contains("no downloaded songs found.")
    case "songs-empty":
        content = lines.contains("no downloaded songs found.") && !lines.contains("silver moon")
    case "playlists": content = lines.contains("color bars")
    default: content = true
    }
    return (count >= requiredCount && tabs && content, count, tabs)
}

// Vision's origin is at the lower left. A frame with observations only
// in the status bar can qualify for one native simulator relaunch. This
// is never a passing frame, even when the previous capture was ready.
func statusBarOnly(_ bounds: [CGRect]) -> Bool {
    !bounds.isEmpty && bounds.allSatisfy { $0.minY >= 0.90 }
}

if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--self-test" {
    let tabs = ["Player", "Library", "Queue", "Setup"]
    let folder = ["Harbor Sessions", "Amber Coast.flac", "Blue Haze.wav"]
    let partial = ["Harbor Sessions", "Night Train.flac", "Show entire folder"]
    let withIcon = ["Harbor Sessions", "Night Train.flac", "• Show entire folder"]
    let storage = ["Internal storage · Music"]
    let instruction = ["Choose a song once your player reconnects."]
    let waiting = ["Reconnecting…"] + instruction
    let recovered = ["Library", "Open Albums", "Other downloads", "Playlists", "Artists", "Songs"]
    let expired = ["Library", "Page expired. Reload Albums.", "Open Albums", "Other downloads"]
    let rendered = expired + ["= Playlists", "& Artists", "d Songs"]
    let cases: [(String, [String], String, Bool)] = [
        ("leaving local read", ["Glass Harbor", "Reading .lrc from Music"], "lyrics-switch-away", true),
        ("not reading", ["Glass Harbor", "Add lyrics"], "lyrics-switch-away", false),
        ("already changed", ["Glass Harbor", "Reading .lrc from Music", "Blue water"], "lyrics-switch-away", false),
        ("returned local read", ["Night Crossing", "Blue water", "Signal fires"], "lyrics-switch-back", true),
        ("cancelled file", ["Night Crossing", "Blue water", "Signal fires", "Cancelled file"], "lyrics-switch-back", false),
        ("old title", ["Glass Harbor", "Night Crossing", "Blue water", "Signal fires"], "lyrics-switch-back", false),
        ("needs reopening", ["Night Crossing", "Open current lyrics", "Blue water", "Signal fires"], "lyrics-switch-back", false),
        ("reader", ["Glass Harbor", "Paper boats", "City lights"], "lyrics-reader", true),
        ("changed reader", ["Night Crossing", "Signal fires", "Blue water", "Timed", "Last 6:50"], "lyrics-change", true),
        ("mixed reader", ["Night Crossing", "Signal fires", "Blue water", "City lights", "Timed", "Last 6:50"], "lyrics-change", false),
        ("wrong cue", ["Night Crossing", "First light", "Blue water", "Timed", "Last 6:50"], "lyrics-change", false),
        ("old reader", ["Glass Harbor", "Signal fires", "Blue water", "Timed", "Last 6:50"], "lyrics-change", false),
        ("old clock", ["Night Crossing", "Signal fires", "Blue water", "Synced", "Timed", "Last 6:50"], "lyrics-change", false),
        ("before expiry", ["Night Crossing", "Signal fires", "Blue water", "Timed", "6:50"], "lyrics-change", false),
        ("saved", ["Night Crossing", "Saved version", "Blue water", "Music folder · Offline · Timed"], "lyrics-save", true),
        ("choice only", ["Night Crossing", "Saved version", "Blue water"], "lyrics-save", false),
        ("failed save", ["Night Crossing", "Saved version", "Blue water", "Offline", "Couldn’t update saved lyrics. Check space"], "lyrics-save", false),
        ("other version", ["Night Crossing", "First light", "Blue water"], "lyrics-save", false),
        ("offline", ["Night Crossing", "Lyrics options", "Remove offline copy", "Send to Apple Watch"], "lyrics-reopen", true),
        ("no simulated acknowledgement", ["Night Crossing", "Lyrics options", "Remove offline copy", "Send to Apple Watch", "Lyrics opened on your Watch."], "lyrics-reopen", false),
        ("unsaved", ["Night Crossing", "Lyrics options", "Save offline", "Send to Apple Watch"], "lyrics-reopen", false),
        ("first watch song", ["00:04", "Paper boats"], "watch-start", true),
        ("watch changed", ["Last 06:50", "Signal fires", "Blue water"], "watch-changed", true),
        ("watch mixing", ["Last 06:50", "Paper boats", "Signal fires"], "watch-changed", false),
        ("stale shown as live", ["06:50", "Signal fires"], "watch-changed", false),
        ("stale replaced with end", ["09:54", "Signal fires"], "watch-changed", false),
        ("chosen words", ["Last 06:50", "Saved version"], "watch-offer", true),
        ("old reply", ["Last 06:50", "Signal fires"], "watch-offer", false),
        ("missing file", ["00:04", "No matching LRC", "in Music."], "watch-missing", true),
        ("stale choice on miss", ["No matching LRC in Music.", "Saved version"], "watch-missing", false),
        ("old lines on miss", ["No matching LRC in Music.", "Open channel"], "watch-missing", false),
        ("busy is not missing", ["Checking Music…"], "watch-missing", false),
        ("next song", ["00:04", "Morning bell"], "watch-next", true),
        ("old time", ["Last 06:50", "Morning bell"], "watch-next", false),
        ("late reply", ["00:04", "Morning bell", "Saved version"], "watch-next", false),
        ("link lost", ["Reconnecting…"], "watch-waiting", true),
        ("old file during outage", ["Reconnecting", "Morning bell"], "watch-waiting", false),
        ("old clock during outage", ["Reconnecting", "00:04"], "watch-waiting", false),
        ("file reread", ["00:04", "Return trip"], "watch-recovered", true),
        ("old file after retry", ["00:04", "Morning bell"], "watch-recovered", false),
        ("waiting for wrist refresh", ["Checking player…"], "watch-dimmed", true),
        ("old file at wake", ["Checking player", "Return trip"], "watch-dimmed", false),
        ("old clock at wake", ["Checking player", "00:04"], "watch-dimmed", false),
        ("new file too early", ["Checking player", "Daybreak"], "watch-dimmed", false),
        ("next file after wrist refresh", ["00:04", "Daybreak"], "watch-raised", true),
        ("stale file at wrist return", ["00:04", "Return trip"], "watch-raised", false),
        ("fresh album choice", recovered + tabs, "apple-return", true),
        ("section icons", Array(recovered.prefix(3)) + ["• Playlists >", "Artists", "♪ Songs"] + tabs, "apple-return", true),
        ("joined music note", rendered + tabs, "apple-return", true),
        ("note needs the recovery message", rendered.filter { !$0.hasPrefix("Page expired") } + tabs, "apple-return", false),
        ("note on the wrong label", expired + ["Playlists", "d Artists", "Songs"] + tabs, "apple-return", false),
        ("wrong note prefix", expired + ["Playlists", "Artists", "x Songs"] + tabs, "apple-return", false),
        ("missing artists with note", rendered.filter { $0 != "& Artists" } + tabs, "apple-return", false),
        ("missing tabs with note", rendered + Array(tabs.dropLast()), "apple-return", false),
        ("note with playlist controls", rendered + ["Play from start"] + tabs, "apple-return", false),
        ("note is not a song result", rendered + tabs, "songs-result", false),
        ("no songs action", Array(recovered.dropLast()) + tabs, "apple-return", false),
        ("missing primary", recovered.filter { $0 != "Open Albums" } + tabs, "apple-return", false),
        ("missing navigation title", Array(recovered.dropFirst()) + tabs, "apple-return", false),
        ("only one section", ["Library", "Open Albums"] + tabs, "apple-return", false),
        ("still in a playlist", recovered + ["Shuffle"] + tabs, "apple-return", false),
        ("unavailable section", Array(recovered.dropLast()) + ["No Songs"] + tabs, "apple-return", false),
        ("partial folder", partial + tabs, "music-partial", true),
        ("folder icon joined to action", withIcon + tabs, "music-partial", true),
        ("different action", ["Harbor Sessions", "Night Train.flac", "• Show folder"] + tabs, "music-partial", false),
        ("unexpected action prefix", ["Harbor Sessions", "Night Train.flac", "? Show entire folder"] + tabs, "music-partial", false),
        ("icon without matching file", ["Harbor Sessions", "• Show entire folder"] + tabs, "music-partial", false),
        ("icon with incomplete navigation", withIcon + Array(tabs.dropLast()), "music-partial", false),
        ("icon while waiting", withIcon + ["Reconnecting…"] + tabs, "music-partial", false),
        ("icon is not a returned folder", withIcon + storage + tabs, "music-return", false),
        ("partial without action", Array(partial.prefix(2)) + tabs, "music-partial", false),
        ("partial without last page", ["Harbor Sessions", "Show entire folder"] + tabs, "music-partial", false),
        ("folder during retry", folder + waiting + tabs, "music-waiting", true),
        ("antenna during retry", folder + ["((p)) Reconnecting..."] + instruction + tabs, "music-waiting", true),
        ("retry without context", folder + ["((p)) Reconnecting..."] + tabs, "music-waiting", false),
        ("instruction alone", folder + instruction + tabs, "music-waiting", false),
        ("another status", folder + ["Still reconnecting..."] + instruction + tabs, "music-waiting", false),
        ("antenna after return", folder + storage + ["((p)) Reconnecting..."] + tabs, "music-return", false),
        ("instruction after return", folder + instruction + storage + tabs, "music-return", false),
        ("waiting with different rows", partial + waiting + tabs, "music-waiting", false),
        ("waiting before loss", folder + storage + tabs, "music-waiting", false),
        ("folder restored", folder + storage + tabs, "music-return", true),
        ("folder still loading", folder + ["Preparing folder…"] + tabs, "music-return", false),
        ("folder with no navigation", folder + storage, "music-return", false),
        ("folder still reconnecting", folder + storage + ["Reconnecting..."] + tabs, "music-return", false),
        ("folder missing first row", ["Harbor Sessions", "Blue Haze.wav"] + storage + tabs, "music-return", false),
        ("folder from other album", ["Harbor", "Amber Coast.flac", "Blue Haze.wav"] + storage + tabs, "music-return", false),
        ("wrong reader", ["Wrong", "Paper boats", "City lights"], "lyrics-reader", false),
        ("one cue only", ["Glass Harbor", "City lights"], "lyrics-reader", false),
        ("player scale", ["Volume", "30", "Wired headphones"] + tabs, "volume-player", true),
        ("player scale with speaker", ["<)) Volume", "30", "Wired headphones"] + tabs, "volume-player", true),
        ("slider speaker from Vision", ["()) Volume", "30", "Wired headphones"] + tabs, "volume-player", true),
        ("slider with a stale reading", ["()) Last volume", "30", "Wired headphones"] + tabs, "volume-player", false),
        ("slider with a different label", ["Any volume", "30", "Wired headphones"] + tabs, "volume-player", false),
        ("slider without a number", ["()) Volume", "0:30 / 3:21", "Wired headphones"] + tabs, "volume-player", false),
        ("slider with a different output", ["()) Volume", "30", "Speaker"] + tabs, "volume-player", false),
        ("slider without Setup", ["()) Volume", "30", "Wired headphones", "Player", "Library", "Queue"], "volume-player", false),
        ("different output", ["Volume", "30", "Speaker"] + tabs, "volume-player", false),
        ("wrong level", ["Volume", "36", "Wired headphones"] + tabs, "volume-player", false),
        ("missing control", ["30", "Wired headphones"] + tabs, "volume-player", false),
        ("missing navigation", ["Volume", "30", "Wired headphones"], "volume-player", false),
        ("player detail", ["Glass Harbor", "Studio Sample", "Volume"] + tabs, "player-detail", true),
        ("player speaker icon", ["Glass Harbor", "Studio Sample", "<)) Volume"] + tabs, "player-detail", true),
        ("alternate speaker icon", ["Glass Harbor", "Studio Sample", "()) Volume"] + tabs, "player-detail", true),
        ("unrelated volume label", ["Glass Harbor", "Studio Sample", "No Volume"] + tabs, "player-detail", false),
        ("speaker without track", ["Studio Sample", "<)) Volume"] + tabs, "player-detail", false),
        ("speaker without artist", ["Glass Harbor", "<)) Volume"] + tabs, "player-detail", false),
        ("speaker without tabs", ["Glass Harbor", "Studio Sample", "<)) Volume"], "player-detail", false),
        ("player without volume", ["Glass Harbor", "Studio Sample"] + tabs, "player-detail", false),
        ("observed icon prefix", ["DX340", "Synthetic volume UI", "• volume up"] + tabs, "volume up", true),
        ("plain control", ["Volume up"] + tabs, "volume up", true),
        ("middle dot control", ["· Volume up"] + tabs, "volume up", true),
        ("observed large disabled icon", ["» Volume up"] + tabs, "volume up", true),
        ("icon prefix cannot hide arbitrary text", ["» Not volume up"] + tabs, "volume up", false),
        ("arbitrary text prefix", ["Not volume up"] + tabs, "volume up", false),
        ("wrong control", ["Volume down"] + tabs, "volume up", false),
        ("incomplete screen", ["• volume up", "Player", "Library", "Queue"], "volume up", false),
        ("destination tab alone", tabs, "library", false),
        ("navigation and destination", ["Library"] + tabs, "library", true),
        ("playlist visible", ["Playlists", "Color bars"] + tabs, "playlists", true),
        ("playlist title only", ["Playlists", "Playlists"] + tabs, "playlists", false),
        ("playlist row only", ["Color bars"] + tabs, "playlists", false),
        ("playlist", ["Evening Mix", "Play from start", "Shuffle", "Silver Moon"] + tabs, "playlist-actions", true),
        ("playlist symbols", ["Evening Mix", "▶ Play from start", "⤨ Shuffle", "Silver Moon"] + tabs, "playlist-actions", true),
        ("playlist missing shuffle", ["Evening Mix", "Play from start", "Silver Moon"] + tabs, "playlist-actions", false),
        ("playlist first song only", ["Evening Mix", "Play first song", "Shuffle", "Silver Moon"] + tabs, "playlist-actions", false),
        ("playlist missing row", ["Evening Mix", "Play from start", "Shuffle"] + tabs, "playlist-actions", false),
        ("two filtered songs", ["Songs", "Silver Moon", "Silver Lake"] + tabs, "songs-result", true),
        ("songs heading only", ["Songs", "Songs"] + tabs, "songs-result", false),
        ("one filtered song missing", ["Songs", "Silver Lake"] + tabs, "songs-result", false),
        ("empty result", ["Songs", "No downloaded songs found."] + tabs, "songs-empty", true),
        ("miss is not a match", ["Songs", "No downloaded songs found."] + tabs, "songs-result", false),
        ("match is not a miss", ["Songs", "Silver Moon", "Silver Lake"] + tabs, "songs-empty", false),
        ("navigation prefix stays exact", ["• Library"] + tabs, "library", false),
        ("splash is not ready", ["DX340"], "dx340", false)
    ]
    for (name, lines, heading, expected) in cases {
        guard readiness(lines, heading: heading).ready == expected else {
            print("Capture readiness regression failed: \(name)"); exit(1)
        }
    }
    let clock = CGRect(x: 0.1, y: 0.95, width: 0.1, height: 0.02)
    let title = CGRect(x: 0.1, y: 0.88, width: 0.4, height: 0.06)
    guard statusBarOnly([clock]), !statusBarOnly([]),
          !statusBarOnly([clock, title]), !statusBarOnly([title]) else {
        print("Status bar classification failed"); exit(1)
    }
    print("4 status bar classification cases passed")
    print("\(cases.count) capture readiness regression cases passed"); exit(0)
}

guard CommandLine.arguments.count == 3 else { exit(2) }
let image = URL(fileURLWithPath: CommandLine.arguments[1])
let heading = CommandLine.arguments[2].lowercased()
do {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Vision's default 1/32 image height would discard native tab labels.
    request.minimumTextHeight = 0.005
    request.recognitionLanguages = ["en-US"]
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(url: image, options: [:]).perform([request])
    let observations = request.results ?? []
    let lines = observations.compactMap { $0.topCandidates(1).first?.string.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }
    let result = readiness(lines, heading: heading)
    if result.ready { print("Capture ready: \(heading)"); exit(0) }
    print("Capture not ready: heading=\(heading), headingCount=\(result.count), tabs=\(result.tabs)")
    print("Recognized lines: \(lines)")
    exit(statusBarOnly(observations.map(\.boundingBox)) ? 3 : 1)
} catch {
    print("Capture recognition failed: \(error)")
    exit(1)
}
