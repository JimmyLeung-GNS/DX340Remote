import SwiftUI
import WatchConnectivity

/// The reader needs a verified playback sample and read-only file access.
/// Playback controls and the transport are deliberately outside this interface.
@MainActor protocol WatchLyricSource: AnyObject {
    var authorized: Bool { get }
    var watchStateVerified: Bool { get }
    var state: [String: Any] { get }
    var stateSampleId: String { get }
    var stateAgeMs: Int64? { get }
    var mangoTime: MangoTimerReading? { get }
    var mangoCueAnchor: WatchCueAnchor? { get }
    var lyricPlayer: String { get }
    var readerLink: WatchReaderLink { get }
    var readerRetrying: Bool { get }
    func readLocalFile(_ key: String, owner: UUID, reply: @escaping ([String: Any]) -> Void)
    func cancelLyrics(for owner: UUID?)
}

extension WatchLyricSource {
    func readerPage(for track: WatchLyricTrack) -> WatchReaderPage {
        WatchReaderPage(track: track, player: lyricPlayer, opening: readerLink, sample: stateSampleId)
    }
}

extension RemoteConnection: WatchLyricSource {
    var lyricPlayer: String { connectionSetup["coverScope"] as? String ?? "" }
    func readLocalFile(_ key: String, owner: UUID, reply: @escaping ([String: Any]) -> Void) {
        readLyrics(key, musicFile: true, owner: owner, reply: reply)
    }
}

/// Receive only while this reader is visible on an approved, awake Watch.
/// Use an immediate reply so old documents never queue for later delivery.
@MainActor
final class WatchLyricInbox: NSObject, WCSessionDelegate {
    static let shared = WatchLyricInbox()
    private var owner: UUID?
    private var receive: ((Data) -> Bool)?

    // Start the session while the player is visible. Messages are still
    // rejected unless the matching reader is actually open.
    func prepare() {
        #if DEBUG && targetEnvironment(simulator)
        if WatchReaderCapture.enabled { return }
        #endif
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        if session.activationState == .notActivated { session.activate() }
    }

    func open(_ id: UUID, receive: @escaping (Data) -> Bool) {
        prepare()
        owner = id
        self.receive = receive
    }

    func close(_ id: UUID) {
        if id == owner { owner = nil; receive = nil }
    }

    #if DEBUG && targetEnvironment(simulator)
    func offerFixture(_ bytes: Data) -> Bool {
        WatchReaderCapture.enabled && receive?(bytes) == true
    }
    #endif

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {}

    nonisolated func session(_ session: WCSession, didReceiveMessageData messageData: Data,
                             replyHandler: @escaping (Data) -> Void) {
        Task { @MainActor [weak self] in
            replyHandler(Data([self?.receive?(messageData) == true ? 1 : 0]))
        }
    }
}

struct WatchLyricsView: View {
    let connection: any WatchLyricSource
    let page: WatchReaderPage
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var lastConfirmed: WatchLyricTrack?
    private var status: WatchReaderPage.Status {
        if phase == .inactive { return .dimmed }
        guard phase == .active else { return .closed }
        return page.status(link: connection.readerLink, player: connection.lyricPlayer,
                           authorized: connection.authorized, verified: connection.watchStateVerified,
                           sample: connection.stateSampleId, retrying: connection.readerRetrying,
                           state: connection.state)
    }

    var body: some View {
        // Compare with the most recent song, even after a buffering gap.
        // The sheet's original track alone cannot protect a second change.
        let status = self.status
        let live = status == .ready ? (lastConfirmed ?? page.track).reader(for: connection.state) : nil
        let link = connection.readerLink
        NavigationStack {
            Group {
                if let live {
                    WatchReaderSession(connection: connection, link: link, track: live,
                                       changed: live != page.track || link != page.opening)
                        .id(link.lease)
                } else if status == .dimmed {
                    Text("Lyrics paused").font(.caption)
                } else {
                    ProgressView(status == .waiting ? "Reconnecting…" : "Checking player…")
                }
            }
            .privacySensitive()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color(white: 0.18), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close lyrics")
                }
            }
        }
        .onChange(of: live, initial: true) { _, latest in
            if let latest { lastConfirmed = latest }
        }
        .task(id: status) {
            switch status {
            case .ready, .dimmed: return
            case .closed: dismiss()
            case .waiting, .checking:
                // Only the native connection may reconnect. Never issue a
                // control, scan, or iPhone transfer to keep this sheet alive.
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                if !Task.isCancelled, self.status == status { dismiss() }
            }
        }
    }
}

/// A choice can survive its file handle arriving late, but cannot move
/// between links, even if a disconnect and new grant render in one frame.
private struct WatchReaderSession: View {
    let connection: any WatchLyricSource
    let link: WatchReaderLink
    let track: WatchLyricTrack
    let changed: Bool
    @State private var phoneChoice: WatchLyricTrack.PhoneChoice?

