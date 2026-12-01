/// Turns a held left/right input into repeated moves.
/// DAS: delay before repeating starts. ARR: time between repeats (0 = slide to the wall).
public struct AutoRepeat: Hashable, Sendable {
    public enum Direction: Hashable, Sendable { case left, right }

    public var delay: Double
    public var rate: Double
    public private(set) var direction: Direction?
    private var held = 0.0
    private var repeatTimer = 0.0

    public init(delay: Double = 0.167, rate: Double = 0.033) {
        self.delay = delay
        self.rate = rate
    }

    /// Call on press. The caller performs the first move itself right away.
    public mutating func press(_ direction: Direction) {
        self.direction = direction
        held = 0
        repeatTimer = 0
    }

    public mutating func release(_ direction: Direction) {
        if self.direction == direction { self.direction = nil }
    }

    /// Returns how many extra moves to perform this frame.
    public mutating func update(deltaTime dt: Double) -> Int {
        guard direction != nil else { return 0 }
        let before = held
        held += dt
        guard held >= delay else { return 0 }
        if rate <= 0 { return Board.width }
        // Time spent past the delay during this frame.
        repeatTimer += before < delay ? held - delay : dt
        var moves = before < delay ? 1 : 0
        while repeatTimer >= rate {
            repeatTimer -= rate
            moves += 1
        }
        return moves
    }
}
