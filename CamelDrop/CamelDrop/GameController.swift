import Foundation
import Observation
import GameCore

/// What the SwiftUI layer shows. Only republished when something actually changes,
/// so the per-frame tick does not redraw the whole view tree.
struct HUDState: Equatable {
    var score = 0
    var level = 1
    var lines = 0
    var holdPiece: PieceType?
    var canHold = true
    var next: [PieceType] = []
    var status: GameStatus = .playing
    /// Two mode-specific readouts, e.g. LEVEL/LINES, LEFT/TIME, TIME/LINES.
    var stats: [HUDStat] = []

    var statsLine: String { stats.map { "\($0.title) \($0.value)" }.joined(separator: " · ") }
}

struct HUDStat: Equatable, Hashable {
    var title: String
    var value: String
}

/// Owns the engine, drives it from the frame loop and turns input into engine actions.
@MainActor
@Observable
final class GameController {
    private(set) var hud = HUDState()
    /// Bumped on every line clear so the mascot can celebrate.
    private(set) var cheers = 0
    /// The latest thing the camel should react to. A new `id` means "play it again".
    private(set) var reaction = MascotReaction(kind: .none, id: 0)
    /// The stack has reached the top few rows: the camel gets nervous.
    private(set) var inDanger = false
    /// Set once the run ends (game over or goal reached).
    private(set) var result: RunResult?

    var mode: GameMode { config.mode }

    @ObservationIgnored private(set) var game: Game
    @ObservationIgnored private var autoRepeat = AutoRepeat()
    @ObservationIgnored private var heldDirection: AutoRepeat.Direction?
    @ObservationIgnored private var suspendedUntil: Date?
    /// Direction of the latest sideways move (-1 / +1), so the camel looks the right way.
    @ObservationIgnored private var lastMoveDirection = 0
    /// Called with the events of every tick, for effects.
    @ObservationIgnored var onEvents: (([GameEvent]) -> Void)?

    private let config: GameConfig

    init(config: GameConfig = GameConfig(seed: UInt64.random(in: 0...UInt64.max))) {
        self.config = config
        game = Game(config: config)
        #if DEBUG
        // Demo setup for checking effects: `defaults write com.cameldrop.app CDDemoClear -bool YES`.
        if UserDefaults.standard.bool(forKey: "CDDemoClear") {
            game = Game(config: config, board: Board(rows: [
                "ZZSSOOTTJ.",
                "LLSSOOTJJ.",
                "LIIZZTTJL.",
                "IJJOOLLSS.",
            ]), first: .i)
        }
        #endif
        publish()
    }

    // MARK: Frame loop

    func tick(_ dt: Double) {
        guard game.status == .playing else { return }
        if let until = suspendedUntil {
            guard Date.now >= until else { return }
            suspendedUntil = nil
        }
        if let direction = heldDirection {
            let action: GameAction = direction == .left ? .moveLeft : .moveRight
            lastMoveDirection = direction == .left ? -1 : 1
            for _ in 0..<autoRepeat.update(deltaTime: dt) where !game.apply(action) { break }
        }
        game.update(deltaTime: dt)
        publish()
    }

    // MARK: Input

    func perform(_ action: GameAction) {
        if action == .moveLeft { lastMoveDirection = -1 }
        if action == .moveRight { lastMoveDirection = 1 }
        game.apply(action)
        publish()
    }

    func setSoftDrop(_ on: Bool) {
        game.isSoftDropping = on
    }

    /// Keyboard / button style input: move once now, then auto-repeat while held.
    func pressDirection(_ direction: AutoRepeat.Direction) {
        autoRepeat.delay = Settings.shared.moveDelay
        autoRepeat.rate = Settings.shared.moveRepeat
        heldDirection = direction
        autoRepeat.press(direction)
        perform(direction == .left ? .moveLeft : .moveRight)
    }

    func releaseDirection(_ direction: AutoRepeat.Direction) {
        autoRepeat.release(direction)
        if heldDirection == direction { heldDirection = nil }
    }

