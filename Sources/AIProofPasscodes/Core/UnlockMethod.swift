/// A secret the user can enter when Face ID / Touch ID is unavailable or declined.
public enum UnlockMethod: String, Codable, CaseIterable, Sendable {
    /// Digits on a keypad.
    case passcode
    /// Six colors out of nine, in order.
    case colors
    /// A route through a maze that stops at four or more flags, in order.
    case maze

    /// How many different symbols the user chooses from at each step.
    var symbolCount: Int {
        switch self {
        case .passcode: 10
        case .colors: 9
        case .maze: 7
        }
    }

    /// The lengths a new secret may have.
    func allowedLengths(passcodeLength: Int) -> ClosedRange<Int> {
        switch self {
        case .passcode: passcodeLength...passcodeLength
        case .colors: 6...6
        case .maze: 4...8
        }
    }

    /// True for secrets an attacker would try first.
    func isTooEasy(_ symbols: [Int]) -> Bool {
        if Set(symbols).count < 2 { return true }
        guard self == .passcode else { return false }
        let steps = Set(zip(symbols, symbols.dropFirst()).map { ($1 - $0 + 10) % 10 })
        return steps == [1] || steps == [9]
    }
}

/// When the keys of the passcode and color pads change places.
public enum KeyShuffle: Sendable {
    /// After every tap. Tap positions reveal nothing about the secret.
    case everyTap
    /// Once per attempt. Faster to type, but an observer learns which symbols repeat.
    case everyAttempt
}
