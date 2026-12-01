/// The playfield. Rows `0..<hiddenRows` sit above the visible area so pieces can spawn there.
public struct Board: Hashable, Sendable {
    public static let width = 10
    public static let visibleRows = 20
    public static let hiddenRows = 2
    public static let height = visibleRows + hiddenRows

    /// `cells[y][x]`, `nil` when empty.
    public private(set) var cells: [[PieceType?]]

    public init() {
        cells = Array(repeating: Array(repeating: nil, count: Board.width), count: Board.height)
    }

    /// Builds a board from text rows (bottom rows last). `.` is empty; the letters
    /// I O T S Z J L fill with that shape's color, any other character with I.
    /// Handy for tests and puzzle setups.
    public init(rows: [String]) {
        self.init()
        let start = Board.height - rows.count
        let letters: [Character: PieceType] = ["I": .i, "O": .o, "T": .t, "S": .s, "Z": .z, "J": .j, "L": .l]
        for (i, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where x < Board.width && ch != "." {
                cells[start + i][x] = letters[ch] ?? .i
            }
        }
    }

    public static func contains(_ p: Point) -> Bool {
        p.x >= 0 && p.x < width && p.y >= 0 && p.y < height
    }

    public subscript(_ p: Point) -> PieceType? {
        Board.contains(p) ? cells[p.y][p.x] : nil
    }

    /// Out of bounds counts as occupied, so walls and the floor block movement.
    public func isBlocked(_ p: Point) -> Bool {
        !Board.contains(p) || cells[p.y][p.x] != nil
    }

    public func fits(_ piece: ActivePiece) -> Bool {
        piece.cells.allSatisfy { !isBlocked($0) }
    }

    public mutating func place(_ piece: ActivePiece) {
        for c in piece.cells where Board.contains(c) {
            cells[c.y][c.x] = piece.type
        }
    }

    /// Removes full rows and returns their indices (top to bottom, before removal).
    @discardableResult
    public mutating func clearFullRows() -> [Int] {
        let full = cells.indices.filter { y in cells[y].allSatisfy { $0 != nil } }
        guard !full.isEmpty else { return [] }
        let empty = Array(repeating: PieceType?.none, count: Board.width)
        let kept = cells.enumerated().filter { !full.contains($0.offset) }.map(\.element)
        cells = Array(repeating: empty, count: full.count) + kept
        return full
    }

    public var isEmpty: Bool { cells.allSatisfy { $0.allSatisfy { $0 == nil } } }
}
