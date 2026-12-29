#if os(iOS)
import SwiftUI

/// Enters one secret with the given method, then calls `onComplete`.
/// Give it a new `id` to start again.
struct SecretPad: View {
    let method: UnlockMethod
    let lengths: ClosedRange<Int>
    let configuration: AppLock.Configuration
    let onComplete: ([Int]) -> Void

    var body: some View {
        switch method {
        case .passcode, .colors:
            KeyPad(method: method, length: lengths.upperBound, configuration: configuration, onComplete: onComplete)
        case .maze:
            MazePad(lengths: lengths, onComplete: onComplete)
        }
    }
}

private struct ProgressDots: View {
    let count: Int
    let total: Int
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
        .accessibilityLabel("\(count) of \(total) entered")
    }
}

private struct KeyPad: View {
    let method: UnlockMethod
    let showsPickedColors: Bool
    let onComplete: ([Int]) -> Void
    @Environment(\.lockTheme) private var theme
    @State private var entry: PadEntry

    init(method: UnlockMethod, length: Int, configuration: AppLock.Configuration, onComplete: @escaping ([Int]) -> Void) {
        self.method = method
        showsPickedColors = method == .colors && configuration.showsPickedColors
        self.onComplete = onComplete
        var rng = SystemRandomNumberGenerator()
        _entry = State(initialValue: PadEntry(
            symbolCount: method.symbolCount, length: length, shuffle: configuration.shuffle, using: &rng
        ))
    }

    var body: some View {
        VStack(spacing: 28) {
            ProgressDots(
                count: entry.symbols.count, total: entry.length,
                picked: showsPickedColors ? entry.symbols.map { theme.colors[$0] } : nil
            )
            Grid(horizontalSpacing: 24, verticalSpacing: 16) {
                GridRow { key(0); key(1); key(2) }
                GridRow { key(3); key(4); key(5) }
                GridRow { key(6); key(7); key(8) }
                GridRow {
                    Color.clear.frame(width: 76, height: 1)
                    if method == .passcode { key(9) } else { Color.clear.frame(width: 76, height: 1) }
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
                    .frame(width: 76, height: 76)
                    .background(theme.surface, in: .circle)
                    .contentShape(.circle)
            } else {
                Image(systemName: theme.colors[symbol].systemImage)
                    .font(.system(size: 30))
                    .foregroundStyle(theme.symbolInk)
                    .frame(width: 76, height: 76)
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
                .frame(width: 76, height: method == .passcode ? 76 : 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("Delete")
    }
}

private struct MazePad: View {
    let lengths: ClosedRange<Int>
    let onComplete: ([Int]) -> Void
    @Environment(\.lockTheme) private var theme
    @State private var entry: MazeEntry

    init(lengths: ClosedRange<Int>, onComplete: @escaping ([Int]) -> Void) {
        self.lengths = lengths
        self.onComplete = onComplete
        var rng = SystemRandomNumberGenerator()
        _entry = State(initialValue: MazeEntry(
            flagCount: UnlockMethod.maze.symbolCount, maxLength: lengths.upperBound, using: &rng
        ))
    }

    var body: some View {
        VStack(spacing: 20) {
            ProgressDots(count: entry.stops.count, total: lengths.upperBound)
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
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { follow($0.location, cell: cell) }
                    .onEnded { drag in
                        follow(drag.location, cell: cell)
                        var rng = SystemRandomNumberGenerator()
                        if entry.lift(using: &rng) { didPick() }
                    })
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 380)
            Text("Drag from the dot. Lift on a flag to pick it.")
                .font(theme.captionFont)
                .foregroundStyle(theme.secondaryText)
            if lengths.lowerBound < lengths.upperBound {
                Button("Done") { onComplete(entry.stops) }
                    .buttonStyle(.borderedProminent)
                    .disabled(entry.stops.count < lengths.lowerBound || entry.isComplete)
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
