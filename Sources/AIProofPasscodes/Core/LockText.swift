import Foundation

/// Every text the lock and the pads show or speak, in English unless changed.
///
///     var text = LockText()
///     text.unlockPasscode = String(localized: "Enter your PIN")
///     configuration.text = text
///
/// Names of colors and flags are in `LockTheme`.
public struct LockText: Sendable {
    // MARK: Unlocking

    public var unlockPasscode = "Enter your passcode"
    public var unlockColors = "Tap your colors in order"
    public var unlockMaze = "Draw your route"
    public var confirmPasscode = "Enter your current passcode"
    public var confirmColors = "Tap your current colors"
    public var confirmMaze = "Draw your current route"
    public var wrong = "That’s not right. Try again."
    /// Shown while waiting after too many wrong tries. Receives the seconds left.
    public var wait: @Sendable (Int) -> String = {
        "Too many tries. Try again in \(Duration.seconds($0).formatted(.units(width: .wide)))."
    }
    /// Receives "Face ID", "Touch ID" or "Optic ID".
    public var useBiometrics: @Sendable (String) -> String = { "Use \($0)" }
    /// The reason in the system's Touch ID prompt.
    public var biometricsReason = "Unlock the app"

    // MARK: Setup

    public var chooseMethod = "Choose how to unlock"
    public var biometricsFallback = "Used when Face ID or Touch ID isn’t available."
    public var passcodeName = "Passcode"
    public var colorsName = "Colors"
    public var mazeName = "Maze route"
    /// These receive the configured length.
    public var passcodeExplanation: @Sendable (Int) -> String = { "\($0) digits. The keys move after every tap." }
    public var colorsExplanation: @Sendable (Int) -> String = { "\($0) colors in an order you choose. Repeats are fine." }
    public var mazeExplanation: @Sendable (ClosedRange<Int>) -> String = {
        "A route past \(LockText.range($0)) flags. The maze changes after every stop."
    }
    public var createPasscode = "Create a passcode"
    public var createColors: @Sendable (Int) -> String = { "Tap \($0) colors" }
    public var createMaze: @Sendable (ClosedRange<Int>) -> String = { "Pick \(LockText.range($0)) flags" }
    public var repeatPasscode = "Enter it again"
    public var repeatColors = "Tap them again, in order"
    public var repeatMaze = "Draw the same route again"
    public var mismatch = "Those didn’t match. Start again."
    public var tooEasy = "That’s too easy to guess. Try another."
    public var saveFailed = "Couldn’t save it. Try again."

    // MARK: Pads

    public var mazeHint = "Drag from the dot. Lift on a flag to pick it."
    /// Not "Done", which apps often use for closing the screen the pad is on.
    public var finishRoute = "Finish route"
    public var delete = "Delete"
    /// Spoken by VoiceOver. Receives how many are entered, and how many there can be.
    public var progress: @Sendable (Int, Int) -> String = { "\($0) of \($1) entered" }
    public var recording = "Your screen is being recorded or mirrored. Stop it to continue."

    // MARK: Buttons and errors

    public var cancel = "Cancel"
    public var back = "Back"
    public var tryAgain = "Try again"
    public var unreadableTitle = "Can’t open the lock"
    public var unreadableMessage = "Your saved unlock method could not be read."

    public init() {}

    /// "4" or "4 to 8".
    private static func range(_ range: ClosedRange<Int>) -> String {
        range.lowerBound == range.upperBound ? "\(range.lowerBound)" : "\(range.lowerBound) to \(range.upperBound)"
    }

    func name(_ method: UnlockMethod) -> String {
        switch method {
        case .passcode: passcodeName
        case .colors: colorsName
        case .maze: mazeName
        }
    }

    func unlock(_ method: UnlockMethod, confirming: Bool) -> String {
        switch method {
        case .passcode: confirming ? confirmPasscode : unlockPasscode
        case .colors: confirming ? confirmColors : unlockColors
        case .maze: confirming ? confirmMaze : unlockMaze
        }
    }
}
