#if os(iOS)
import SwiftUI

/// Just the pad, for apps that already have a lock of their own.
///
/// It enters one secret with the given method, then calls `onComplete` with the symbols picked:
/// digits for a passcode, positions in `LockTheme.colors` or `LockTheme.flags` otherwise.
/// Give it a new `id` to start again.
///
/// Pass an `AttemptLimiter` to make users wait after too many wrong tries. The pad hides itself
/// while the screen is recorded. Saving and checking the secret is up to the app;
/// `.appLock(_:)` does that too.
public struct SecretPad: View {
    let method: UnlockMethod
    let lengths: ClosedRange<Int>
    let configuration: AppLock.Configuration
    let limiter: AttemptLimiter?
    let theme: LockTheme?
    let onComplete: ([Int]) -> Void
    @Environment(\.lockTheme) private var inheritedTheme
    @Environment(\.isSceneCaptured) private var isCaptured

    /// - Parameters:
    ///   - lengths: How many symbols to enter. A maze with a range shows a Finish button, enabled
    ///     once the lower bound is reached. The passcode and color pads finish at the upper bound.
    ///   - configuration: Uses `shuffle`, `showsPickedColors`, `hidesWhileRecorded` and `text`.
    ///   - limiter: Replaces the pad with a countdown while the user has to wait.
    public init(
        method: UnlockMethod,
        lengths: ClosedRange<Int>,
        configuration: AppLock.Configuration = AppLock.Configuration(),
        limiter: AttemptLimiter? = nil,
        theme: LockTheme = LockTheme(),
        onComplete: @escaping ([Int]) -> Void
    ) {
        theme.validate()
        self.init(method: method, lengths: lengths, configuration: configuration, limiter: limiter, optionalTheme: theme, onComplete: onComplete)
    }

    /// Without a theme, the pad uses the one the lock screen put in the environment.
    init(
        method: UnlockMethod,
        lengths: ClosedRange<Int>,
        configuration: AppLock.Configuration,
        limiter: AttemptLimiter? = nil,
        optionalTheme: LockTheme?,
        onComplete: @escaping ([Int]) -> Void
    ) {
        self.method = method
        self.lengths = lengths
        self.configuration = configuration
        self.limiter = limiter
        theme = optionalTheme
        self.onComplete = onComplete
    }

    public var body: some View {
        let theme = theme ?? inheritedTheme
        Group {
            if isCaptured, configuration.hidesWhileRecorded {
                Label(configuration.text.recording, systemImage: "eye.slash")
                    .foregroundStyle(theme.text)
                    .padding()
            } else if let limiter, limiter.secondsToWait > 0 {
                WaitMessage(seconds: limiter.secondsToWait, text: configuration.text)
            } else {
                switch method {
                case .passcode, .colors:
                    KeyPad(method: method, length: lengths.upperBound, configuration: configuration, onComplete: onComplete)
                case .maze:
                    MazePad(lengths: lengths, text: configuration.text, onComplete: onComplete)
                }
            }
        }
        .task(id: limiter.map { $0.secondsToWait > 0 }) {
            limiter?.refresh()
            while let limiter, limiter.secondsToWait > 0, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                limiter.refresh()
            }
        }
        .font(theme.bodyFont)
        .tint(theme.tint)
        .environment(\.lockTheme, theme)
    }
}

struct WaitMessage: View {
    let seconds: Int
    let text: LockText
    @Environment(\.lockTheme) private var theme

    var body: some View {
        Text(text.wait(seconds))
            .monospacedDigit()
            .foregroundStyle(theme.text)
            .multilineTextAlignment(.center)
    }
}

private struct ProgressDots: View {
    let count: Int
    let total: Int
    let text: LockText
    /// The colors picked so far, or nil to show plain dots.
    var picked: [LockSymbol]?
    @Environment(\.lockTheme) private var theme