    var body: some View {
        WatchSongReader(connection: connection, link: link, track: track, changed: changed,
                        phoneChoice: $phoneChoice)
            .id(track.readerID)
            .onChange(of: track) { _, latest in
                if phoneChoice?.lyrics(for: latest) == nil { phoneChoice = nil }
            }
    }
}

/// A new recording gets fresh request ownership, inbox, scroll and timing state.
private struct WatchSongReader: View {
    let connection: any WatchLyricSource
    let link: WatchReaderLink
    let track: WatchLyricTrack
    let changed: Bool
    @Binding var phoneChoice: WatchLyricTrack.PhoneChoice?
    @Environment(\.scenePhase) private var phase
    @State private var owner = UUID()
    @State private var attempt = 0
    @State private var document: WatchLyrics?
    @State private var timing = WatchLyricTiming()
    @State private var reading = false
    @State private var open = false
    @State private var confirmed: WatchLyricTrack?
    @State private var retryDelay = 0
    @State private var notice = ""

    private var current: Bool {
        guard open, phase == .active, connection.readerLink == link,
              connection.authorized, connection.watchStateVerified else { return false }
        let expected = confirmed ?? track
        return expected.matches(connection.state) || expected.acceptsFileCompletion(connection.state)
    }

    var body: some View {
        VStack(spacing: 2) {
            if current, track.source == "com.ibasso.music" {
                WatchElapsedTime(connection: connection)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("watch-lyrics-elapsed")
            }
            if current, let document, document.matches(connection.state) {
                WatchVerseView(document: document, connection: connection, timing: $timing)
                    .id(document.key)
            } else if current {
                ScrollView {
                    VStack(spacing: 10) {
                        if reading { ProgressView("Checking Music…") }
                        if !notice.isEmpty {
                            Text(notice).font(.footnote).foregroundStyle(.secondary)
                        }
                        if track.clock != nil {
                            Image(systemName: "iphone.and.arrow.forward").foregroundStyle(Color.watchAccent)
                            Text("On iPhone, open Lyrics options and tap Send to Apple Watch.")
                                .font(.footnote)
                        }
                        if track.file != nil && !reading {
                            Button("Try Music again", action: readFile)
                        }
                    }.multilineTextAlignment(.center)
                }
            } else {
                Text("Checking player…").font(.caption)
            }
        }
        .navigationTitle(document?.fromPhone == true ? "iPhone" : "Lyrics")
        .onChange(of: track.clock) { _, _ in
            if open { bindClock() }
        }
        .task(id: attempt) {
            if !open {
                open = true
                guard current else { return }
                bindClock()
            }
            guard current, track.file != nil, document == nil else { return }
            // Let separately arriving queue/metadata changes settle. Only retry
            // a busy local request; a miss must not loop or wake another app.
            reading = true
            let delay = attempt == 0 ? (changed ? 700 : 0) : retryDelay
            if delay > 0 {
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
            }
            guard !Task.isCancelled, current, document == nil else { return }
            readFile()
        }
        .onDisappear { close() }
    }

    // Keep the existing file request, scroll and timing when a clock arrives
    // late. The inbox must still validate a transfer against that exact clock.
    private func bindClock() {
        guard current, let live = WatchLyricTrack(connection.state), live.clock != nil else { return }
        confirmed = live
        if let choice = phoneChoice?.lyrics(for: live) { show(choice) }
        WatchLyricInbox.shared.open(owner) { data in
            guard current, live.matches(connection.state),
                  let choice = WatchLyricTrack.PhoneChoice(transfer: data, state: connection.state),
                  let incoming = choice.lyrics(for: live) else { return false }
            phoneChoice = choice
            show(incoming)
            return true
        }
    }

    private func close() {
        WatchLyricInbox.shared.close(owner)
        open = false
        document = nil
        if reading { reading = false; connection.cancelLyrics(for: owner) }
    }

    private func show(_ lyrics: WatchLyrics) {
        timing = WatchLyricTiming(document: lyrics, state: connection.state, player: connection.lyricPlayer)
        document = lyrics
    }

    private func readFile() {
        guard current, document == nil, let key = track.file else { return }
        reading = true
        notice = ""
        connection.readLocalFile(key, owner: owner) { reply in
            guard current else { return }
            reading = false
            guard document == nil else { return }
            if let value = WatchLyrics(reply: reply, state: connection.state) {
                show(value)
            } else if changed, let delay = WatchLyricTrack.retryDelay(reply, after: attempt) {
                reading = true
                retryDelay = delay
                attempt += 1
            } else {
                notice = WatchLyricTrack.readNotice(reply["code"] as? String)
            }
        }
    }
}

private struct WatchVerseView: View {
    let document: WatchLyrics
    let connection: any WatchLyricSource
    @Binding var timing: WatchLyricTiming
    @State private var follow = true
    @State private var adjusting = false
    @State private var current: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Schedule: Equatable {
        let sample: String
        let anchor: WatchCueAnchor?
        let document: WatchLyrics
        let earlierMs: Int
    }

