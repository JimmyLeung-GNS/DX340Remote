import ActivityKit

struct LyricAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let primary: String
        let translation: String
        let next: String
        let paused: Bool
    }
    let title: String
    let artist: String
}
