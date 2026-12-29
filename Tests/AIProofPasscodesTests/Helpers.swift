import Foundation
@testable import AIProofPasscodes

/// Repeatable random numbers (SplitMix64), so statistical tests never flake.
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

final class MemoryStorage: SecretStorage, @unchecked Sendable {
    struct Failure: Error {}
    private let lock = NSLock()
    private var _data: Data?
    private var _isBroken = false
    private var _saves: [Data] = []

    var data: Data? { lock.withLock { _data } }
    var saves: [Data] { lock.withLock { _saves } }
    var isBroken: Bool {
        get { lock.withLock { _isBroken } }
        set { lock.withLock { _isBroken = newValue } }
    }

    func load() throws -> Data? {
        try lock.withLock { if _isBroken { throw Failure() }; return _data }
    }
    func save(_ data: Data) throws {
        try lock.withLock { if _isBroken { throw Failure() }; _data = data; _saves.append(data) }
    }
    func delete() throws {
        try lock.withLock { if _isBroken { throw Failure() }; _data = nil }
    }
}

final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var _now: TimeInterval = 1000
    var now: TimeInterval {
        get { lock.withLock { _now } }
        set { lock.withLock { _now = newValue } }
    }
}

func makeVault(_ storage: MemoryStorage, _ clock: TestClock = TestClock()) -> SecretVault {
    SecretVault(storage: storage, iterations: 10, uptime: { clock.now })
}