    var body: some View {
        let schedule = Schedule(sample: connection.stateSampleId, anchor: connection.mangoCueAnchor,
                                document: document, earlierMs: timing.earlierMs)
        ScrollViewReader { reader in
            VStack(spacing: 4) {
                if document.timed {
                    if adjusting {
                        WatchTimingControls(timing: $timing) { adjusting = false }
                    } else {
                        HStack(spacing: 4) {
                            Button {
                                follow.toggle()
                                if follow, let current { reader.scrollTo(current, anchor: .center) }
                            } label: {
                                Label(follow ? "Following" : "Follow", systemImage: follow ? "waveform" : "scope")
                                    .frame(minHeight: 32)
                            }
                            .accessibilityHint(follow ? "Pause automatic scrolling" : "Return to the current line")
                            Button {
                                follow = true
                                adjusting = true
                                if let current { reader.scrollTo(current, anchor: .center) }
                            } label: {
                                Image(systemName: "timer").frame(width: 36, height: 32)
                            }
                            .accessibilityLabel("Lyric timing")
                            .accessibilityValue(timing.label)
                        }
                        .font(.caption2)
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.watchAccent)
                    }
                }
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(document.lines.indices, id: \.self) { i in
                            let line = document.lines[i]
                            if !line.text.isEmpty {
                                Text(verbatim: line.text)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(current == i ? Color.watchAccent :
                                                        (current == nil ? Color.primary : Color.secondary))
                                    .multilineTextAlignment(.center)
                                    .accessibilityAddTraits(current == i ? .isSelected : [])
                                    .fixedSize(horizontal: false, vertical: true)
                                    .id(i)
                            }
                        }
                    }.padding(.vertical, 10)
                }
            }
            .onChange(of: current, initial: true) { before, index in
                guard follow, let index else { return }
                let adjacent = before.map { $0 + 1 == index } ?? false
                withAnimation(reduceMotion || !adjacent ? nil : .easeOut(duration: 0.15)) {
                    reader.scrollTo(index, anchor: .center)
                }
            }
            .onChange(of: adjusting) { _, _ in
                if let current { reader.scrollTo(current, anchor: .center) }
            }
            .task(id: schedule) {
                while !Task.isCancelled, schedule.sample == connection.stateSampleId {
                    let cue = document.cue(state: connection.state, ageMs: connection.stateAgeMs,
                                           earlierMs: schedule.earlierMs, anchor: schedule.anchor)
                    current = cue.index
                    guard let wait = cue.waitMs else { return }
                    do {
                        try await Task.sleep(for: .milliseconds(wait), tolerance: .milliseconds(5))
                    } catch { return }
                }
            }
        }
    }
}

private extension WatchLyricTiming {
    var label: String {
        if earlierMs == 0 { return "0 s" }
        let seconds = String(format: "%.2f", Double(abs(earlierMs)) / 1000)
        return seconds + (earlierMs > 0 ? " s earlier" : " s later")
    }
}

private struct WatchTimingControls: View {
    @Binding var timing: WatchLyricTiming
    let done: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Button("Earlier") { timing.set(timing.earlierMs + WatchLyricTiming.step) }
                    .disabled(timing.earlierMs == WatchLyricTiming.range.upperBound)
                    .accessibilityHint("Show the words a quarter second earlier")
                Button("Later") { timing.set(timing.earlierMs - WatchLyricTiming.step) }
                    .disabled(timing.earlierMs == WatchLyricTiming.range.lowerBound)
                    .accessibilityHint("Show the words a quarter second later")
            }
            .controlSize(.small)
            HStack(spacing: 4) {
                Button { timing.set(0) } label: {
                    Text(timing.label).monospacedDigit().frame(maxWidth: .infinity, minHeight: 32)
                }
                .accessibilityLabel("Reset lyric timing")
                .accessibilityValue(timing.label)
                Button(action: done) {
                    Image(systemName: "checkmark").frame(width: 36, height: 32)
                }
                .foregroundStyle(Color.watchAccent)
                .accessibilityLabel("Done")
            }
            .buttonStyle(.plain)
        }
        .font(.caption2)
    }
}

#if DEBUG
#Preview("Lyrics") {
    let key = String(repeating: "a", count: 64)
    let connection = RemoteConnection()
    let _ = connection.state = ["source": "com.ibasso.music", "sourceEpoch": "preview",
                                "musicLyricsKey": key, "playbackState": 2, "playing": false,
                                "position": 4_500, "duration": 90_000]
    if let doc = WatchLyrics(reply: ["key": key, "format": "music-lrc", "excerpt": false,
                                     "text": "[00:00]One\n[00:04]Two\n[00:08]Three"], state: connection.state) {
        WatchVerseView(document: doc, connection: connection, timing: .constant(WatchLyricTiming()))
    }
}
#endif
