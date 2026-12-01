public enum GameMode: Hashable, Sendable {
    /// Endless; speed rises every 10 lines.
    case marathon
    /// Clear a fixed number of lines as fast as possible.
    case sprint(lines: Int = 40)
    /// Score as much as possible before time runs out.
    case ultra(seconds: Double = 120)
}

public struct GameConfig: Hashable, Sendable {
    public var mode: GameMode = .marathon
    public var startLevel = 1
    public var previewCount = 5
    public var lockDelay = 0.5
    public var maxLockResets = 15
    /// Soft drop falls this many times faster than normal gravity.
    public var softDropFactor = 20.0
    public var seed: UInt64 = 0

    public init(mode: GameMode = .marathon, startLevel: Int = 1, seed: UInt64 = 0) {
        self.mode = mode
        self.startLevel = startLevel
        self.seed = seed
    }
}

public enum GameAction: Hashable, Sendable {
    case moveLeft, moveRight, rotateClockwise, rotateCounterClockwise, hardDrop, hold
}

public enum GameStatus: Hashable, Sendable {
    case playing, paused, gameOver, finished
}

/// Things that happened during an update, for the renderer, sound and haptics to react to.
public enum GameEvent: Hashable, Sendable {
    case spawned(PieceType)
    case moved
    case rotated
    case softDropped
    case hardDropped(distance: Int)
    case locked(PieceType, cells: [Point])
    case cleared(LineClear, rows: [Int])
    case held(PieceType)
    case levelUp(Int)
    case gameOver
    case finished
}

/// The whole game state. A value type with no UI or timing dependencies:
/// the host calls `apply(_:)` for input and `update(deltaTime:)` once per frame.
public struct Game: Sendable {
    public let config: GameConfig

    public private(set) var board = Board()
    public private(set) var active: ActivePiece?
    public private(set) var holdPiece: PieceType?
    public private(set) var canHold = true
    public private(set) var status: GameStatus = .playing
    public private(set) var score = 0
    public private(set) var lines = 0
    public private(set) var level: Int
    public private(set) var elapsed = 0.0
    /// -1 when no combo is running.
    public private(set) var combo = -1
    public private(set) var backToBack = false
    public private(set) var events: [GameEvent] = []

    /// Hold the soft-drop input down by setting this to true.
    public var isSoftDropping = false

    private var randomizer: BagRandomizer
    fileprivate(set) var queue: [PieceType] = []
    private var gravityTimer = 0.0
    private var lockTimer = 0.0
    private var lockResets = 0
    private var lowestRow = 0
    private var lastMoveWasRotation = false
    private var lastKickIndex = 0

    public init(config: GameConfig = GameConfig()) {
        self.config = config
        level = max(1, config.startLevel)
        randomizer = BagRandomizer(seed: config.seed)
        refillQueue()
        spawnNext()
    }

    /// Starts from a prepared board, for tests and puzzles.
    public init(config: GameConfig = GameConfig(), board: Board, first: PieceType? = nil) {
        self.init(config: config)
        self.board = board
        events.removeAll()
        if let first { spawn(first) } else if let a = active { spawn(a.type) }
    }

    // MARK: - Queries

    /// Upcoming pieces, nearest first.
    public var nextPieces: [PieceType] { Array(queue.prefix(config.previewCount)) }

    /// Where the active piece would land if hard-dropped.
    public var ghost: ActivePiece? {
        guard var p = active else { return nil }
        while board.fits(p.moved(dy: 1)) { p = p.moved(dy: 1) }
        return p
    }

    public var isOnGround: Bool {
        guard let p = active else { return false }
        return !board.fits(p.moved(dy: 1))
    }

    /// Remaining lines (sprint) or seconds (ultra); nil in marathon.
    public var remainingGoal: Double? {
        switch config.mode {
        case .marathon: nil
        case .sprint(let target): Double(max(0, target - lines))
        case .ultra(let seconds): max(0, seconds - elapsed)
        }
    }

