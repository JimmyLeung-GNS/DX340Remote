import ActivityKit
import Observation
import UIKit

/// The full document stays in memory. Only a short current/next excerpt is
/// published by explicit request. No restored subscriptions or push tokens.
@MainActor @Observable
final class LiveLyrics {
    private typealias Session = Activity<LyricAttributes>
    private typealias Content = ActivityContent<LyricAttributes.ContentState>
    private(set) var activeKey = ""
    private let remote: RemoteConnection
    @ObservationIgnored private var session: Session?
    @ObservationIgnored private var token = ""
    @ObservationIgnored private var timeline: LyricTimeline?
    @ObservationIgnored private var sample: LyricTimeline.Sample?
    @ObservationIgnored private var anchor = ContinuousClock.now
    @ObservationIgnored private var deadline = ContinuousClock.now
    @ObservationIgnored private var boundary: Task<Void, Never>?
    @ObservationIgnored private var observer: Task<Void, Never>?
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var last: Content?
    @ObservationIgnored private var ready: ((Bool) -> Void)?

    init(remote: RemoteConnection) {
        self.remote = remote
        remote.onLyricStateChanged = { [weak self] in self?.refresh() }
        remote.onLyricClock = { [weak self] tick in self?.receive(tick) }
        // A terminated process cannot restore the document or prove the song.
        for orphan in Session.activities {
            Task { await orphan.end(nil, dismissalPolicy: .immediate) }
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Simulator SDK check only. Never creates a controller, track or BLE link.
    static func probe() async -> [String: Any] {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return ["status": "disabled"]
        }
        let initial = LyricAttributes.ContentState(primary: "First cue", translation: "第一行", next: "Second cue", paused: false)
        let next = LyricAttributes.ContentState(primary: "Second cue", translation: "第二行", next: "", paused: true)
        do {
            let activity = try Session.request(
                attributes: LyricAttributes(title: "Timing test", artist: "Simulator"),
                content: Content(state: initial, staleDate: .now.addingTimeInterval(30)), pushType: nil)
            let started = activity.content.state == initial
            await activity.update(Content(state: next, staleDate: .now.addingTimeInterval(30)))
            for _ in 0..<20 {
                if activity.content.state == next { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            let updated = activity.content.state == next
            await activity.end(nil, dismissalPolicy: .immediate)
            for _ in 0..<20 {
                if activity.activityState == .ended || activity.activityState == .dismissed { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            let ended = activity.activityState == .ended || activity.activityState == .dismissed
            return ["status": started && updated && ended ? "passed" : "failed",
                    "initial": started, "updated": updated, "ended": ended]
        } catch {
            return ["status": "request failed", "domain": (error as NSError).domain, "code": (error as NSError).code]
        }
    }
    #endif

    func start(_ args: [String: Any], result: @escaping (Bool) -> Void) {
        guard token.isEmpty, UIApplication.shared.applicationState == .active, remote.authorized,
              ActivityAuthorizationInfo().areActivitiesEnabled,
              let song = LyricTimeline(input: args, state: remote.state),
              LyricTimeline.Sample(state: remote.state, key: song.key, duration: song.duration) != nil
        else { result(false); return }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        token = id
        timeline = song
        ready = result
        deadline = .now.advanced(by: .seconds(3600))
        remote.setLyricClock(key: song.key, token: id, enabled: true) { [weak self] accepted in
            guard let self, self.token == id else { return }
            guard let accepted, UIApplication.shared.applicationState == .active, self.remote.authorized,
                  let next = LyricTimeline.Sample(start: accepted, state: self.remote.state, key: song.key, duration: song.duration)
            else { self.stop(); return }
            self.sample = next
            self.anchor = .now
            guard let content = self.content() else { self.stop(); return }
            let attributes = LyricAttributes(title: LyricTimeline.label(self.remote.state["title"] as? String ?? "Remote"),
                                             artist: LyricTimeline.label(self.remote.state["artist"] as? String ?? ""))
            do {
                let activity = try Session.request(attributes: attributes, content: content, pushType: nil)
                self.session = activity
                self.last = content
                self.activeKey = song.key
                self.observe(activity, token: id)
                self.finish(true)
            } catch { self.stop() }
        }
    }

    private func finish(_ success: Bool) {
        let result = ready
        ready = nil
        result?(success)
    }

    private func observe(_ activity: Session, token id: String) {
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3600), clock: .continuous)
            guard !Task.isCancelled, self?.token == id else { return }
            self?.stop()
        }
        observer = Task { [weak self] in
            for await status in activity.activityStateUpdates {
                guard !Task.isCancelled, self?.token == id else { return }
                if status == .dismissed || status == .ended {
                    self?.stop()
                    return
                }
            }
        }
    }

    func stop() {
        guard let song = timeline else { return }
        let id = token, activity = session
        timeline = nil
        session = nil
        last = nil
        token = ""
        activeKey = ""
        sample = nil
        boundary?.cancel(); boundary = nil
        observer?.cancel(); observer = nil
        expiry?.cancel(); expiry = nil
        finish(false)
        if let activity {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        if remote.authorized {
            remote.setLyricClock(key: song.key, token: id, enabled: false)
        }
    }

    private func refresh() {
        guard let song = timeline else { return }
        guard remote.authorized, deadline > .now,
              let next = LyricTimeline.Sample(state: remote.state, key: song.key, duration: song.duration)
        else { stop(); return }
        guard session != nil else { return }
        sample = next
        anchor = .now
        update()
    }

    private func receive(_ tick: [String: Any]) {
        guard let song = timeline, session != nil, remote.authorized,
              remote.state["lyricsClockKey"] as? String == song.key,
              remote.state["playing"] as? Bool == true,
              let next = LyricTimeline.Sample(tick: tick, token: token, key: song.key, duration: song.duration)
        else { return }
        sample = next
        anchor = .now
        update()
    }

    private func content() -> Content? {
        boundary?.cancel()
        boundary = nil
        let now = ContinuousClock.now
        let delta = anchor.duration(to: now).components
        let age = Int(delta.seconds * 1000 + delta.attoseconds / 1_000_000_000_000_000)
        guard deadline > now, let sample, let frame = timeline?.frame(sample, elapsedMs: age) else { return nil }
        let value = LyricAttributes.ContentState(primary: frame.primary, translation: frame.translation,
                                                 next: frame.next, paused: frame.paused)
        // A local timer can improve precision while awake. Background refresh
        // is best effort from BLE. Never renew stale text from an old sample.
        let remaining = now.duration(to: deadline).components.seconds
        var validity = max(1, Double(remaining))
        if let delay = frame.delayMs {
            let budget = 12_000 - age
            guard budget > 0 else { return nil }
            validity = min(validity, Double(min(budget, delay + 3000)) / 1000)
            if delay < budget {
                let id = token
                boundary = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(max(150, delay)), clock: .continuous)
                    guard !Task.isCancelled, self?.token == id else { return }
                    self?.update()
                }
            }
        }
        return Content(state: value, staleDate: Date.now.addingTimeInterval(validity))
    }

    private func update() {
        guard let session else { return }
        guard let content = content() else {
            // A suspended timer may wake on an old sample. Leave a stale
            // activity available for a fresh tick unless the song has ended.
            let elapsed = anchor.duration(to: .now).components
            let age = Int(elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000)
            if deadline <= .now || (age <= 12_000 && sample != nil) { stop() }
            return
        }
        if let last, last.state == content.state, session.activityState != .stale,
           abs((last.staleDate ?? .distantPast).timeIntervalSince(content.staleDate ?? .now)) < 2 { return }
        last = content
        let id = token
        Task { [weak self] in
            guard self?.token == id, self?.last?.staleDate == content.staleDate else { return }
            await session.update(content)
        }
    }
}
