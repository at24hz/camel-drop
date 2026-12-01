import Foundation

public enum SpinKind: Sendable, Hashable {
    case none, mini, full
}

/// Result of locking one piece, used for score and for effects in the renderer.
public struct LineClear: Sendable, Hashable {
    public var lines: Int
    public var spin: SpinKind
    /// Counts consecutive clearing locks; 0 on the first clear of a chain.
    public var combo: Int
    public var backToBack: Bool
    public var perfectClear: Bool
    public var points: Int

    /// Four-line clears and spins that clear lines keep the back-to-back chain alive.
    public var isDifficult: Bool { lines == 4 || (spin != .none && lines > 0) }
}

enum Scoring {
    static func basePoints(lines: Int, spin: SpinKind) -> Int {
        switch spin {
        case .none: [0, 100, 300, 500, 800][min(lines, 4)]
        case .mini: [100, 200, 400, 400, 400][min(lines, 4)]
        case .full: [400, 800, 1200, 1600, 1600][min(lines, 4)]
        }
    }

    static func perfectClearPoints(lines: Int) -> Int {
        [0, 800, 1200, 1800, 2000][min(lines, 4)]
    }

    static let softDropPerCell = 1
    static let hardDropPerCell = 2
}

/// Seconds a piece takes to fall one row at the given level (standard curve).
public func gravityInterval(level: Int) -> Double {
    let l = Double(max(1, min(level, 20)) - 1)
    return pow(0.8 - l * 0.007, l)
}
