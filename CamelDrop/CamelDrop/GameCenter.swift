import GameKit
import Observation
import SwiftUI
import GameCore

/// Game Center sign-in, score submission and the leaderboard sheet.
/// Everything is optional: when the player is not signed in, the game just keeps local bests.
@MainActor
@Observable
final class GameCenter {
    static let shared = GameCenter()

    private(set) var isAuthenticated = false
    /// Sign-in screen GameKit asks us to present, if any.
    var signInController: UIViewController?

    func authenticate() {
        GKLocalPlayer.local.authenticateHandler = { controller, _ in
            MainActor.assumeIsolated {
                let center = GameCenter.shared
                if let controller {
                    center.signInController = controller
                } else {
                    center.signInController = nil
                    center.isAuthenticated = GKLocalPlayer.local.isAuthenticated
                }
            }
        }
    }

    /// Leaderboard IDs; create matching leaderboards in App Store Connect.
    /// Sprint is stored in hundredths of a second and must be set to "low to high".
    static func leaderboardID(for mode: GameMode) -> String {
        switch mode {
        case .marathon: "cameldrop.marathon.score"
        case .sprint(let lines): "cameldrop.sprint\(lines).time"
        case .ultra(let seconds): "cameldrop.ultra\(Int(seconds)).score"
        }
    }

    func submit(_ value: Double, for mode: GameMode) {
        guard isAuthenticated else { return }
        let score = mode.ranksByTime ? Int((value * 100).rounded()) : Int(value)
        let id = GameCenter.leaderboardID(for: mode)
        Task {
            try? await GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local,
                                                 leaderboardIDs: [id])
        }
    }

    func showLeaderboards() {
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
    }
}

/// Hosts GameKit's sign-in screen in a SwiftUI sheet.
struct SignInHost: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
