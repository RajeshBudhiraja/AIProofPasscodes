import Testing
@testable import AIProofPasscodes

/// An attacker who sees every tap position, or every drawn line, without error.
/// It cannot see the screen. See the README for that case.
struct AttackerTests {
    /// Positions tapped while entering `secret`.
    func tap(_ secret: [Int], _ method: UnlockMethod, _ shuffle: KeyShuffle, _ rng: inout SeededRNG) -> [Int] {
        var pad = PadEntry(symbolCount: method.symbolCount, length: secret.count, shuffle: shuffle, using: &rng)
        return secret.map { symbol in
            let position = pad.layout.firstIndex(of: symbol)!
            pad.press(position: position, using: &rng)
            return position
        }
    }

    /// Largest deviation from a uniform spread, as a chi-square statistic.
    func chiSquare(_ counts: [Int]) -> Double {
        let expected = Double(counts.reduce(0, +)) / Double(counts.count)
        return counts.reduce(0) { $0 + (Double($1) - expected) * (Double($1) - expected) / expected }
    }

    @Test func fixedKeypadGivesTheSecretAway() {
        // Control: with a keypad that never moves, position is the secret.
        let fixed = Array(0..<10), secret = [2, 8, 0, 5, 1, 9]
        let seen = secret.map { fixed.firstIndex(of: $0)! }
        #expect(seen.map { fixed[$0] } == secret)
    }

    @Test(arguments: [(UnlockMethod.passcode, [2, 8, 0, 5, 1, 9]), (.colors, [0, 0, 1, 8, 5, 0])])
    func tapPositionsAreUniformForEverySecret(method: UnlockMethod, secret: [Int]) {
        var rng = SeededRNG(state: 7)
        var counts = Array(repeating: Array(repeating: 0, count: method.symbolCount), count: secret.count)
        for _ in 0..<20_000 {
            for (step, position) in tap(secret, method, .everyTap, &rng).enumerated() { counts[step][position] += 1 }
        }
        // 33.7 is beyond the 99.99th percentile for 9 degrees of freedom.
        for step in counts { #expect(chiSquare(step) < 33.7) }
    }

    @Test func repeatedSymbolsAreInvisibleWhenShufflingEveryTap() {
        var rng = SeededRNG(state: 11)
        let samples = 20_000
        func samePlaceRate(_ secret: [Int]) -> Double {
            Double((0..<samples).count { _ in let t = tap(secret, .passcode, .everyTap, &rng); return t[0] == t[1] }) / Double(samples)
        }
        #expect(abs(samePlaceRate([4, 4, 1, 2, 3, 5]) - 0.1) < 0.01)
        #expect(abs(samePlaceRate([4, 7, 1, 2, 3, 5]) - 0.1) < 0.01)
    }

    @Test func repeatedSymbolsShowWhenShufflingEveryAttempt() {
        var rng = SeededRNG(state: 13)
        for _ in 0..<100 {
            let seen = tap([4, 4, 1, 2, 3, 5], .passcode, .everyAttempt, &rng)
            #expect(seen[0] == seen[1])
            #expect(seen[1] != seen[2])
        }
    }

    @Test func mazeStopsAreEquallyLikelyToBeAnyFlag() {
        // For a finger that lifts in a given region, count which flag was really there.
        var rng = SeededRNG(state: 17)
        for secret in [[0, 0, 0, 0], [6, 2, 4, 1]] {
            var ends = Array(repeating: 0, count: Maze.cellCount)
            var sameCell = 0
            for _ in 0..<10_000 {
                var entry = MazeEntry(flagCount: 7, maxLength: 4, using: &rng)
                for flag in secret {
                    let goal = entry.maze.flags.first { $0.value == flag }!.key
                    if goal == entry.position { sameCell += 1 }
                    ends[goal] += 1
                    entry.pick(flag: flag, using: &rng)
                }
            }
            #expect(sameCell == 0)
            #expect(chiSquare(ends) < 90) // 99.98th percentile for 48 degrees of freedom
        }
    }

    @Test func mazeLineLengthDoesNotDependOnTheFlag() {
        var rng = SeededRNG(state: 19)
        var totals = Array(repeating: 0.0, count: 7)
        let samples = 8_000
        for _ in 0..<samples {
            let entry = MazeEntry(flagCount: 7, maxLength: 4, using: &rng)
            for (cell, flag) in entry.maze.flags {
                totals[flag] += Double(entry.maze.path(from: entry.position, to: cell, maxSteps: 49)!.count)
            }
        }
        let averages = totals.map { $0 / Double(samples) }
        #expect(averages.max()! - averages.min()! < 0.6)
    }
}
