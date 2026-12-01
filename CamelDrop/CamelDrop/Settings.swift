import Foundation
import Observation
import GameCore

/// Player preferences, saved to UserDefaults as they change.
@MainActor
@Observable
final class Settings {
    static let shared = Settings()

    var music: Bool { didSet { save(music, "music") } }
    var soundEffects: Bool { didSet { save(soundEffects, "sfx") } }
    var haptics: Bool { didSet { save(haptics, "haptics") } }
    var ghostPiece: Bool { didSet { save(ghostPiece, "ghost") } }
    /// Particles, squish, trails and shake. Reduce Motion turns them off regardless.
    var sparklyEffects: Bool { didSet { save(sparklyEffects, "effects") } }
    /// Seconds a sideways input is held before it starts repeating (DAS).
    var moveDelay: Double { didSet { save(moveDelay, "das") } }
    /// Seconds between repeated sideways moves (ARR). 0 slides straight to the wall.
    var moveRepeat: Double { didSet { save(moveRepeat, "arr") } }
    var startLevel: Int { didSet { save(startLevel, "startLevel") } }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            "music": true, "sfx": true, "haptics": true, "ghost": true, "effects": true,
            "das": 0.167, "arr": 0.033, "startLevel": 1,
        ])
        music = defaults.bool(forKey: "music")
        soundEffects = defaults.bool(forKey: "sfx")
        haptics = defaults.bool(forKey: "haptics")
        ghostPiece = defaults.bool(forKey: "ghost")
        sparklyEffects = defaults.bool(forKey: "effects")
        moveDelay = defaults.double(forKey: "das")
        moveRepeat = defaults.double(forKey: "arr")
        startLevel = defaults.integer(forKey: "startLevel")
    }

    private func save(_ value: Any, _ key: String) { defaults.set(value, forKey: key) }
}

// MARK: - Modes and records

extension GameMode {
    static let menu: [GameMode] = [.marathon, .sprint(lines: 40), .ultra(seconds: 120)]

    var title: String {
        switch self {
        case .marathon: "마라톤"
        case .sprint: "스프린트"
        case .ultra: "울트라"
        }
    }

    var blurb: String {
        switch self {
        case .marathon: "끝없이 · 10줄마다 빨라져요"
        case .sprint(let lines): "\(lines)줄을 최대한 빨리 지워요"
        case .ultra(let seconds): "\(Int(seconds) / 60)분 동안 최고 점수에 도전해요"
        }
    }

    var recordKey: String {
        switch self {
        case .marathon: "best.marathon"
        case .sprint(let lines): "best.sprint.\(lines)"
        case .ultra(let seconds): "best.ultra.\(Int(seconds))"
        }
    }

    /// Sprint is ranked by time (lower is better); the others by score.
    var ranksByTime: Bool {
        if case .sprint = self { return true }
        return false
    }
}

/// What a finished run produced, shown on the result card.
struct RunResult: Equatable {
    var mode: GameMode
    /// Score, or seconds for a sprint. Nil when the run does not count (sprint not completed).
    var value: Double?
    var isNewBest: Bool
    var best: Double?

    var valueText: String { value.map { Records.format($0, for: mode) } ?? "완주 실패" }
    var bestText: String? { best.map { "최고 " + Records.format($0, for: mode) } }
}

enum Records {
    static func best(for mode: GameMode, defaults: UserDefaults = .standard) -> Double? {
        defaults.object(forKey: mode.recordKey) as? Double
    }

    /// Stores `value` if it beats the saved best. Returns whether it did.
    @discardableResult
    static func submit(_ value: Double, for mode: GameMode, defaults: UserDefaults = .standard) -> Bool {
        let current = best(for: mode, defaults: defaults)
        let better = current.map { mode.ranksByTime ? value < $0 : value > $0 } ?? true
        if better { defaults.set(value, forKey: mode.recordKey) }
        return better
    }

    static func format(_ value: Double, for mode: GameMode) -> String {
        mode.ranksByTime ? clock(value, tenths: true) : Int(value).formatted()
    }

    static func clock(_ seconds: Double, tenths: Bool) -> String {
        let s = max(0, seconds)
        if tenths {
            let minutes = Int(s) / 60
            return String(format: "%d:%04.1f", minutes, s - Double(minutes * 60))
        }
        // Countdowns round up, so the clock shows 0:00 only when time is really out.
        let total = Int(s.rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
