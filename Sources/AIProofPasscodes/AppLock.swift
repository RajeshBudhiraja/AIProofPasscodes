import Foundation
import Observation

/// Locks an app behind Face ID / Touch ID, with a secret that finger movement cannot give away.
///
/// Create one per app and attach it to the root view with `.appLock(_:)`.
@MainActor
@Observable
public final class AppLock {
    public struct Configuration: Sendable {
        /// The methods users can choose from during setup. With one method, setup skips the choice.
        public var methods: [UnlockMethod]
        /// Digits in a new passcode, 4 to 12. Passcodes that are already saved keep their length.
        public var passcodeLength: Int
        /// Colors in a new secret, 4 to 8. Saved secrets keep their length.
        public var colorsLength = 6
        /// Flags in a new maze route, within 4 to 8. With a single length such as `4...4`,
        /// the route is finished at the last flag and needs no button. Saved routes keep their length.
        public var mazeLength = 4...8
        /// Wrong tries before users have to wait, and how long.
        public var attemptLimit = AttemptLimit()
        public var usesBiometrics = true
        public var shuffle = KeyShuffle.everyTap
        /// Shows each color as it is picked. Easier to follow, but anyone who can see the
        /// screen can read the whole secret at a glance. When false, only dots are shown.
        public var showsPickedColors = true
        /// How long the app may stay in the background before it locks. Zero locks at once.
        public var relockAfter: TimeInterval = 0
        /// When true, users must set up a secret before they can use the app.
        /// When false, the app stays open until `startSetup()` is called.
        public var isRequired = true
        /// Hides the pads while the screen is recorded or mirrored, because a recording shows the
        /// symbols. Turn it off only if your app covers the screen itself.
        public var hidesWhileRecorded = true
        /// Every text shown or spoken. Change it to translate or reword the lock.
        public var text = LockText()
        /// The Keychain service name. Defaults to the app's bundle identifier.
        public var keychainService: String?

        /// Every setting can also be changed after creating the configuration.
        public init(methods: [UnlockMethod] = UnlockMethod.allCases, passcodeLength: Int = 6) {
            self.methods = methods
            self.passcodeLength = passcodeLength
        }

        /// The lengths a new secret may have.
        public func lengths(for method: UnlockMethod) -> ClosedRange<Int> {
            switch method {
            case .passcode: passcodeLength...passcodeLength
            case .colors: colorsLength...colorsLength
            case .maze: mazeLength
            }
        }
    }

    public enum State: Equatable, Sendable {
        case unlocked
        case locked
        /// Choosing a new secret.
        case settingUp
        /// Entering the current secret before changing it or turning the lock off.
        case confirming
        /// The Keychain could not be read. The app stays closed.
        case storageUnavailable
    }

    enum SubmitResult: Equatable {
        case accepted, wrong, mustWait, failed
    }

    private enum AfterConfirming {
        case change, turnOff
    }

    public private(set) var state: State = .storageUnavailable
    /// The method in use, or nil when no secret is set.
    public private(set) var method: UnlockMethod?
    /// Seconds until another attempt is allowed.
    private(set) var secondsToWait = 0
    private(set) var secretLength = 0
    private(set) var isChecking = false

    let configuration: Configuration
    private let vault: SecretVault
    private let biometrics: Biometrics
    private var afterConfirming = AfterConfirming.change
    private var canCancel = false
    private var offeredBiometrics = false
    private var lockCount = 0
    private var backgroundedAt: TimeInterval?

    public convenience init(configuration: Configuration = Configuration()) {
        let service = configuration.keychainService ?? Bundle.main.bundleIdentifier ?? "AIProofPasscodes"
        self.init(
            configuration: configuration,
            vault: SecretVault(storage: KeychainStorage(service: service), limit: configuration.attemptLimit),
            biometrics: .device
        )
    }

    init(configuration: Configuration, vault: SecretVault, biometrics: Biometrics) {
        precondition(!configuration.methods.isEmpty, "AppLock needs at least one unlock method")
        precondition((4...12).contains(configuration.passcodeLength), "passcodeLength must be 4 to 12")
        precondition((4...8).contains(configuration.colorsLength), "colorsLength must be 4 to 8")
        precondition(configuration.mazeLength.lowerBound >= 4 && configuration.mazeLength.upperBound <= 8, "mazeLength must be within 4 to 8")
        precondition(configuration.attemptLimit.isValid, "freeTries must be at least 1 and waits can't be negative")
        self.configuration = configuration
        self.vault = vault
        self.biometrics = biometrics
        reload()
    }

