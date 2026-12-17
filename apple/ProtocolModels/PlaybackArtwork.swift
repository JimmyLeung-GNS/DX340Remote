import Foundation
import CryptoKit

/// Playback metadata has its own cache. Library previews never enter this directory.
struct PlaybackArtwork {
    private let directory: URL?
    private let limit: Int
    private var current: String?
    private(set) var image: Data?

    init(directory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("DX340Artwork"), limit: Int = 100) {
        precondition(limit > 0)
        self.directory = directory
        self.limit = limit
    }

    private static func validKey(_ key: String) -> Bool {
        key.utf8.count == 64 && key.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private func valid(_ bytes: Data, _ key: String) -> Bool {
        (1...49152).contains(bytes.count) &&
            SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() == key
    }

    func needs(_ key: String) -> Bool { current == key && image == nil }

    mutating func select(_ key: String?) {
        guard current != key else { return }
        current = nil
        image = nil
        guard let key, Self.validKey(key) else { return }
        current = key
        guard let directory,
              let dir = try? directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              dir.isDirectory == true, dir.isSymbolicLink == false else { return }
        let file = directory.appendingPathComponent(key).appendingPathExtension("jpg")
        guard let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              info.isRegularFile == true, info.isSymbolicLink == false,
              let size = info.fileSize, (1...49152).contains(size),
              let bytes = try? Data(contentsOf: file), valid(bytes, key) else { return }
        image = bytes
    }

    mutating func receive(_ key: String, encoded: String) {
        guard needs(key), encoded.utf8.count <= 65536,
              let bytes = Data(base64Encoded: encoded), valid(bytes, key) else { return }
        // A full or unavailable disk cannot invalidate playback or the connection.
        image = bytes
        guard let directory else { return }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            let dir = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard dir.isDirectory == true, dir.isSymbolicLink == false else { return }
            let file = directory.appendingPathComponent(key).appendingPathExtension("jpg")
            try bytes.write(to: file, options: .atomic)
            let properties: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
            let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(properties))
            let others = files.compactMap { url -> (URL, Date)? in
                guard url.pathExtension == "jpg", url.lastPathComponent != file.lastPathComponent,
                      Self.validKey(url.deletingPathExtension().lastPathComponent),
                      let info = try? url.resourceValues(forKeys: properties),
                      info.isRegularFile == true, info.isSymbolicLink == false else { return nil }
                return (url, info.contentModificationDate ?? .distantPast)
            }
            for (url, _) in others.sorted(by: { $0.1 > $1.1 }).dropFirst(limit - 1) {
                try? fm.removeItem(at: url)
            }
        } catch { /* Memory-only until the next successful save. */ }
    }
}
