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

if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--self-test" {
    let tabs = ["Player", "Library", "Queue", "Setup"]
    let cases: [(String, [String], String, Bool)] = [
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
    let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }
    let result = readiness(lines, heading: heading)
    if result.ready { print("Capture ready: \(heading)"); exit(0) }
    print("Capture not ready: heading=\(heading), headingCount=\(result.count), tabs=\(result.tabs)")
    print("Recognized lines: \(lines)")
    exit(1)
} catch {
    print("Capture recognition failed: \(error)")
    exit(1)
}