    var body: some View {
        HStack(spacing: picked == nil ? 14 : 10) {
            ForEach(0..<total, id: \.self) { index in
                if let picked, index < picked.count {
                    Image(systemName: picked[index].systemImage)
                        .font(.system(size: 14))
                        .foregroundStyle(theme.symbolInk)
                        .frame(width: 32, height: 32)
                        .background(picked[index].color, in: .circle)
                } else {
                    Circle()
                        .strokeBorder(theme.secondaryText, lineWidth: 1)
                        .background(Circle().fill(index < count ? theme.text : .clear))
                        .frame(width: picked == nil ? 12 : 32, height: picked == nil ? 12 : 32)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(text.progress(count, total))
    }
}

private struct KeyPad: View {
    let method: UnlockMethod
    let showsPickedColors: Bool
    let text: LockText
    let onComplete: ([Int]) -> Void
    @Environment(\.lockTheme) private var theme
    @State private var entry: PadEntry

    init(method: UnlockMethod, length: Int, configuration: AppLock.Configuration, onComplete: @escaping ([Int]) -> Void) {
        self.method = method
        showsPickedColors = method == .colors && configuration.showsPickedColors
        text = configuration.text
        self.onComplete = onComplete
        var rng = SystemRandomNumberGenerator()
        _entry = State(initialValue: PadEntry(
            symbolCount: method.symbolCount, length: length, shuffle: configuration.shuffle, using: &rng
        ))
    }

    var body: some View {
        VStack(spacing: 28) {
            ProgressDots(
                count: entry.symbols.count, total: entry.length, text: text,
                picked: showsPickedColors ? entry.symbols.map { theme.colors[$0] } : nil
            )
            Grid(horizontalSpacing: 24, verticalSpacing: 16) {
                GridRow { key(0); key(1); key(2) }
                GridRow { key(3); key(4); key(5) }
                GridRow { key(6); key(7); key(8) }
                GridRow {
                    Color.clear.frame(width: theme.keySize, height: 1)
                    if method == .passcode { key(9) } else { Color.clear.frame(width: theme.keySize, height: 1) }
                    deleteButton
                }
            }
            .buttonStyle(.plain)
        }
        // The same tick for every key: feedback must not depend on what was pressed.
        .sensoryFeedback(.selection, trigger: entry.symbols.count)
        // Keys change places at once. Animating the move would show where each symbol went.
        .transaction { $0.animation = nil }
    }

    private func key(_ position: Int) -> some View {
        let symbol = entry.layout[position]
        return Button {
            var rng = SystemRandomNumberGenerator()
            entry.press(position: position, using: &rng)
            if entry.isComplete { onComplete(entry.symbols) }
        } label: {
            if method == .passcode {
                Text(symbol, format: .number)
                    .font(theme.keyFont)
                    .foregroundStyle(theme.keyText)
                    .frame(width: theme.keySize, height: theme.keySize)
                    .background(theme.surface, in: .circle)
                    .contentShape(.circle)
            } else {
                Image(systemName: theme.colors[symbol].systemImage)
                    .font(.system(size: theme.keySize * 0.4))
                    .foregroundStyle(theme.symbolInk)
                    .frame(width: theme.keySize, height: theme.keySize)
                    .background(theme.colors[symbol].color, in: .circle)
                    .contentShape(.circle)
            }
        }
        .accessibilityLabel(method == .passcode ? "\(symbol)" : theme.colors[symbol].name)
    }

    private var deleteButton: some View {
        Button {
            entry.deleteLast()
        } label: {
            Image(systemName: "delete.left")
                .font(.title2)
                .foregroundStyle(theme.text)
                .frame(width: theme.keySize, height: method == .passcode ? theme.keySize : 44)
                .contentShape(.rect)
        }
        .accessibilityLabel(text.delete)
    }
}

private struct MazePad: View {
    let lengths: ClosedRange<Int>
    let text: LockText
    let onComplete: ([Int]) -> Void
    @Environment(\.lockTheme) private var theme
    @State private var entry: MazeEntry

    init(lengths: ClosedRange<Int>, text: LockText, onComplete: @escaping ([Int]) -> Void) {
        self.lengths = lengths
        self.text = text
        self.onComplete = onComplete
        var rng = SystemRandomNumberGenerator()
        _entry = State(initialValue: MazeEntry(
            flagCount: UnlockMethod.maze.symbolCount, maxLength: lengths.upperBound, using: &rng
        ))
    }

    var body: some View {
        VStack(spacing: 20) {
            ProgressDots(count: entry.stops.count, total: lengths.upperBound, text: text)
            GeometryReader { proxy in
                let cell = proxy.size.width / CGFloat(Maze.side)
                ZStack {
                    MazeWalls(maze: entry.maze).stroke(theme.mazeWall, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    TrailShape(cells: entry.trail)
                        .stroke(.tint, style: StrokeStyle(lineWidth: cell * 0.2, lineCap: .round, lineJoin: .round))
                    ForEach(entry.maze.flags.sorted { $0.key < $1.key }, id: \.key) { position, flag in
                        Image(systemName: theme.flags[flag].systemImage)
                            .font(.system(size: cell * 0.42))
                            .foregroundStyle(theme.symbolInk)
                            .frame(width: cell * 0.72, height: cell * 0.72)
                            .background(theme.flags[flag].color, in: .rect(cornerRadius: 6))
                            // VoiceOver users cannot draw, so activating a flag picks it.
                            .accessibilityElement()
                            .accessibilityLabel(theme.flags[flag].name)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { pick(flag) }
                            .position(center(of: position, cell: cell))
                    }
                    Circle().fill(.tint)
                        .frame(width: cell * 0.4)
                        .position(center(of: entry.position, cell: cell))
                }
                .contentShape(.rect)
                // Ahead of any scroll view or sheet around the pad, which would steal the drag.
                .highPriorityGesture(DragGesture(minimumDistance: 0)
                    .onChanged { follow($0.location, cell: cell) }
                    .onEnded { drag in
                        follow(drag.location, cell: cell)
                        var rng = SystemRandomNumberGenerator()
                        if entry.lift(using: &rng) { didPick() }
                    })
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: theme.mazeMaxWidth)
            Text(text.mazeHint)
                .font(theme.captionFont)
                .foregroundStyle(theme.secondaryText)
            if lengths.lowerBound < lengths.upperBound {
                let isDisabled = entry.stops.count < lengths.lowerBound || entry.isComplete
                Button { onComplete(entry.stops) } label: {
                    Text(text.finishRoute).foregroundStyle(isDisabled ? theme.secondaryText : theme.onTint)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isDisabled)
            }
        }
        .sensoryFeedback(.selection, trigger: entry.stops.count)
        .transaction { $0.animation = nil }
    }

    private func follow(_ point: CGPoint, cell: CGFloat) {
        let column = Int((point.x / cell).rounded(.down))
        let row = Int((point.y / cell).rounded(.down))
        guard (0..<Maze.side).contains(column), (0..<Maze.side).contains(row) else { return }
        entry.drag(to: row * Maze.side + column)
    }

    private func pick(_ flag: Int) {
        var rng = SystemRandomNumberGenerator()
        if entry.pick(flag: flag, using: &rng) { didPick() }
    }

    private func didPick() {
        if entry.isComplete { onComplete(entry.stops) }
    }

    private func center(of position: Int, cell: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(position % Maze.side) + 0.5) * cell, y: (CGFloat(position / Maze.side) + 0.5) * cell)
    }
}

private struct MazeWalls: Shape {
    let maze: Maze

    func path(in rect: CGRect) -> Path {
        let cell = rect.width / CGFloat(Maze.side)
        var path = Path(rect)
        for index in 0..<Maze.cellCount {
            let right = CGFloat(index % Maze.side + 1) * cell
            let bottom = CGFloat(index / Maze.side + 1) * cell
            if index % Maze.side < Maze.side - 1, !maze.openings[index].contains(index + 1) {
                path.move(to: CGPoint(x: right, y: bottom - cell))
                path.addLine(to: CGPoint(x: right, y: bottom))
            }
            if index / Maze.side < Maze.side - 1, !maze.openings[index].contains(index + Maze.side) {
                path.move(to: CGPoint(x: right - cell, y: bottom))
                path.addLine(to: CGPoint(x: right, y: bottom))
            }
        }
        return path
    }
}

private struct TrailShape: Shape {
    let cells: [Int]

    func path(in rect: CGRect) -> Path {
        let cell = rect.width / CGFloat(Maze.side)
        var path = Path()
        path.addLines(cells.map {
            CGPoint(x: (CGFloat($0 % Maze.side) + 0.5) * cell, y: (CGFloat($0 / Maze.side) + 0.5) * cell)
        })
        return path
    }
}
#endif
