/// A secret being typed on a pad whose keys change places.
struct PadEntry {
    let length: Int
    let shuffle: KeyShuffle
    private(set) var symbols: [Int] = []
    /// `layout[position]` is the symbol shown at that position.
    private(set) var layout: [Int]

    init(symbolCount: Int, length: Int, shuffle: KeyShuffle, using rng: inout some RandomNumberGenerator) {
        self.length = length
        self.shuffle = shuffle
        layout = (0..<symbolCount).shuffled(using: &rng)
    }

    var isComplete: Bool { symbols.count == length }

    mutating func press(position: Int, using rng: inout some RandomNumberGenerator) {
        guard !isComplete else { return }
        symbols.append(layout[position])
        // Always a fresh uniform shuffle. Forcing keys to move away from their last
        // position would look more random but would link one tap to the next.
        if shuffle == .everyTap { layout.shuffle(using: &rng) }
    }

    mutating func deleteLast() {
        guard !isComplete else { return }
        _ = symbols.popLast()
    }
}
