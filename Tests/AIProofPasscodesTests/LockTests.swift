import Foundation
import Testing
@testable import AIProofPasscodes

@MainActor
struct LockTests {
    let storage = MemoryStorage()
    let clock = TestClock()
    let secret = [2, 8, 0, 5, 1, 9]
    let wrong = [9, 1, 5, 0, 8, 2]

    func makeLock(_ biometrics: Biometrics = .none, configure: (inout AppLock.Configuration) -> Void = { _ in }) -> AppLock {
        var configuration = AppLock.Configuration()
        configure(&configuration)
        return AppLock(configuration: configuration, vault: makeVault(storage, clock), biometrics: biometrics)
    }

    func makeLocked(_ biometrics: Biometrics = .none, configure: (inout AppLock.Configuration) -> Void = { _ in }) async -> AppLock {
        let lock = makeLock(biometrics, configure: configure)
        lock.startSetup()
        #expect(await lock.save(secret, method: .passcode))
        lock.lock()
        #expect(lock.state == .locked)
        return lock
    }

    @Test(arguments: [(UnlockMethod.passcode, [2, 8, 0, 5, 1, 9]), (.colors, [0, 0, 0, 1, 3, 1]), (.maze, [0, 4, 2, 6]), (.maze, [0, 4, 2, 6, 0])])
    func everyMethodUnlocksAfterRelaunch(method: UnlockMethod, secret: [Int]) async {
        #expect(await makeLock().save(secret, method: method))
        let lock = makeLock()
        #expect(lock.state == .locked && lock.method == method && lock.secretLength == secret.count)
        #expect(await lock.submit(secret.reversed()) == .wrong)
        #expect(lock.state == .locked)
        #expect(await lock.submit(secret) == .accepted)
        #expect(lock.state == .unlocked)
    }

    @Test func colorAndMazeLengthsAreConfigurable() async {
        let lock = makeLock { $0.colorsLength = 4; $0.mazeLength = 4...4 }
        #expect(await !lock.save([0, 1, 2, 3, 4], method: .maze))
        #expect(await !lock.save([0, 1, 2, 3, 4, 5], method: .colors))
        #expect(await lock.save([0, 1, 2, 3], method: .colors))
        #expect(lock.secretLength == 4)
    }

    @Test(arguments: [4, 6, 12])
    func passcodeLengthIsConfigurable(length: Int) async {
        let code = [2, 8, 0, 5, 1, 9, 9, 3, 7, 4, 6, 6]
        let lock = makeLock { $0.passcodeLength = length }
        #expect(await !lock.save(Array(code.prefix(length - 1)), method: .passcode))
        #expect(await lock.save(Array(code.prefix(length)), method: .passcode))
        // A saved passcode keeps working after the app changes the setting.
        let later = makeLock { $0.passcodeLength = 8 }
        #expect(later.secretLength == length)
        #expect(await later.submit(Array(code.prefix(length))) == .accepted)
    }

    @Test func colorOrderMatters() async {
        _ = await makeLock().save([0, 0, 0, 1, 2, 3], method: .colors)
        #expect(await makeLock().submit([1, 0, 0, 0, 2, 3]) == .wrong)
    }

    @Test func shortRoutesAndEasySecretsAreNotSaved() async {
        let lock = makeLock()
        #expect(await !lock.save([0, 4, 2], method: .maze))
        #expect(await !lock.save([1, 2, 3, 4], method: .passcode))
        #expect(await !lock.save([1, 2, 3, 4, 5, 6], method: .passcode))
        #expect(await !lock.save([0, 1, 2, 3], method: .colors))
        #expect(lock.state == .settingUp && storage.data == nil)
    }

