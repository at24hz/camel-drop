/// Grid coordinate. `x` grows to the right, `y` grows downward (row 0 is the top of the board).
public struct Point: Hashable, Sendable {
    public var x: Int
    public var y: Int
    public init(_ x: Int, _ y: Int) { self.x = x; self.y = y }

    public static func + (a: Point, b: Point) -> Point { Point(a.x + b.x, a.y + b.y) }
}

/// The seven four-cell block shapes.
public enum PieceType: Int, CaseIterable, Hashable, Sendable {
    case i, o, t, s, z, j, l

    /// Side length of the square bounding box the shape rotates inside.
    var boxSize: Int {
        switch self {
        case .i: 4
        case .o: 2
        default: 3
        }
    }

    /// Cells in the spawn orientation, relative to the top-left of the bounding box.
    var spawnCells: [Point] {
        switch self {
        case .i: [Point(0, 1), Point(1, 1), Point(2, 1), Point(3, 1)]
        case .o: [Point(0, 0), Point(1, 0), Point(0, 1), Point(1, 1)]
        case .t: [Point(1, 0), Point(0, 1), Point(1, 1), Point(2, 1)]
        case .s: [Point(1, 0), Point(2, 0), Point(0, 1), Point(1, 1)]
        case .z: [Point(0, 0), Point(1, 0), Point(1, 1), Point(2, 1)]
        case .j: [Point(0, 0), Point(0, 1), Point(1, 1), Point(2, 1)]
        case .l: [Point(2, 0), Point(0, 1), Point(1, 1), Point(2, 1)]
        }
    }

    /// Column of the bounding box's left edge when the piece spawns on a 10-wide board.
    var spawnColumn: Int { self == .o ? 4 : 3 }

    /// Pre-computed cells for every rotation: each state is the previous one turned
    /// 90° clockwise inside the bounding box, which matches the standard rotation states.
    fileprivate static let cellTable: [[[Point]]] = PieceType.allCases.map { type in
        var states: [[Point]] = [type.spawnCells]
        for _ in 1..<4 {
            let n = type.boxSize
            states.append(states.last!.map { Point(n - 1 - $0.y, $0.x) })
        }
        return states
    }

    public func cells(_ rotation: Rotation) -> [Point] {
        PieceType.cellTable[rawValue][rotation.rawValue]
    }
}

/// Rotation state: spawn, right (one turn clockwise), two turns, left.
public enum Rotation: Int, CaseIterable, Hashable, Sendable {
    case spawn = 0, right, reverse, left

    public var clockwise: Rotation { Rotation(rawValue: (rawValue + 1) % 4)! }
    public var counterClockwise: Rotation { Rotation(rawValue: (rawValue + 3) % 4)! }
}

/// A piece in play: its shape, rotation and the board position of its bounding box.
public struct ActivePiece: Hashable, Sendable {
    public var type: PieceType
    public var rotation: Rotation
    public var origin: Point

    public init(type: PieceType, rotation: Rotation = .spawn, origin: Point) {
        self.type = type
        self.rotation = rotation
        self.origin = origin
    }

    /// Absolute board cells occupied by this piece.
    public var cells: [Point] { type.cells(rotation).map { $0 + origin } }

    public func moved(dx: Int = 0, dy: Int = 0) -> ActivePiece {
        var copy = self
        copy.origin = origin + Point(dx, dy)
        return copy
    }
}