    public mutating func drainEvents() -> [GameEvent] {
        defer { events.removeAll() }
        return events
    }

    // MARK: - Control

    public mutating func pause() { if status == .playing { status = .paused } }
    public mutating func resume() { if status == .paused { status = .playing } }

    /// Applies one input. Returns false when it had no effect (blocked, not allowed, not playing).
    @discardableResult
    public mutating func apply(_ action: GameAction) -> Bool {
        guard status == .playing, active != nil else { return false }
        switch action {
        case .moveLeft: return shift(-1)
        case .moveRight: return shift(1)
        case .rotateClockwise: return rotate(clockwise: true)
        case .rotateCounterClockwise: return rotate(clockwise: false)
        case .hardDrop: hardDrop(); return true
        case .hold: return hold()
        }
    }

    /// Advances time: gravity, soft drop, lock delay and timed goals.
    public mutating func update(deltaTime dt: Double) {
        guard status == .playing, dt > 0 else { return }
        elapsed += dt

        if case .ultra(let seconds) = config.mode, elapsed >= seconds {
            finish()
            return
        }
        guard active != nil else { return }

        let base = gravityInterval(level: level)
        let interval = isSoftDropping ? base / config.softDropFactor : base
        gravityTimer += dt
        while gravityTimer >= interval {
            gravityTimer -= interval
            guard stepDown() else { gravityTimer = 0; break }
            if isSoftDropping {
                score += Scoring.softDropPerCell
                events.append(.softDropped)
            }
        }

        if isOnGround {
            lockTimer += dt
            if lockTimer >= config.lockDelay { lock() }
        }
    }

    // MARK: - Movement

    private mutating func shift(_ dx: Int) -> Bool {
        guard let p = active, board.fits(p.moved(dx: dx)) else { return false }
        active = p.moved(dx: dx)
        lastMoveWasRotation = false
        didMoveOrRotate()
        events.append(.moved)
        return true
    }

    private mutating func rotate(clockwise: Bool) -> Bool {
        guard let p = active else { return false }
        let target = clockwise ? p.rotation.clockwise : p.rotation.counterClockwise
        for (index, offset) in Kicks.offsets(for: p.type, from: p.rotation, to: target).enumerated() {
            var candidate = p
            candidate.rotation = target
            candidate.origin = p.origin + offset
            if board.fits(candidate) {
                active = candidate
                lastMoveWasRotation = true
                lastKickIndex = index
                didMoveOrRotate()
                events.append(.rotated)
                return true
            }
        }
        return false
    }

    /// Moves the piece down one row; false when it is resting on something.
    private mutating func stepDown() -> Bool {
        guard let p = active, board.fits(p.moved(dy: 1)) else { return false }
        active = p.moved(dy: 1)
        lastMoveWasRotation = false
        lockTimer = 0
        trackLowestRow()
        return true
    }

    private mutating func hardDrop() {
        var distance = 0
        while stepDown() { distance += 1 }
        score += distance * Scoring.hardDropPerCell
        events.append(.hardDropped(distance: distance))
        lock()
    }

    private mutating func hold() -> Bool {
        guard canHold, let current = active?.type else { return false }
        let previous = holdPiece
        holdPiece = current
        canHold = false
        events.append(.held(current))
        if let previous { spawn(previous) } else { spawnNext() }
        return true
    }

    /// Lock-delay reset: a successful move on the ground restarts the timer, up to a limit.
    private mutating func didMoveOrRotate() {
        trackLowestRow()
        if isOnGround || lockTimer > 0, lockResets < config.maxLockResets {
            lockResets += 1
            lockTimer = 0
        }
    }

    /// Reaching a new lowest row gives the piece a fresh set of lock resets.
    private mutating func trackLowestRow() {
        guard let p = active else { return }
        let bottom = p.cells.map(\.y).max() ?? 0
        if bottom > lowestRow {
            lowestRow = bottom
            lockResets = 0
        }
    }

    // MARK: - Spawning and locking

