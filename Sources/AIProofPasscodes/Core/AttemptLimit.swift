import Foundation
import Observation

/// How many wrong tries are free, and how long to wait after each one beyond that.
public struct AttemptLimit: Sendable, Equatable {
    /// Wrong tries in a row before the first wait. At least 1.
    public var freeTries: Int
    /// Seconds to wait after each further wrong try. The last one repeats. Empty means no limit.
    public var waits: [TimeInterval]

    public init(freeTries: Int = 5, waits: [TimeInterval] = [30, 60, 300, 900, 3600]) {
        self.freeTries = freeTries
        self.waits = waits
    }

    /// Never makes anyone wait. Short secrets can then be guessed by trying them all.
    public static let none = AttemptLimit(waits: [])

    var isValid: Bool { freeTries >= 1 && waits.allSatisfy { $0 >= 0 } }

    func wait(afterFailures failures: Int) -> TimeInterval {
        guard failures >= freeTries, !waits.isEmpty else { return 0 }
        return waits[min(failures - freeTries, waits.count - 1)]
    }
}

/// Wrong tries so far.
struct FailedAttempts: Codable, Equatable {
    var failures = 0
    /// Uptime when the last failed attempt was made.
    var lastFailure: TimeInterval = 0

    /// Whole seconds until the next attempt is allowed.
    mutating func secondsToWait(_ limit: AttemptLimit, now: TimeInterval) -> Int {
        // The device restarted and uptime began again at zero: restart the wait.
        if now < lastFailure { lastFailure = now }
        return Int(max(0, limit.wait(afterFailures: failures) - (now - lastFailure)).rounded(.up))
    }
}

enum Uptime {
    /// Seconds since boot, including sleep. Unlike the date, the user cannot change it.
    static let now: @Sendable () -> TimeInterval = {
        TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
    }
}

/// Limits wrong tries for an app that checks the secret itself. `AppLock` already does this.
///
///     guard limiter.beginTry() else { return }
///     if check(symbols) { limiter.succeeded() }
///
/// The count is in the Keychain, so force-quitting, restarting or reinstalling doesn't clear it.
@MainActor
@Observable
public final class AttemptLimiter {
    /// Seconds until another try is allowed. `SecretPad` keeps this up to date while it is shown.
    public private(set) var secondsToWait = 0

    private let limit: AttemptLimit
    private let storage: any SecretStorage
    private let uptime: @Sendable () -> TimeInterval
    private var beforeTry: FailedAttempts?

    /// - Parameter keychainService: Where the count is kept. Use one name per secret.
    public convenience init(limit: AttemptLimit = AttemptLimit(), keychainService: String) {
        self.init(limit: limit, storage: KeychainStorage(service: keychainService, account: "attempts"), uptime: Uptime.now)
    }

    init(limit: AttemptLimit, storage: any SecretStorage, uptime: @escaping @Sendable () -> TimeInterval) {
        precondition(limit.isValid, "freeTries must be at least 1 and waits can't be negative")
        self.limit = limit
        self.storage = storage
        self.uptime = uptime
        refresh()
    }

    /// Counts a try before it is checked, so killing the app cannot hide a wrong one.
    /// Returns false, and counts nothing, when the user has to wait.
    public func beginTry() -> Bool {
        refresh()
        guard secondsToWait == 0, let attempts = try? load() else { return false }
        var counted = attempts
        counted.failures += 1
        counted.lastFailure = uptime()
        guard save(counted) else { return false }
        beforeTry = attempts
        refresh()
        return true
    }

    /// The last try was right: forgets every wrong one.
    public func succeeded() {
        beforeTry = nil
        _ = save(FailedAttempts())
        refresh()
    }

    /// Takes back the last try but keeps the wrong ones before it. For a secret that opens
    /// something else, such as a decoy: clearing the count there would allow endless guessing.
    public func undoTry() {
        guard let beforeTry else { return }
        self.beforeTry = nil
        _ = save(beforeTry)
        refresh()
    }

    /// Updates `secondsToWait`.
    public func refresh() {
        guard var attempts = try? load() else {
            // Fail closed, and look again in a second.
            secondsToWait = 1
            return
        }
        let saved = attempts
        let seconds = attempts.secondsToWait(limit, now: uptime())
        if attempts != saved { _ = save(attempts) }
        if seconds != secondsToWait { secondsToWait = seconds }
    }

    private func load() throws -> FailedAttempts {
        guard let data = try storage.load() else { return FailedAttempts() }
        return try JSONDecoder().decode(FailedAttempts.self, from: data)
    }

    private func save(_ attempts: FailedAttempts) -> Bool {
        do {
            try storage.save(JSONEncoder().encode(attempts))
            return true
        } catch {
            return false
        }
    }
}
