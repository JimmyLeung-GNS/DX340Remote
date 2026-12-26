import SwiftUI
import CoreBluetooth

struct WatchRemoteView: View {
    let connection: RemoteConnection
    @Environment(\.scenePhase) private var phase
    @State private var editing: WatchControls.Volume?
    @State private var lyrics: WatchLyricTrack?
    @State private var restart: String?
    @State private var notice: String?

    private var controls: WatchControls {
        WatchControls(state: connection.state, sample: connection.stateSampleId,
                      authorized: connection.authorized, active: phase == .active,
                      pending: connection.mutationPending,
                      reading: connection.stateReadPending || !connection.watchStateVerified,
                      checkingLevel: connection.volumeReadPending && !connection.stateReadPending)
    }

    var body: some View {
        let current = controls
        ScrollView {
            VStack(spacing: 8) {
                if connection.authorized {
                    if current.live {
                        PlaybackView(player: current, action: { action in
                            if action == .play && current.restarts {
                                restart = current.sample
                            } else {
                                perform(action, issuedFor: current.sample)
                            }
                        }, edit: { editing = $0 }, connection: connection)
                        .id(current.sample)
                    } else {
                        Text(connection.stateReadPending ? "Updating player…" : "Last known track")
                            .foregroundStyle(.secondary)
                        TrackLabel(title: current.title, artist: current.artist)
                    }
                    if let notice {
                        Text(notice).font(.caption).accessibilityLabel(notice)
                    } else if let message = playerMessage {
                        Text(message).font(.caption).foregroundStyle(.secondary)
                    }
                    if let track = WatchLyricTrack(connection.state), current.live {
                        Button {
                            guard track.matches(connection.state), connection.authorized,
                                  connection.watchStateVerified, phase == .active,
                                  !connection.stateReadPending, !connection.mutationPending else { return }
                            lyrics = track
                        } label: {
                            Label("Lyrics", systemImage: "text.quote")
                        }
                        .disabled(connection.stateReadPending || connection.mutationPending || !connection.watchStateVerified)
                    }
                    Button {
                        notice = nil
                        connection.send("GET_STATE")
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(connection.stateReadPending || connection.mutationPending)
                    Button("Disconnect") { connection.disconnect() }
                } else {
                    ConnectionView(connection: connection)
                }
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                   let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String {
                    Text("Remote \(version) · Build \(build)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
        }
        .disabled(phase != .active)
        .sheet(item: $lyrics) { track in
            WatchLyricsView(connection: connection, track: track)
        }
        .sheet(item: $editing) { value in
            VolumeEditor(volume: value) { target, confirmed in
                editing = nil
                perform(.level(target, confirmed: confirmed), issuedFor: value.id)
            }
        }
        .alert("Play from the start?", isPresented: Binding(
            get: { restart != nil }, set: { if !$0 { restart = nil } }
        ), presenting: restart) { sample in
            Button("Play") { perform(.play, issuedFor: sample) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Mango may restart this track.")
        }
        .onChange(of: current.sample) { _, _ in
            if lyrics?.sameSession(connection.state) == false || !connection.authorized { lyrics = nil }
            if editing != nil { notice = "Player changed. Check the new level." }
            editing = nil
            restart = nil
        }
        .onChange(of: phase) { _, value in
            if value != .active { editing = nil; lyrics = nil; restart = nil; notice = nil }
        }
    }

    // Resolve from the connection again at dispatch. A view's retained value
    // cannot issue a second command or apply an earlier output's volume.
    private func perform(_ action: WatchControls.Action, issuedFor sample: String) {
        guard let request = controls.command(action, issuedFor: sample) else {
            notice = "Player changed. Check the controls."
            return
        }
        notice = nil
        connection.send(request.type, args: request.args)
    }

    private var playerMessage: String? {
        if connection.mutationPending { return "Waiting for DX340…" }
        if connection.stateReadPending { return "Refreshing…" }
        if !connection.watchStateVerified { return "Tap Refresh to check the player." }
        switch connection.status {
        case "Connected to player", "Volume updated.", "Playback state confirmed by source.",
             "Player state refreshed.", "Playback request sent.": return nil
        default: return connection.status
        }
    }
}

private struct ConnectionView: View {
    let connection: RemoteConnection
    private var phase: String { connection.connectionSetup["phase"] as? String ?? "idle" }
    private var saved: Bool { connection.connectionSetup["hasSavedPlayer"] as? Bool == true }

    var body: some View {
        if connection.canRequestControl {
            Text("Another device has control")
                .font(.headline)
            Button("Use This Watch") { connection.requestControl() }
                .buttonStyle(.borderedProminent)
            Text("Music stays on the DX340.").font(.caption).foregroundStyle(.secondary)
            cancel
        } else {
            switch phase {
            case "searching", "choosing":
                if connection.devices.isEmpty { ProgressView("Finding DX340…") }
                else {
                    Text("Choose player").font(.headline)
                    ForEach(connection.devices, id: \.identifier) { device in
                        Button(device.name ?? "DX340") { connection.connect(device) }
                    }
                }
                cancel
            case "approval":
                Text("Approve on DX340").font(.headline)
                Text("In Companion, check the Watch request and tap Approve.").font(.caption)
                cancel
            case "connecting", "waiting", "retrying", "switching", "preparing", "busy":
                ProgressView(phase == "switching" ? "Switching…" : "Connecting…")
                Text(saved ? "Keep the player nearby." : "Confirm matching Bluetooth codes on both devices.")
                    .font(.caption)
                cancel
            case "permission":
                Text("Allow Bluetooth access for DX340 Remote in Watch settings.")
            case "bluetoothOff":
                Text("Turn on Bluetooth on your Watch.")
            case "unsupported":
                Text("Bluetooth is unavailable.")
            default:
                if phase == "moved" { Text("Control moved to another device.").font(.caption) }
                Button(saved ? "Reconnect" : "Connect") { connection.connectPlayer() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel(saved ? "Reconnect to DX340" : "Connect to DX340")
                if phase == "failed" { Text(connection.status).font(.caption) }
                if saved {
                    if !connection.title.isEmpty {
                        Text("Last known track").font(.caption2).foregroundStyle(.secondary)
                        TrackLabel(title: connection.title, artist: connection.artist)
                    }
                    Button("Find a player") { connection.searchPlayers() }
                } else {
                    Text("For first setup, disconnect other remotes. On DX340, tap Set up a new phone. Tap Connect here within 60 seconds.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var cancel: some View {
        Button("Cancel", role: .cancel) { connection.disconnect() }
    }
}
