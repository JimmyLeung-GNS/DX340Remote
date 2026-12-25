import SwiftUI

@main
struct DXRemoteWatchApp: App {
    @State private var connection = RemoteConnection()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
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
}

extension Color {
    static let watchAccent = Color(red: 0.54, green: 0.77, blue: 1)
}