    private mutating func refillQueue() {
        while queue.count < max(config.previewCount, 1) + 1 {
            queue.append(randomizer.next())
        }
    }

    private mutating func spawnNext() {
        let type = queue.removeFirst()
        refillQueue()
        spawn(type)
    }

    private mutating func spawn(_ type: PieceType) {
        var piece = ActivePiece(type: type, origin: Point(type.spawnColumn, 0))
        guard board.fits(piece) else {
            active = nil
            endGame()
            return
        }
        // Drop one row right away when there is room, so the piece shows at the top edge.
        if board.fits(piece.moved(dy: 1)) { piece = piece.moved(dy: 1) }
        active = piece
        gravityTimer = 0
        lockTimer = 0
        lockResets = 0
        lowestRow = piece.cells.map(\.y).max() ?? 0
        lastMoveWasRotation = false
        lastKickIndex = 0
        events.append(.spawned(type))
    }

    private mutating func lock() {
        guard let p = active else { return }
        let spin = detectSpin(p)
        board.place(p)
        active = nil
        events.append(.locked(p.type, cells: p.cells))

        // Lock out: the whole piece came to rest above the visible field.
        if p.cells.allSatisfy({ $0.y < Board.hiddenRows }) {
            endGame()
            return
        }

        let rows = board.clearFullRows()
        scoreLock(lines: rows.count, spin: spin, rows: rows)
        guard status == .playing else { return }

        canHold = true
        spawnNext()
    }

    private mutating func scoreLock(lines cleared: Int, spin: SpinKind, rows: [Int]) {
        combo = cleared > 0 ? combo + 1 : -1
        guard cleared > 0 || spin != .none else { return }

        let scoringLevel = level
        var clear = LineClear(lines: cleared, spin: spin, combo: max(combo, 0),
                              backToBack: false, perfectClear: false, points: 0)
        var points = Scoring.basePoints(lines: cleared, spin: spin) * scoringLevel

        if cleared > 0 {
            if clear.isDifficult {
                if backToBack {
                    points = points * 3 / 2
                    clear.backToBack = true
                }
                backToBack = true
            } else {
                backToBack = false
            }
            if combo > 0 { points += 50 * combo * scoringLevel }
            if board.isEmpty {
                clear.perfectClear = true
                points += Scoring.perfectClearPoints(lines: cleared) * scoringLevel
            }
        }

        clear.points = points
        score += points
        events.append(.cleared(clear, rows: rows))

        guard cleared > 0 else { return }
        lines += cleared
        let newLevel = max(1, config.startLevel) + lines / 10
        if case .marathon = config.mode, newLevel > level {
            level = newLevel
            events.append(.levelUp(level))
        }
        if case .sprint(let target) = config.mode, lines >= target {
            finish()
        }
    }

    /// T-spin check: the last action was a rotation and three of the four corners
    /// around the T's center are filled. It is a full spin when both corners on the
    /// pointed side are filled, or when the far kick (fifth test) was used.
    private func detectSpin(_ p: ActivePiece) -> SpinKind {
        guard p.type == .t, lastMoveWasRotation else { return .none }
        let corners = [Point(0, 0), Point(2, 0), Point(2, 2), Point(0, 2)].map { $0 + p.origin }
        let filled = corners.map { board.isBlocked($0) }
        guard filled.filter({ $0 }).count >= 3 else { return .none }

        let front: (Int, Int) = switch p.rotation {
        case .spawn: (0, 1)
        case .right: (1, 2)
        case .reverse: (2, 3)
        case .left: (3, 0)
        }
        if (filled[front.0] && filled[front.1]) || lastKickIndex == 4 { return .full }
        return .mini
    }

    private mutating func endGame() {
        status = .gameOver
        events.append(.gameOver)
    }

    private mutating func finish() {
        status = .finished
        active = nil
        events.append(.finished)
    }
}

extension Game {
    /// Test hook: forces the next pieces to come out in this order.
    mutating func setUpcoming(_ types: [PieceType]) {
        queue.insert(contentsOf: types, at: 0)
    }
}
