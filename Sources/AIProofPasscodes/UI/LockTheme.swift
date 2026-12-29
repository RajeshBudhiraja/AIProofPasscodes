#if os(iOS)
import SwiftUI

/// The look of the lock screens. Change what you need and pass it to `.appLock(_:theme:)` or `SecretPad`.
///
///     var theme = LockTheme()
///     theme.tint = .purple
///     theme.keyFont = .custom("Avenir Next", size: 32)
public struct LockTheme: Sendable {
    // MARK: Fonts

    public var titleFont = Font.title2.weight(.semibold)
    public var bodyFont = Font.body
    public var captionFont = Font.footnote
    /// Digits on the passcode pad.
    public var keyFont = Font.system(size: 32)

    // MARK: Colors

    /// Buttons, and the line drawn through the maze.
    public var tint = Color.accentColor
    /// Text on a button filled with `tint`. Use a dark color with a light tint.
    public var onTint = Color.white
    public var background = Color(.systemBackground)
    public var text = Color.primary
    public var secondaryText = Color.secondary
    public var error = Color.red
    /// Behind passcode keys and the choices shown during setup.
    public var surface = Color(.secondarySystemBackground)
    public var keyText = Color.primary
    public var mazeWall = Color.primary
    /// The shape drawn on top of each color and flag.
    public var symbolInk = Color.black.opacity(0.75)
    /// Forces light or dark. Nil follows the system.
    public var colorScheme: ColorScheme?

    // MARK: Symbols

    /// The nine choices of the colors method.
    ///
    /// Secrets are saved by position in this list, so reordering it changes what
    /// existing users have to tap. Restyling an entry in place is safe.
    public var colors = LockSymbol.defaultColors
    /// The seven flags of the maze method. The same rule about order applies.
    public var flags = LockSymbol.defaultFlags

    public init() {}

    func validate() {
        precondition(colors.count == UnlockMethod.colors.symbolCount, "LockTheme.colors needs exactly 9 entries")
        precondition(flags.count == UnlockMethod.maze.symbolCount, "LockTheme.flags needs exactly 7 entries")
    }
}

/// One color or flag the user can pick.
public struct LockSymbol: Sendable {
    /// What VoiceOver calls it.
    public var name: String
    /// An SF Symbol. Give each entry its own, so people who cannot tell the colors apart can use the shapes.
    public var systemImage: String
    public var color: Color

    public init(name: String, systemImage: String, color: Color) {
        self.name = name
        self.systemImage = systemImage
        self.color = color
    }

    public static let defaultColors = [
        LockSymbol(name: "Red circle", systemImage: "circle.fill", color: Color(red: 0.93, green: 0.36, blue: 0.35)),
        LockSymbol(name: "Yellow triangle", systemImage: "triangle.fill", color: Color(red: 0.99, green: 0.84, blue: 0.30)),
        LockSymbol(name: "Green square", systemImage: "square.fill", color: Color(red: 0.45, green: 0.76, blue: 0.36)),
        LockSymbol(name: "Blue star", systemImage: "star.fill", color: Color(red: 0.36, green: 0.62, blue: 0.96)),
        LockSymbol(name: "Purple heart", systemImage: "heart.fill", color: Color(red: 0.68, green: 0.52, blue: 0.93)),
        LockSymbol(name: "Gray hexagon", systemImage: "hexagon.fill", color: Color(white: 0.75)),
        LockSymbol(name: "Orange diamond", systemImage: "diamond.fill", color: Color(red: 0.97, green: 0.58, blue: 0.22)),
        LockSymbol(name: "Teal drop", systemImage: "drop.fill", color: Color(red: 0.36, green: 0.83, blue: 0.82)),
        LockSymbol(name: "Pink pentagon", systemImage: "pentagon.fill", color: Color(red: 0.98, green: 0.66, blue: 0.80)),
    ]

    public static let defaultFlags = [
        ("Sun", "sun.max.fill"), ("Moon", "moon.fill"), ("Star", "star.fill"), ("Heart", "heart.fill"),
        ("Bolt", "bolt.fill"), ("Leaf", "leaf.fill"), ("Cloud", "cloud.fill"),
    ].map { LockSymbol(name: "\($0.0) flag", systemImage: $0.1, color: Color(red: 0.98, green: 0.80, blue: 0.35)) }
}

private struct LockThemeKey: EnvironmentKey {
    static let defaultValue = LockTheme()
}

extension EnvironmentValues {
    var lockTheme: LockTheme {
        get { self[LockThemeKey.self] }
        set { self[LockThemeKey.self] = newValue }
    }
}

extension ClosedRange<Int> {
    /// "4" or "4 to 8".
    var text: String { lowerBound == upperBound ? "\(lowerBound)" : "\(lowerBound) to \(upperBound)" }
}

extension UnlockMethod {
    var title: String {
        switch self {
        case .passcode: "Passcode"
        case .colors: "Colors"
        case .maze: "Maze route"
        }
    }

    var image: String {
        switch self {
        case .passcode: "circle.grid.3x3.fill"
        case .colors: "paintpalette.fill"
        case .maze: "point.topleft.down.to.point.bottomright.curvepath.fill"
        }
    }

    func explanation(_ configuration: AppLock.Configuration) -> String {
        switch self {
        case .passcode: "\(configuration.passcodeLength) digits. The keys move after every tap."
        case .colors: "\(configuration.colorsLength) colors in an order you choose. Repeats are fine."
        case .maze: "A route past \(configuration.mazeLength.text) flags. The maze changes after every stop."
        }
    }
}
#endif
