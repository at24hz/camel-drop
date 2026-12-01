/// Wall-kick offsets tried, in order, when a rotation collides.
/// Tables are written with y pointing up (the usual notation) and flipped to the
/// board's y-down coordinates when read.
enum Kicks {
    private static let jlstz: [String: [(Int, Int)]] = [
        "01": [(0, 0), (-1, 0), (-1, 1), (0, -2), (-1, -2)],
        "10": [(0, 0), (1, 0), (1, -1), (0, 2), (1, 2)],
        "12": [(0, 0), (1, 0), (1, -1), (0, 2), (1, 2)],
        "21": [(0, 0), (-1, 0), (-1, 1), (0, -2), (-1, -2)],
        "23": [(0, 0), (1, 0), (1, 1), (0, -2), (1, -2)],
        "32": [(0, 0), (-1, 0), (-1, -1), (0, 2), (-1, 2)],
        "30": [(0, 0), (-1, 0), (-1, -1), (0, 2), (-1, 2)],
        "03": [(0, 0), (1, 0), (1, 1), (0, -2), (1, -2)],
    ]

    private static let i: [String: [(Int, Int)]] = [
        "01": [(0, 0), (-2, 0), (1, 0), (-2, -1), (1, 2)],
        "10": [(0, 0), (2, 0), (-1, 0), (2, 1), (-1, -2)],
        "12": [(0, 0), (-1, 0), (2, 0), (-1, 2), (2, -1)],
        "21": [(0, 0), (1, 0), (-2, 0), (1, -2), (-2, 1)],
        "23": [(0, 0), (2, 0), (-1, 0), (2, 1), (-1, -2)],
        "32": [(0, 0), (-2, 0), (1, 0), (-2, -1), (1, 2)],
        "30": [(0, 0), (1, 0), (-2, 0), (1, -2), (-2, 1)],
        "03": [(0, 0), (-1, 0), (2, 0), (-1, 2), (2, -1)],
    ]

    static func offsets(for type: PieceType, from: Rotation, to: Rotation) -> [Point] {
        if type == .o { return [Point(0, 0)] }
        let table = type == .i ? i : jlstz
        let key = "\(from.rawValue)\(to.rawValue)"
        return (table[key] ?? [(0, 0)]).map { Point($0.0, -$0.1) }
    }
}
