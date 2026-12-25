import SwiftUI
import WatchConnectivity

/// Receive only while this reader is visible on an approved, awake Watch.
/// Use an immediate reply so old documents never queue for later delivery.
@MainActor
final class WatchLyricInbox: NSObject, WCSessionDelegate {
    static let shared = WatchLyricInbox()
    private var owner: UUID?
    private var receive: ((Data) -> Bool)?

    func open(_ id: UUID, receive: @escaping (Data) -> Bool) {
        guard WCSession.isSupported() else { return }
        owner = id
        self.receive = receive
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func close(_ id: UUID) {
        if id == owner { owner = nil; receive = nil }
    }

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
    struct Track: Identifiable, Equatable {
        let id = UUID()
        let clock: String?
        let file: String?
        init?(_ state: [String: Any]) {
            clock = WatchLyrics.clockKey(state)
            file = WatchLyrics.fileKey(state)
            if clock == nil && file == nil { return nil }
        }
        func matches(_ state: [String: Any]) -> Bool {
            clock == WatchLyrics.clockKey(state) && file == WatchLyrics.fileKey(state)
        }
    }

    let connection: RemoteConnection
    let track: Track
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var document: WatchLyrics?
    @State private var reading = false
    @State private var open = false
    @State private var notice = ""

    private var current: Bool {
        open && phase == .active && connection.authorized && connection.watchStateVerified &&
            track.matches(connection.state)
    }

    var body: some View {
        NavigationStack {
            Group {
                if current, let document, document.matches(connection.state) {
                    WatchVerseView(document: document, connection: connection)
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
            .privacySensitive()
            .navigationTitle("Lyrics")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark", role: .cancel) { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .onAppear {
            guard !open else { return }
            open = true
            guard current else { dismiss(); return }
            if track.clock != nil {
                WatchLyricInbox.shared.open(track.id) { data in
                    guard current, let incoming = WatchLyrics(transfer: data, state: connection.state) else { return false }
                    document = incoming
                    return true
                }
            }
            if track.file != nil { readFile() }
        }
        .onChange(of: current) { _, active in
            if !active { close(); dismiss() }
        }
        .onDisappear { close() }
    }

    private func close() {
        WatchLyricInbox.shared.close(track.id)
        open = false
        document = nil
        if reading { reading = false; connection.cancelLyrics() }
    }

    private func readFile() {
        guard current, !reading, let key = track.file else { return }
        reading = true
        notice = ""
        connection.readLyrics(key, musicFile: true) { reply in
            guard current else { return }
            reading = false
            guard document == nil else { return }
            if let value = WatchLyrics(reply: reply, state: connection.state) {
                document = value
            } else {
                switch reply["code"] as? String {
                case "UI_BUSY", "SOURCE_BUSY": notice = "Player busy. Try again."
                case "SOURCE_TIMEOUT": notice = "Player didn’t reply."
                default: notice = "No matching LRC in Music."
                }
            }
        }
    }
}

private struct WatchVerseView: View {
    let document: WatchLyrics
    let connection: RemoteConnection
    @State private var follow = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: document.timed ? 0.5 : 60)) { _ in
            let current = document.current(state: connection.state, ageMs: connection.stateAgeMs)
            ScrollViewReader { reader in
                VStack(spacing: 3) {
                    if document.timed {
                        Button {
                            follow.toggle()
                            if follow, let current { reader.scrollTo(current, anchor: .center) }
                        } label: {
                            Label(follow ? "Following" : "Follow", systemImage: follow ? "waveform" : "scope")
                                .font(.caption2)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.watchAccent)
                        .accessibilityHint(follow ? "Pause automatic scrolling" : "Return to the current line")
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
                    withAnimation(reduceMotion || before == nil ? nil : .easeInOut(duration: 0.24)) {
                        reader.scrollTo(index, anchor: .center)
                    }
                }
            }
        }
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
        WatchVerseView(document: doc, connection: connection)
    }
}
#endif
