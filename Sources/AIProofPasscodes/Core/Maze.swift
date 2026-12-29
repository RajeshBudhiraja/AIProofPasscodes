/// A square maze with exactly one route between any two cells, and seven flags in random cells.
struct Maze {
    static let side = 7
    static let cellCount = side * side

    /// `openings[cell]` holds the neighbours that can be reached without crossing a wall.
    private(set) var openings: [Set<Int>]
    /// Flag number by cell.
    private(set) var flags: [Int: Int]

    /// Flags go anywhere except `start`, so every flag needs a drawn line.
    init(start: Int, flagCount: Int, using rng: inout some RandomNumberGenerator) {
        openings = Array(repeating: [], count: Self.cellCount)
        var visited: Set<Int> = [start]
        var stack = [start]
        while let cell = stack.last {
            guard let next = Self.neighbours(of: cell).filter({ !visited.contains($0) }).randomElement(using: &rng) else {
                stack.removeLast()
                continue
            }
            openings[cell].insert(next)
            openings[next].insert(cell)
            visited.insert(next)
            stack.append(next)
        }
        let cells = (0..<Self.cellCount).filter { $0 != start }.shuffled(using: &rng)
        flags = Dictionary(uniqueKeysWithValues: zip(cells, 0..<flagCount))
    }

    static func neighbours(of cell: Int) -> [Int] {
        let (row, column) = cell.quotientAndRemainder(dividingBy: side)
        var result: [Int] = []
        if column > 0 { result.append(cell - 1) }
        if column < side - 1 { result.append(cell + 1) }
        if row > 0 { result.append(cell - side) }
        if row < side - 1 { result.append(cell + side) }
        return result
    }

    /// The cells to cross to reach `end`, excluding `start`. Nil if it takes more than `maxSteps`.
    func path(from start: Int, to end: Int, maxSteps: Int) -> [Int]? {
        var paths = [[start]]
        var visited: Set<Int> = [start]
        for _ in 0...maxSteps {
            if let found = paths.first(where: { $0.last == end }) { return Array(found.dropFirst()) }
            paths = paths.flatMap { path in
                openings[path[path.count - 1]].filter { visited.insert($0).inserted }.map { path + [$0] }
            }
        }
        return nil
    }
}

/// A route being drawn. The maze and all flags change after every stop.
struct MazeEntry {
    let flagCount: Int
    let maxLength: Int
    private(set) var stops: [Int] = []
    private(set) var maze: Maze
    /// Cells crossed since the last stop, ending at the finger.
    private(set) var trail: [Int]

    init(flagCount: Int, maxLength: Int, using rng: inout some RandomNumberGenerator) {
        self.flagCount = flagCount
        self.maxLength = maxLength
        let start = Int.random(in: 0..<Maze.cellCount, using: &rng)
        maze = Maze(start: start, flagCount: flagCount, using: &rng)
        trail = [start]
    }

    var position: Int { trail[trail.count - 1] }
    var isComplete: Bool { stops.count == maxLength }

    /// Follows the finger. A fast drag can skip cells, so short gaps are filled in; walls still block.
    mutating func drag(to cell: Int) {
        guard !isComplete, cell != position,
              let steps = maze.path(from: position, to: cell, maxSteps: 4) else { return }
        for step in steps {
            if trail.count > 1, trail[trail.count - 2] == step {
                trail.removeLast()
            } else {
                trail.append(step)
            }
        }
    }

    /// Picks the flag under the finger, if there is one.
    @discardableResult
    mutating func lift(using rng: inout some RandomNumberGenerator) -> Bool {
        guard let flag = maze.flags[position] else { return false }
        return pick(flag: flag, using: &rng)
    }

    /// Picks a flag directly. VoiceOver uses this because it cannot draw.
    @discardableResult
    mutating func pick(flag: Int, using rng: inout some RandomNumberGenerator) -> Bool {
        guard !isComplete, let cell = maze.flags.first(where: { $0.value == flag })?.key else { return false }
        stops.append(flag)
        trail = [cell]
        maze = Maze(start: cell, flagCount: flagCount, using: &rng)
        return true
    }
}
