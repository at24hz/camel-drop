/// Small deterministic generator (SplitMix64) so games can be replayed from a seed.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// "7-bag" randomizer: deals all seven shapes in a shuffled order, then reshuffles.
public struct BagRandomizer: Sendable {
    private var rng: SeededGenerator
    private var bag: [PieceType] = []

    public init(seed: UInt64) { rng = SeededGenerator(seed: seed) }

    public mutating func next() -> PieceType {
        if bag.isEmpty {
            bag = PieceType.allCases.shuffled(using: &rng)
        }
        return bag.removeFirst()
    }
}