    // MARK: Public actions

    /// Locks the app now. Does nothing when no secret is set.
    public func lock() {
        guard method != nil, state != .storageUnavailable else { return }
        state = .locked
        canCancel = false
        offeredBiometrics = false
        lockCount += 1
        refreshWait()
    }

    /// Lets the user choose a secret. If one is already set, they must enter it first.
    public func startSetup() {
        begin(.change)
    }

    /// Turns the lock off after the user enters their secret. Does nothing when the lock is required.
    public func startTurningOff() {
        guard !configuration.isRequired, method != nil else { return }
        begin(.turnOff)
    }

    /// Deletes the secret without asking for it, for a "forgot passcode" path.
    ///
    /// Only call this after proving who the user is another way, such as signing in again.
    public func reset() throws {
        try vault.storage.delete()
        reload()
    }

    // MARK: Used by the lock screen

    var biometricKind: Biometrics.Kind? {
        configuration.usesBiometrics && state == .locked ? biometrics.available() : nil
    }

    var canCancelSetup: Bool { canCancel }

    func cancelSetup() {
        guard canCancel, state == .settingUp || state == .confirming else { return }
        canCancel = false
        state = .unlocked
    }

    func reload() {
        do {
            let record = try vault.record()
            method = record?.method
            secretLength = record?.length ?? 0
            if record != nil {
                state = .locked
                offeredBiometrics = false
                refreshWait()
            } else {
                state = configuration.isRequired ? .settingUp : .unlocked
            }
        } catch {
            // Fail closed: an unreadable secret must not look like "no secret".
            state = .storageUnavailable
        }
    }

    func refreshWait() {
        do {
            secondsToWait = try vault.secondsToWait()
        } catch {
            state = .storageUnavailable
        }
    }

    func submit(_ symbols: [Int]) async -> SubmitResult {
        guard state == .locked || state == .confirming, !isChecking else { return .failed }
        isChecking = true
        defer { isChecking = false }
        let attempt = (state, lockCount)
        do {
            let result = try await vault.verify(symbols)
            refreshWait()
            switch result {
            case .mismatch: return .wrong
            case .mustWait: return .mustWait
            case .match:
                // The app may have locked again while the secret was being checked.
                guard attempt == (state, lockCount) else { return .failed }
                if state == .locked {
                    state = .unlocked
                } else if afterConfirming == .change {
                    state = .settingUp
                } else {
                    try reset()
                }
                return .accepted
            }
        } catch {
            state = .storageUnavailable
            return .failed
        }
    }

    /// Saves a new secret and opens the app. Returns false if it could not be saved.
    func save(_ symbols: [Int], method: UnlockMethod) async -> Bool {
        let allowed = configuration.lengths(for: method)
        guard state == .settingUp, !isChecking, configuration.methods.contains(method),
              allowed.contains(symbols.count), !method.isTooEasy(symbols) else { return false }
        isChecking = true
        defer { isChecking = false }
        let attempt = lockCount
        do {
            try await vault.create(symbols, method: method)
        } catch {
            return false
        }
        self.method = method
        secretLength = symbols.count
        secondsToWait = 0
        if state == .settingUp, attempt == lockCount {
            canCancel = false
            state = .unlocked
        }
        return true
    }

    /// Prompts once per lock. Dismissing the prompt makes the app active again,
    /// so prompting on every activation would loop.
    func offerBiometrics() async {
        guard !offeredBiometrics, biometricKind != nil else { return }
        await useBiometrics()
    }

    func useBiometrics() async {
        guard biometricKind != nil else { return }
        offeredBiometrics = true
        let attempt = lockCount
        if await biometrics.authenticate(configuration.text.biometricsReason), state == .locked, attempt == lockCount {
            state = .unlocked
        }
    }

    func didEnterBackground() {
        if configuration.relockAfter <= 0 {
            lock()
        } else if state == .unlocked {
            backgroundedAt = vault.uptime()
        } else {
            lock()
        }
    }

    func willEnterForeground() {
        guard let start = backgroundedAt else { return }
        backgroundedAt = nil
        if vault.uptime() - start >= configuration.relockAfter { lock() }
    }

    private func begin(_ next: AfterConfirming) {
        guard state == .unlocked else { return }
        canCancel = true
        afterConfirming = next
        state = method == nil ? .settingUp : .confirming
        refreshWait()
    }
}
