import SwiftUI

@main
struct DXRemoteWatchApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG && targetEnvironment(simulator)
            if WatchReaderCapture.enabled {
                WatchReaderCapture()
                    .tint(Color.watchAccent)
            } else {
                WatchRemoteRoot()
            }
            #else
            WatchRemoteRoot()
            #endif
        }
    }
}

private struct WatchRemoteRoot: View {
    @State private var connection = RemoteConnection()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            WatchRemoteView(connection: connection)
                .navigationTitle("DX340")
        }
        .tint(Color.watchAccent)
        .onChange(of: phase, initial: true) { _, next in
            switch next {
            case .active:
                connection.watchDidOpen()
                WatchLyricInbox.shared.prepare()
            case .inactive: connection.watchDidDim()
            case .background: connection.watchDidClose()
            @unknown default: connection.watchDidDim()
            }
        }
    }
}

extension Color {
    static let watchAccent = Color(red: 0.54, green: 0.77, blue: 1)
}
