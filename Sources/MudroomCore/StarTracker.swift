import Foundation

/// Every string of the star prompt, in one place so a translation can replace them together.
public enum StarText {
    public static let title = "Enjoying Mudroom?"
    public static let body = "A star helps other people find it."
    public static let star = "Star on GitHub"
    public static let later = "Remind me later"
    public static let dismiss = "Not now"
    public static let menuItem = "Star on GitHub"
}

/// The numbers behind the prompt, in seconds and counts.
public enum StarRules {
    /// The third launch, or about a minute of active use.
    public static let visitsNeeded = 3
    public static let activeNeeded: TimeInterval = 60
    /// On a later launch the prompt still waits for a little use, so it never greets you.
    public static let minActive: TimeInterval = 20
    /// Never within the first seconds of a launch.
    public static let minRunning: TimeInterval = 15
    public static let showFor: TimeInterval = 9
    /// After "Remind me later", or a timeout, it comes back once: after this many launches or days.
    public static let snoozeVisits = 3
    public static let snoozeSeconds: TimeInterval = 3 * 24 * 60 * 60
}

/// Where the tracker keeps its record. A closure pair so tests need no UserDefaults.
public struct StarStore: Sendable {
    public var load: @Sendable () -> Data?
    public var save: @Sendable (Data) -> Void

    public init(load: @escaping @Sendable () -> Data?, save: @escaping @Sendable (Data) -> Void) {
        self.load = load
        self.save = save
    }

    /// The app's own defaults. The record never leaves this Mac.
    public static let defaults = StarStore(
        load: { UserDefaults.standard.data(forKey: "MudroomStarPrompt") },
        save: { UserDefaults.standard.set($0, forKey: "MudroomStarPrompt") })
}

/// Counts launches and active time and says when the prompt is due. It is due once, after real
/// use, and never again after it was answered.
public struct StarTracker: Sendable {
    struct State: Codable, Equatable {
        var visits = 0
        var activeSeconds: TimeInterval = 0
        /// Set once the prompt was answered: star click, Not now, or a second snooze.
        var done = false
        /// Times the prompt was put off. It is put off once; the next one ends it.
        var snoozes = 0
        var snoozeVisit = 0
        var snoozeAt: TimeInterval = 0
    }

    private(set) var state = State()
    private let store: StarStore

    public init(store: StarStore) {
        self.store = store
        // An unreadable record starts again, which at worst asks once more.
        if let data = store.load(), let saved = try? JSONDecoder().decode(State.self, from: data) {
            state = State(visits: max(0, saved.visits),
                          activeSeconds: max(0, saved.activeSeconds.isFinite ? saved.activeSeconds : 0),
                          done: saved.done,
                          snoozes: saved.snoozes > 0 ? 1 : 0,
                          snoozeVisit: max(0, saved.snoozeVisit),
                          snoozeAt: max(0, saved.snoozeAt.isFinite ? saved.snoozeAt : 0))
        }
    }

    public var done: Bool { state.done }
    /// True once it was put off, so the next showing is the last.
    public var snoozed: Bool { state.snoozes > 0 }

    /// Call once per launch.
    public mutating func recordVisit() {
        guard !state.done else { return }
        state.visits += 1
        save()
    }

    /// Call every second or so with the time that passed and whether the person was using the app.
    public mutating func addActive(_ seconds: TimeInterval, active: Bool) {
        guard !state.done, active else { return }
        state.activeSeconds += seconds
        save()
    }

    /// True when the prompt may appear: never on a first launch, only after real use.
    public func isDue(now: Date = Date()) -> Bool {
        let s = state
        if s.done { return false }
        if s.snoozes > 0 { return s.visits >= s.snoozeVisit || now.timeIntervalSince1970 >= s.snoozeAt }
        if s.activeSeconds >= StarRules.activeNeeded { return true }
        return s.visits >= StarRules.visitsNeeded && s.activeSeconds >= StarRules.minActive
    }

    /// Answered with a star click or Not now: do not show it again.
    public mutating func finish() {
        state.done = true
        save()
    }

    /// "Remind me later", or the card timing out. A second snooze ends it for good.
    public mutating func snooze(now: Date = Date()) {
        if state.snoozes > 0 { return finish() }
        state.snoozes = 1
        state.snoozeVisit = state.visits + StarRules.snoozeVisits
        state.snoozeAt = now.timeIntervalSince1970 + StarRules.snoozeSeconds
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(state) { store.save(data) }
    }
}