    @Test func recordIsSaltedAndHoldsNoSecret() async throws {
        let vault = makeVault(storage, clock)
        try await vault.create(secret, method: .passcode)
        let first = try #require(try vault.record())
        try await vault.create(secret, method: .passcode)
        let second = try #require(try vault.record())
        #expect(first.salt != second.salt && first.hash != second.hash)
        let text = String(decoding: try #require(storage.data), as: UTF8.self)
        #expect(!text.contains("280519") && !text.contains("2,8,0,5,1,9"))
    }

    @Test func hashIsStandardPBKDF2() async throws {
        // Expected value computed with a separate PBKDF2 implementation.
        let hash = "8918eea8ec5cc011bfc5e2c3148dc4d037e64d4ee014d48789660d21ca1a96c6"
        let bytes = stride(from: 0, to: 64, by: 2).map { UInt8(hash.dropFirst($0).prefix(2), radix: 16)! }
        let record = SecretRecord(method: .passcode, length: 6, salt: Data("0123456789abcdef".utf8), hash: Data(bytes), iterations: 1000)
        try storage.save(JSONEncoder().encode(record))
        #expect(await makeLock().submit(secret) == .accepted)
    }

    @Test func attemptIsCountedBeforeItIsChecked() async throws {
        let lock = await makeLocked()
        let before = storage.saves.count
        #expect(await lock.submit(secret) == .accepted)
        let records = try storage.saves.dropFirst(before).map { try JSONDecoder().decode(SecretRecord.self, from: $0) }
        #expect(records.map(\.failures) == [1, 0])
    }

    @Test func waitsAfterFiveFailuresEvenForTheRightSecret() async {
        let lock = await makeLocked()
        for _ in 0..<5 { #expect(await lock.submit(wrong) == .wrong) }
        #expect(lock.secondsToWait == 30)
        #expect(await lock.submit(secret) == .mustWait)

        #expect(makeLock().secondsToWait == 30) // relaunch

        clock.now = 5 // reboot: uptime restarts
        #expect(makeLock().secondsToWait == 30)
        clock.now = 34
        #expect(await lock.submit(secret) == .mustWait)
        clock.now = 35
        #expect(await lock.submit(wrong) == .wrong)
        #expect(lock.secondsToWait == 60) // grows
        clock.now += 60
        #expect(await lock.submit(secret) == .accepted)
        lock.lock()
        #expect(lock.secondsToWait == 0)
        #expect(await lock.submit(wrong) == .wrong)
        #expect(lock.secondsToWait == 0) // success cleared the count
    }

    @Test func attemptLimitIsConfigurable() async throws {
        let vault = SecretVault(
            storage: storage, limit: AttemptLimit(freeTries: 2, waits: [10]), iterations: 10, uptime: { [clock] in clock.now }
        )
        try await vault.create(secret, method: .passcode)
        #expect(try await vault.verify(wrong) == .mismatch)
        #expect(try vault.secondsToWait() == 0)
        #expect(try await vault.verify(wrong) == .mismatch)
        #expect(try await vault.verify(secret) == .mustWait(seconds: 10))
        clock.now += 10
        #expect(try await vault.verify(wrong) == .mismatch)
        #expect(try vault.secondsToWait() == 10) // the last wait repeats

        #expect(AttemptLimit.none.wait(afterFailures: 1_000) == 0)
    }

    @Test func limiterCountsTriesForAppsWithTheirOwnCheck() {
        func makeLimiter() -> AttemptLimiter {
            AttemptLimiter(limit: AttemptLimit(freeTries: 3, waits: [30]), storage: storage, uptime: { [clock] in clock.now })
        }
        let limiter = makeLimiter()
        for _ in 0..<2 {
            let allowed = limiter.beginTry()
            #expect(allowed)
        }
        // A secret that opens a decoy neither counts nor clears the two wrong ones.
        for _ in 0..<5 {
            let allowed = limiter.beginTry()
            #expect(allowed)
            limiter.undoTry()
        }
        #expect(limiter.secondsToWait == 0)
        let third = limiter.beginTry()
        #expect(third)
        #expect(makeLimiter().secondsToWait == 30) // relaunch
        let blocked = limiter.beginTry()
        #expect(!blocked)
        clock.now += 30
        let afterWait = limiter.beginTry()
        #expect(afterWait)
        limiter.succeeded()
        #expect(limiter.secondsToWait == 0)

        storage.isBroken = true
        let unreadable = limiter.beginTry()
        #expect(!unreadable)
        #expect(limiter.secondsToWait > 0)
    }

    @Test func unreadableStorageStaysClosed() async {
        _ = await makeLocked()
        storage.isBroken = true
        let lock = makeLock { $0.isRequired = false }
        #expect(lock.state == .storageUnavailable)
        #expect(await lock.submit(secret) == .failed)
        lock.startSetup()
        #expect(lock.state == .storageUnavailable)
        storage.isBroken = false
        lock.reload()
        #expect(lock.state == .locked)
    }

    @Test func corruptRecordStaysClosed() throws {
        try storage.save(Data("junk".utf8))
        #expect(makeLock().state == .storageUnavailable)
    }

    @Test func biometricsUnlockAndAreOfferedOncePerLock() async {
        let prompts = TestClock()
        prompts.now = 0
        let refusing = Biometrics(available: { .faceID }, authenticate: { _ in prompts.now += 1; return false })
        let lock = await makeLocked(refusing)
        await lock.offerBiometrics()
        await lock.offerBiometrics()
        #expect(prompts.now == 1 && lock.state == .locked)
        lock.lock()
        await lock.offerBiometrics()
        #expect(prompts.now == 2)

        let accepting = makeLock(Biometrics(available: { .faceID }, authenticate: { _ in true }))
        await accepting.offerBiometrics()
        #expect(accepting.state == .unlocked)
    }

    @Test func biometricsCannotConfirmAChange() async {
        let lock = await makeLocked(Biometrics(available: { .faceID }, authenticate: { _ in true }))
        await lock.useBiometrics()
        lock.startSetup()
        #expect(lock.state == .confirming)
        await lock.useBiometrics()
        #expect(lock.state == .confirming)
        #expect(await lock.submit(secret) == .accepted)
        #expect(lock.state == .settingUp)
        lock.cancelSetup()
        #expect(lock.state == .unlocked)
    }

    @Test func faceIDWithoutUsageDescriptionIsUnavailable() {
        // The test bundle has no NSFaceIDUsageDescription.
        #expect(Biometrics.device.available() != .faceID)
    }

    @Test func locksInBackground() async {
        let lock = await makeLocked()
        _ = await lock.submit(secret)
        lock.didEnterBackground()
        #expect(lock.state == .locked)
    }

    @Test func gracePeriod() async {
        let lock = await makeLocked { $0.relockAfter = 60 }
        _ = await lock.submit(secret)
        lock.didEnterBackground()
        clock.now += 59
        lock.willEnterForeground()
        #expect(lock.state == .unlocked)
        lock.didEnterBackground()
        clock.now += 60
        lock.willEnterForeground()
        #expect(lock.state == .locked)
    }

    @Test func optionalLockCanBeTurnedOnAndOff() async {
        let lock = makeLock { $0.isRequired = false }
        #expect(lock.state == .unlocked)
        lock.lock()
        #expect(lock.state == .unlocked)
        lock.startSetup()
        #expect(await lock.save(secret, method: .passcode))
        lock.startTurningOff()
        #expect(lock.state == .confirming)
        #expect(await lock.submit(secret) == .accepted)
        #expect(lock.state == .unlocked && lock.method == nil && storage.data == nil)
    }

    @Test func requiredSetupCannotBeSkipped() {
        let lock = makeLock()
        lock.cancelSetup()
        #expect(lock.state == .settingUp)
        lock.didEnterBackground()
        #expect(lock.state == .settingUp)
    }
}
