import SwiftUI

struct TrackLabel: View {
    let title: String
    let artist: String
    var body: some View {
        VStack(spacing: 0) {
            Text(title.isEmpty ? "No active track" : title)
                .font(.headline).lineLimit(2).minimumScaleFactor(0.85)
            if !artist.isEmpty {
                Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct PlaybackView: View {
    let player: WatchControls
    let action: (WatchControls.Action) -> Void
    let edit: (WatchControls.Volume) -> Void
    var connection: RemoteConnection? = nil

    var body: some View {
        VStack(spacing: 4) {
            TrackLabel(title: player.title, artist: player.artist)
            HStack(spacing: 4) {
                control(.previous, "backward.end.fill", "Previous track")
                control(player.playing ? .pause : .play, player.playing ? "pause.fill" : "play.fill",
                        player.playing ? "Pause" : (player.restarts ? "Play from start" : "Play"), primary: true)
                control(.next, "forward.end.fill", "Next track")
            }
            if let volume = player.volume {
                HStack(spacing: 4) {
                    control(.quieter, "minus", "Volume down")
                    if volume.canChooseLevel {
                        Button { edit(volume) } label: { reading(volume.current) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Set player volume")
                            .accessibilityValue("\(volume.current) of \(volume.range.upperBound)")
                            .accessibilityHint("Opens a slider to choose a level.")
                            .disabled(!player.allows(.quieter) && !player.allows(.louder))
                    } else {
                        reading(volume.current)
                    }
                    control(.louder, "plus", "Volume up")
                }
            } else if let level = player.reportedLevel {
                Label("Volume \(level) · Read only", systemImage: "speaker.wave.2.fill")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            HStack(spacing: 5) {
                Text(player.source + (player.playing ? " · Playing" : " · Paused"))
                    .accessibilityIdentifier("watch-source-state")
                if let connection, connection.watchStateVerified {
                    WatchElapsedTime(connection: connection)
                }
            }
            .font(.caption2).foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
    }

    private func reading(_ level: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "speaker.wave.2.fill").font(.caption2)
            Text("\(level)").font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(minWidth: 52, minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Volume \(level)")
    }

    private func control(_ command: WatchControls.Action, _ symbol: String, _ label: String,
                         primary: Bool = false) -> some View {
        let enabled = player.allows(command)
        return Button { action(command) } label: {
            Image(systemName: symbol)
                .font(.system(size: primary ? 22 : 17, weight: .semibold))
                .frame(width: primary ? 52 : 44, height: primary ? 52 : 44)
                .foregroundStyle(primary ? Color.black : Color.white)
                .background(primary ? Color.watchAccent : Color(white: 0.17), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

struct WatchElapsedTime: View {
    let connection: any WatchLyricSource
    @State private var label = ""

    var body: some View {
        let mango = connection.state["source"] as? String == "com.ibasso.music"
        let text = mango ? WatchPlaybackTime.mangoLabel(state: connection.state, reading: connection.mangoTime) : label
        Text(verbatim: text)
            .monospacedDigit()
            .fixedSize()
            .accessibilityLabel("Elapsed time")
            .accessibilityValue(text == "–:––" ? "Mango timer unavailable" : text)
            .accessibilityHidden(text.isEmpty)
            .task(id: connection.stateSampleId) {
                guard !mango else { label = ""; return }
                let sample = connection.stateSampleId
                while !Task.isCancelled, connection.authorized, connection.watchStateVerified,
                      sample == connection.stateSampleId {
                    let time = WatchPlaybackTime(state: connection.state, ageMs: connection.stateAgeMs)
                    label = time.map { ($0.rate > 0 ? "≈" : "") + $0.elapsed } ?? ""
                    guard let wait = time?.nextSecondMs else { return }
                    do { try await Task.sleep(for: .milliseconds(wait)) } catch { return }
                }
            }
    }
}

/// Edits are local until Set. A crown turn, a past gesture, closing the
/// sheet or lowering the wrist never issues an adjustment by itself.
struct VolumeEditor: View {
    let volume: WatchControls.Volume
    let setLevel: (Int, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var proposed: Double
    @State private var confirm = false

    init(volume: WatchControls.Volume, setLevel: @escaping (Int, Bool) -> Void) {
        self.volume = volume
        self.setLevel = setLevel
        _proposed = State(initialValue: Double(volume.current))
    }

    private var target: Int { Int(proposed.rounded()) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 4) {
                    Text(volume.output.isEmpty ? "Player volume" : volume.output)
                        .font(.caption).lineLimit(2).multilineTextAlignment(.center)
                    Text("\(target)").font(.title2).monospacedDigit()
                        .accessibilityLabel("Proposed level \(target)")
                    Slider(value: $proposed, in: Double(volume.range.lowerBound)...Double(volume.range.upperBound), step: 1)
                        .accessibilityLabel("Choose volume")
                        .accessibilityValue("\(target) of \(volume.range.upperBound)")
                    Button("Set to \(target)") {
                        if volume.needsConfirmation(target) { confirm = true }
                        else { setLevel(target, false) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(target == volume.current)
                }
            }
            .navigationTitle("Volume")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .alert("Raise volume from \(volume.current) to \(target)?", isPresented: $confirm) {
            Button("Raise to \(target)", role: .destructive) { setLevel(target, true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Check the connected output before increasing by \(target - volume.current) steps.")
        }
    }
}

#if DEBUG
#Preview("Wired player") {
    PlaybackView(player: WatchControls(state: [
        "source": "com.apple.android.music", "sourceEpoch": "preview", "title": "Glass Harbor",
        "artist": "DX340", "playing": false, "outputRevision": String(repeating: "a", count: 32),
        "capabilities": ["canPlay": true, "canPrevious": true, "canNext": true, "canAdjustVolume": true],
        "volume": ["current": 35, "minimum": 0, "maximum": 100, "verified": false, "levelToken": "preview"]
    ], sample: "demo", authorized: true, active: true), action: { _ in }, edit: { _ in })
}
#Preview("Check level") {
    VolumeEditor(volume: .init(id: "preview", current: 35, range: 0...100, output: "Wired headphones",
                               mode: .player(token: "demo", output: "demo"))) { _, _ in }
}
#endif
