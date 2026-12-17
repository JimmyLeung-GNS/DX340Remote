import CryptoKit
import XCTest
@testable import DXProtocol

final class PlaybackArtworkTests: XCTestCase {
    private let first = Data(repeating: 41, count: 413)
    private let second = Data(repeating: 87, count: 413)
    private func hash(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private func temporary() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    func testResumeFromDiskAndSurviveEviction() throws {
        let dir = try temporary().appendingPathComponent("art")
        let key = hash(first)
        var store = PlaybackArtwork(directory: dir)
        store.select(key)
        XCTAssertTrue(store.needs(key))
        store.receive(key, encoded: first.base64EncodedString())
        XCTAssertFalse(store.needs(key))
        var fresh = PlaybackArtwork(directory: dir)
        fresh.select(key)
        XCTAssertEqual(fresh.image, first)
        try FileManager.default.removeItem(at: dir)
        fresh.select(key)
        XCTAssertEqual(fresh.image, first)
        fresh.select(hash(second))
        XCTAssertNil(fresh.image)
        fresh.receive(hash(second), encoded: second.base64EncodedString())
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.path))
        fresh.select(key)
        XCTAssertTrue(fresh.needs(key))
    }

    func testStaleAndInvalidTransfersAreIgnored() throws {
        let dir = try temporary()
        var store = PlaybackArtwork(directory: dir)
        let key = hash(second)
        store.select(hash(first))
        store.select(key)
        store.receive(hash(first), encoded: first.base64EncodedString())
        store.receive(key, encoded: first.base64EncodedString())
        store.receive(key, encoded: "invalid!!")
        XCTAssertTrue(store.needs(key))
        XCTAssertNil(store.image)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
        store.receive(key, encoded: second.base64EncodedString())
        store.select(nil)
        store.receive(key, encoded: second.base64EncodedString())
        XCTAssertNil(store.image)
        XCTAssertFalse(store.needs(key))
    }

    func testCorruptAndOversizedFilesCanBeRepaired() throws {
        let dir = try temporary()
        let key = hash(first)
        let file = dir.appendingPathComponent(key + ".jpg")
        for bad in [Data(), second, Data(repeating: 8, count: 49153)] {
            try bad.write(to: file)
            var store = PlaybackArtwork(directory: dir)
            store.select(key)
            XCTAssertTrue(store.needs(key))
            store.receive(key, encoded: first.base64EncodedString())
            XCTAssertEqual(try Data(contentsOf: file), first)
        }
    }

    func testDiskFailureLeavesTheVerifiedImageInMemory() throws {
        let path = try temporary().appendingPathComponent("blocked")
        try Data().write(to: path)
        let key = hash(first)
        var store = PlaybackArtwork(directory: path)
        store.select(key)
        store.receive(key, encoded: first.base64EncodedString())
        XCTAssertEqual(try Data(contentsOf: path), Data())
        XCTAssertFalse(store.needs(key))
        XCTAssertEqual(store.image, first)
    }

    func testRejectsInvalidKeysAndPayloadLengths() throws {
        let dir = try temporary()
        var store = PlaybackArtwork(directory: dir)
        for key in [hash(first).uppercased(), String(hash(first).dropFirst()), "../art", "", hash(first) + "\n"] {
            store.select(key)
            XCTAssertFalse(store.needs(key))
        }
        for bad in [Data(), Data(repeating: 4, count: 49153)] {
            store.select(hash(bad))
            store.receive(hash(bad), encoded: bad.base64EncodedString())
            XCTAssertNil(store.image)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
    }

    func testPruningProtectsTheCurrentKeyAndUnrelatedFiles() throws {
        let dir = try temporary()
        let other = dir.appendingPathComponent("other.jpg")
        try first.write(to: other)
        var store = PlaybackArtwork(directory: dir, limit: 1)
        for item in [first, second] {
            store.select(hash(item))
            store.receive(hash(item), encoded: item.base64EncodedString())
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(Set(names), Set([hash(second) + ".jpg", "other.jpg"]))
        XCTAssertEqual(store.image, second)
        XCTAssertEqual(try Data(contentsOf: other), first)
    }
}
