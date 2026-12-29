import Testing
@testable import AIProofPasscodes

struct EntryTests {
    @Test func everyLayoutHoldsEachSymbolOnce() {
        var rng = SeededRNG(state: 1)
        var pad = PadEntry(symbolCount: 10, length: 12, shuffle: .everyTap, using: &rng)
        for position in 0..<10 {
            #expect(pad.layout.sorted() == Array(0..<10))
            pad.press(position: position, using: &rng)
        }
    }

    @Test func deleteAndCompletion() {
        var rng = SeededRNG(state: 2)
        var pad = PadEntry(symbolCount: 10, length: 2, shuffle: .everyTap, using: &rng)
        pad.deleteLast()
        let first = pad.layout[3]
        pad.press(position: 3, using: &rng)
        pad.press(position: 1, using: &rng)
        #expect(pad.isComplete && pad.symbols[0] == first)
        pad.press(position: 1, using: &rng)
        #expect(pad.symbols.count == 2)

        var other = PadEntry(symbolCount: 10, length: 2, shuffle: .everyTap, using: &rng)
        other.press(position: 0, using: &rng)
        other.deleteLast()
        #expect(other.symbols.isEmpty)
    }

    @Test func everyMazeCanBeSolved() {
        var rng = SeededRNG(state: 3)
        for start in 0..<Maze.cellCount {
            let maze = Maze(start: start, flagCount: 7, using: &rng)
            #expect(maze.flags.count == 7 && maze.flags[start] == nil)
            #expect(Set(maze.flags.values) == Set(0..<7))
            for cell in 0..<Maze.cellCount { #expect(maze.path(from: start, to: cell, maxSteps: 49) != nil) }
        }
    }

    @Test func drawingFollowsTheMazeAndPicksOnLift() {
        var rng = SeededRNG(state: 4)
        var entry = MazeEntry(flagCount: 7, maxLength: 4, using: &rng)
        let start = entry.position
        let (cell, flag) = entry.maze.flags.first!
        let path = entry.maze.path(from: start, to: cell, maxSteps: 49)!
        for step in path { entry.drag(to: step) }
        #expect(entry.position == cell && entry.trail == [start] + path)
        let picked = entry.lift(using: &rng)
        #expect(picked)
        #expect(entry.stops == [flag] && entry.trail == [cell])
    }

    @Test func wallsBlockAndEmptyCellsPickNothing() {
        var rng = SeededRNG(state: 5)
        var entry = MazeEntry(flagCount: 7, maxLength: 4, using: &rng)
        let start = entry.position
        for cell in 0..<Maze.cellCount where entry.maze.path(from: start, to: cell, maxSteps: 4) == nil {
            entry.drag(to: cell)
            #expect(entry.position == start)
        }
        let picked = entry.lift(using: &rng)
        #expect(!picked && entry.stops.isEmpty)
    }

    @Test func goingBackShortensTheLine() {
        var rng = SeededRNG(state: 6)
        var entry = MazeEntry(flagCount: 7, maxLength: 4, using: &rng)
        let start = entry.position
        entry.drag(to: entry.maze.openings[start].first!)
        entry.drag(to: start)
        #expect(entry.trail == [start])
    }

    @Test func easySecretsAreRejected() {
        #expect(UnlockMethod.passcode.isTooEasy([1, 1, 1, 1, 1, 1]))
        #expect(UnlockMethod.passcode.isTooEasy([1, 2, 3, 4, 5, 6]))
        #expect(UnlockMethod.passcode.isTooEasy([5, 4, 3, 2, 1, 0]))
        #expect(!UnlockMethod.passcode.isTooEasy([2, 8, 0, 5, 1, 9]))
        #expect(UnlockMethod.maze.isTooEasy([3, 3, 3, 3]))
        #expect(!UnlockMethod.colors.isTooEasy([0, 1, 2, 3, 4, 5]))
    }
}
