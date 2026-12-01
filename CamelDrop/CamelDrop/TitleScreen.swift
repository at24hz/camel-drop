import SwiftUI
import GameCore

/// Home screen: pick a mode, open settings or the leaderboards.
struct TitleScreen: View {
    let onStart: (GameMode) -> Void
    @State private var showSettings = false
    private let gameCenter = GameCenter.shared

    var body: some View {
        ZStack {
            DesertBackground()
            GeometryReader { geo in
                let wide = geo.size.width > geo.size.height * 1.2 && geo.size.width > 700
                ScrollView {
                    VStack(spacing: 18) {
                        CamelMascot(mood: .happy, size: wide ? 96 : 110)
                        VStack(spacing: 4) {
                            TitleText(size: 42)
                            Text("젤리를 쌓고, 모래언덕을 넘어요")
                                .font(Theme.rounded(14, .semibold))
                                .foregroundStyle(Theme.label)
                        }

                        let cards = GameMode.menu.enumerated().map { index, mode in
                            ModeCard(mode: mode, colors: ModeCard.palette[index]) {
                                SoundEngine.shared.play(.tap)
                                onStart(mode)
                            }
                        }
                        if wide {
                            HStack(spacing: 14) { ForEach(cards.indices, id: \.self) { cards[$0] } }
                                .frame(maxWidth: 760)
                        } else {
                            VStack(spacing: 12) { ForEach(cards.indices, id: \.self) { cards[$0] } }
                                .frame(maxWidth: 420)
                        }

                        HStack(spacing: 12) {
                            SmallButton(symbol: "gearshape.fill", title: "설정") { showSettings = true }
                            SmallButton(symbol: "trophy.fill", title: "순위표") {
                                gameCenter.showLeaderboards()
                            }
                            .disabled(!gameCenter.isAuthenticated)
                            .opacity(gameCenter.isAuthenticated ? 1 : 0.45)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
    }
}

private struct ModeCard: View {
    static let palette: [[UInt32]] = [[0xFF8FC7, 0xC77DFF], [0x5CE1E6, 0x4D96FF], [0xFFD93D, 0xFF9F45]]

    let mode: GameMode
    let colors: [UInt32]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title)
                        .font(Theme.rounded(22, .black))
                    Text(mode.blurb)
                        .font(Theme.rounded(12, .semibold))
                        .opacity(0.9)
                        .multilineTextAlignment(.leading)
                    if let best = Records.best(for: mode) {
                        Text("최고 " + Records.format(best, for: mode))
                            .font(Theme.rounded(12, .heavy))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(.white.opacity(0.25), in: Capsule())
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
                    .font(.system(size: 18, weight: .black))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.25), in: Circle())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 84)
            .background(
                LinearGradient(colors: colors.map { Color(UIColor(hex: $0)) },
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 24)
            )
            .background(RoundedRectangle(cornerRadius: 24)
                .fill(Color(UIColor(hex: colors[1]).shaded(-0.35))).offset(y: 5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.title). \(mode.blurb)")
    }
}
