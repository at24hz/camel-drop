import SwiftUI
import GameCore

@main
struct CamelDropApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}

/// Switches between the title screen and a game.
struct RootView: View {
    private enum Screen: Equatable {
        case title
        case game(GameMode, id: UUID)
    }

    @State private var screen: Screen = .title

    var body: some View {
        Group {
            switch screen {
            case .title:
                TitleScreen { mode in screen = .game(mode, id: UUID()) }
            case .game(let mode, let id):
                GameScreen(config: GameConfig(mode: mode,
                                              startLevel: mode == .marathon ? Settings.shared.startLevel : 1,
                                              seed: .random(in: 0...UInt64.max))) {
                    screen = .title
                }
                .id(id)
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.25), value: screen)
        .onAppear {
            SoundEngine.shared.start()
        }
    }
}