    /// Freezes time briefly, e.g. while the device folds and the layout changes.
    /// Held inputs are released, since the touches that held them are gone.
    func suspend(for seconds: Double) {
        suspendedUntil = Date.now + seconds
        heldDirection = nil
        game.isSoftDropping = false
    }

    func togglePause() {
        if game.status == .playing { game.pause() } else { game.resume() }
        publish()
    }

    func pause() {
        game.pause()
        publish()
    }

    func restart() {
        var next = config
        next.seed = UInt64.random(in: 0...UInt64.max)
        game = Game(config: next)
        heldDirection = nil
        result = nil
        publish()
    }

    private func publish() {
        let events = game.drainEvents()
        if !events.isEmpty { onEvents?(events) }
        for case .cleared(let clear, _) in events where clear.lines > 0 { cheers += 1 }
        if var kind = MascotReaction.Kind.strongest(in: events) {
            if case .move = kind { kind = .move(lastMoveDirection) }
            reaction = MascotReaction(kind: kind, id: reaction.id + 1)
        }
        let danger = stackReachesTop()
        if danger != inDanger { inDanger = danger }

        let state = HUDState(score: game.score, level: game.level, lines: game.lines,
                             holdPiece: game.holdPiece, canHold: game.canHold,
                             next: game.nextPieces, status: game.status, stats: stats())
        if state != hud { hud = state }

        if result == nil, game.status == .gameOver || game.status == .finished { finishRun() }
    }

    /// True when a locked block sits in the top six visible rows.
    private func stackReachesTop() -> Bool {
        let rows = Board.hiddenRows..<(Board.hiddenRows + 6)
        return rows.contains { y in game.board.cells[y].contains { $0 != nil } }
    }

    private func stats() -> [HUDStat] {
        switch config.mode {
        case .marathon:
            [HUDStat(title: "레벨", value: "\(game.level)"), HUDStat(title: "줄", value: "\(game.lines)")]
        case .sprint(let target):
            // Tenths keep the clock lively without redrawing the HUD every frame.
            [HUDStat(title: "남은 줄", value: "\(max(0, target - game.lines))"),
             HUDStat(title: "시간", value: Records.clock((game.elapsed * 10).rounded(.down) / 10, tenths: true))]
        case .ultra(let seconds):
            [HUDStat(title: "시간", value: Records.clock(seconds - game.elapsed, tenths: false)),
             HUDStat(title: "줄", value: "\(game.lines)")]
        }
    }

    /// Records the run as a local best.
    private func finishRun() {
        let mode = config.mode
        let value: Double? = switch mode {
        case .sprint: game.status == .finished ? game.elapsed : nil
        default: Double(game.score)
        }
        var isNewBest = false
        if let value, value > 0 {
            isNewBest = Records.submit(value, for: mode)
        }
        result = RunResult(mode: mode, value: value, isNewBest: isNewBest, best: Records.best(for: mode))
    }
}

/// Something that just happened on the board, for the mascot to act out.
struct MascotReaction: Equatable {
    enum Kind: Equatable {
        case none
        /// -1 left, +1 right.
        case move(Int)
        case rotate
        case hardDrop
        case hold
        /// Ordinary clear of 1–3 lines.
        case clear(Int)
        /// Four lines, a T-spin clear or a perfect clear.
        case bigClear
        case levelUp

        /// The most exciting thing among one update's events.
        static func strongest(in events: [GameEvent]) -> Kind? {
            var best: (rank: Int, kind: Kind)?
            func offer(_ rank: Int, _ kind: Kind) {
                if best == nil || rank > best!.rank { best = (rank, kind) }
            }
            for event in events {
                switch event {
                case .moved: offer(0, .move(0))
                case .rotated: offer(1, .rotate)
                case .held: offer(2, .hold)
                case .hardDropped: offer(3, .hardDrop)
                case .cleared(let clear, _) where clear.lines > 0:
                    if clear.lines >= 4 || clear.spin != .none || clear.perfectClear {
                        offer(6, .bigClear)
                    } else {
                        offer(4, .clear(clear.lines))
                    }
                case .levelUp: offer(5, .levelUp)
                default: break
                }
            }
            return best?.kind
        }
    }

    let kind: Kind
    let id: Int
}
