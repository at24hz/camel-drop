import SwiftUI
import SpriteKit
import GameCore

struct GameScreen: View {
    @State private var controller: GameController
    @State private var scene: BoardScene
    @State private var touch = TouchTracker()
    @FocusState private var keyboardFocus: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var posture: HingePosture = .unavailable
    @State private var showSettings = false
    /// While half open: use the whole screen for a big board instead of the button-pad layout.
    @State private var bigBoard = false
    private let onExit: () -> Void

    init(config: GameConfig, onExit: @escaping () -> Void) {
        let controller = GameController(config: config)
        _controller = State(initialValue: controller)
        _scene = State(initialValue: BoardScene(controller: controller))
        self.onExit = onExit
    }

    var body: some View {
        ZStack {
            DesertBackground()
            HingeReader(posture: $posture).frame(width: 0, height: 0)

            // Content stays inside the safe area: the folded iPhone Duo keeps a system
            // vertical bar on one side, and nothing the player touches belongs under it.
            GeometryReader { geo in
                let mode = ScreenMode(size: geo.size, posture: posture, bigBoard: bigBoard)
                // The laptop layout is limited by the height of the upright half, so it gets
                // the thinnest top and bottom padding.
                let tight = mode == .laptop || mode == .laptopBig
                let area = CGSize(width: geo.size.width - 24, height: geo.size.height - (tight ? 4 : 16))
                let toggle = posture == .partiallyOpen ? BoardToggle(isBig: bigBoard, action: toggleBigBoard) : nil
                Group {
                    switch mode {
                    case .compact:
                        CompactLayout(controller: controller, scene: scene, area: area,
                                      gesture: dragGesture(cell:width:), boardToggle: toggle)
                    case .wide:
                        WideLayout(controller: controller, scene: scene, area: area,
                                   gesture: dragGesture(cell:width:), boardToggle: toggle)
                    case .tabletop:
                        TabletopLayout(controller: controller, scene: scene, area: area,
                                       gesture: dragGesture(cell:width:), boardToggle: toggle)
                    case .laptop:
                        LaptopLayout(controller: controller, scene: scene, area: area,
                                     gesture: dragGesture(cell:width:), boardToggle: toggle)
                    case .laptopBig:
                        LaptopBigLayout(controller: controller, scene: scene, area: area,
                                        gesture: dragGesture(cell:width:), boardToggle: toggle)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }

            if controller.hud.status != .playing {
                StatusOverlay(hud: controller.hud, result: controller.result,
                              onResume: controller.togglePause,
                              onRestart: controller.restart,
                              onSettings: { showSettings = true },
                              onMenu: onExit)
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .focusable()
        .focusEffectDisabled()
        .focused($keyboardFocus)
        .onKeyPress(phases: [.down, .up], action: handleKey)
        .onAppear { keyboardFocus = true }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller.pause() }
        }
        .onChange(of: posture) { _, newPosture in
            // The big-board choice belongs to this half-open session; folding or opening fully resets it.
            if newPosture != .partiallyOpen { bigBoard = false }
            // The layout jumps while the device folds; give the player a beat to re-grip.
            controller.suspend(for: 0.6)
        }
    }

    private func toggleBigBoard() {
        bigBoard.toggle()
        controller.suspend(for: 0.6)
    }

    // MARK: Touch controls

    /// Drag sideways to move one column per cell width, drag down slowly to soft drop,
    /// flick down to hard drop, flick up to hold, tap left/right half to rotate.
    private func dragGesture(cell: CGFloat, width: CGFloat) -> AnyGesture<DragGesture.Value> {
        AnyGesture(DragGesture(minimumDistance: 0)
            .onChanged { value in
                if touch.start == nil { touch = TouchTracker(start: .now) }
                let dx = value.translation.width, dy = value.translation.height

                let target = Int((dx / cell).rounded(.towardZero))
                while touch.columns < target { controller.perform(.moveRight); touch.columns += 1 }
                while touch.columns > target { controller.perform(.moveLeft); touch.columns -= 1 }

                let downward = dy > cell * 1.2 && dy > abs(dx) && value.velocity.height < 1400
                if downward != touch.softDropping {
                    touch.softDropping = downward
                    controller.setSoftDrop(downward)
                }
            }
            .onEnded { value in
                defer { touch = TouchTracker() }
                controller.setSoftDrop(false)

                let dx = value.translation.width, dy = value.translation.height
                let vy = value.velocity.height, vx = value.velocity.width
                let duration = Date.now.timeIntervalSince(touch.start ?? .now)

                if hypot(dx, dy) < 12, duration < 0.35 {
                    controller.perform(value.location.x < width / 2 ? .rotateCounterClockwise : .rotateClockwise)
                } else if vy > 1100, abs(vy) > abs(vx) * 1.5, dy > cell {
                    controller.perform(.hardDrop)
                } else if vy < -900, abs(vy) > abs(vx) * 1.5, dy < -cell {
                    controller.perform(.hold)
                }
            })
    }

    // MARK: Keyboard (simulator, iPad keyboards)

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let down = press.phase == .down
        switch press.key {
        case .leftArrow:
            down ? controller.pressDirection(.left) : controller.releaseDirection(.left)
        case .rightArrow:
            down ? controller.pressDirection(.right) : controller.releaseDirection(.right)
        case .downArrow:
            controller.setSoftDrop(down)
        case .upArrow where down, "x" where down:
            controller.perform(.rotateClockwise)
        case "z" where down:
            controller.perform(.rotateCounterClockwise)
        case .space where down:
            controller.perform(.hardDrop)
        case "c" where down:
            controller.perform(.hold)
        case .escape where down, "p" where down:
            controller.togglePause()
        default:
            return .ignored
        }
        return .handled
    }
}

private struct TouchTracker {
    var start: Date?
    var columns = 0
    var softDropping = false
}

// MARK: - Shared pieces

struct StatChip: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 1) {
            Text(title)
                .font(Theme.rounded(9, .bold))
                .tracking(1)
                .foregroundStyle(Theme.label)
            Text(value)
                .font(Theme.rounded(18).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.panelStroke, lineWidth: 1.5))
        .accessibilityElement(children: .combine)
    }
}

/// The camel acts out what happens on the board: it looks toward moves, wiggles on
/// rotations, squashes on hard drops, hops and grins on clears, spins on big clears,
/// gets nervous when the stack is high, naps while paused and gets dizzy on game over.
struct Mascot: View {
    let controller: GameController
    let size: CGFloat

    @State private var pose = Pose()
    @State private var look: CGFloat = 0
    @State private var celebrating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Offsets are fractions of the camel's size.
    struct Pose: Equatable {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var angle: Double = 0
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
    }

    var body: some View {
        let reaction = controller.reaction
        CamelMascot(mood: mood, size: size, look: look, trembling: controller.inDanger && controller.hud.status == .playing)
            .scaleEffect(x: pose.scaleX, y: pose.scaleY, anchor: .bottom)
            .rotationEffect(.degrees(pose.angle), anchor: .center)
            .offset(x: pose.x * size, y: pose.y * size)
            .task(id: reaction.id) { await play(reaction.kind) }
            .task(id: controller.cheers) {
                guard controller.cheers > 0 else { return }
                celebrating = true
                try? await Task.sleep(for: .seconds(1.2))
                celebrating = false
            }
    }

    private var mood: CamelMascot.Mood {
        switch controller.hud.status {
        case .paused: .sleepy
        case .gameOver: .dizzy
        case .finished: .happy
        case .playing: celebrating ? .happy : controller.inDanger ? .worried : .idle
        }
    }

    // MARK: Reactions

    /// Animates to `target`, then waits. Returns false if a newer reaction took over.
    private func go(_ target: Pose, _ animation: Animation, wait ms: Int) async -> Bool {
        withAnimation(animation) { pose = target }
        guard ms > 0 else { return !Task.isCancelled }
        try? await Task.sleep(for: .milliseconds(ms))
        return !Task.isCancelled
    }

    private func settle() {
        withAnimation(.spring(duration: 0.35, bounce: 0.45)) { pose = Pose(); look = 0 }
    }

    private func play(_ kind: MascotReaction.Kind) async {
        guard !reduceMotion else { return }
        switch kind {
        case .none:
            return

        case .move(let direction):
            let d = CGFloat(direction)
            withAnimation(.easeOut(duration: 0.1)) { look = d }
            guard await go(Pose(x: 0.05 * d, angle: -5 * Double(direction)), .spring(duration: 0.12), wait: 130) else { return }
            withAnimation(.spring(duration: 0.3, bounce: 0.4)) { pose = Pose() }
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { withAnimation(.easeInOut(duration: 0.3)) { look = 0 } }

        case .rotate:
            guard await go(Pose(angle: 12), .spring(duration: 0.1), wait: 100),
                  await go(Pose(angle: -8), .spring(duration: 0.12), wait: 120) else { return }
            settle()

        case .hardDrop:
            guard await go(Pose(scaleX: 1.18, scaleY: 0.78), .easeOut(duration: 0.07), wait: 80),
                  await go(Pose(y: -0.14, scaleX: 0.94, scaleY: 1.1), .easeOut(duration: 0.15), wait: 150) else { return }
            settle()

        case .hold:
            guard await go(Pose(y: -0.1), .easeOut(duration: 0.12), wait: 120) else { return }
            settle()

        case .clear(let lines):
            let height = 0.16 + 0.06 * CGFloat(lines)
            guard await go(Pose(scaleX: 1.1, scaleY: 0.88), .easeOut(duration: 0.07), wait: 70),
                  await go(Pose(y: -height, angle: -6, scaleX: 0.95, scaleY: 1.08), .easeOut(duration: 0.2), wait: 200) else { return }
            settle()

        case .bigClear:
            guard await go(Pose(scaleX: 1.15, scaleY: 0.82), .easeOut(duration: 0.08), wait: 80),
                  await go(Pose(y: -0.45, angle: 360), .easeOut(duration: 0.45), wait: 450) else { return }
            // Land: drop the full turn without animating it back.
            var instant = Transaction(); instant.disablesAnimations = true
            withTransaction(instant) { pose.angle = 0 }
            guard await go(Pose(scaleX: 1.15, scaleY: 0.85), .easeIn(duration: 0.15), wait: 150) else { return }
            settle()

        case .levelUp:
            for _ in 0..<2 {
                guard await go(Pose(y: -0.22), .easeOut(duration: 0.16), wait: 160),
                      await go(Pose(scaleX: 1.08, scaleY: 0.92), .easeIn(duration: 0.14), wait: 140) else { return }
            }
            settle()
        }
    }
}

// MARK: - Piece previews

struct PiecePanel: View {
    let title: String
    let pieces: [PieceType]
    let cell: CGFloat
    let dimmed: Bool

    var body: some View {
        VStack(spacing: cell * 0.7) {
            Text(title)
                .font(Theme.rounded(10, .heavy))
                .tracking(1)
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.candyGradient, in: Capsule())
            ForEach(Array(pieces.enumerated()), id: \.offset) { index, piece in
                MiniPiece(type: piece, cell: index == 0 ? cell : floor(cell * 0.8))
            }
            if pieces.isEmpty {
                Color.clear.frame(height: cell * 2)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.panelStroke, lineWidth: 1.5))
        .opacity(dimmed ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PieceType.spoken(title: title, pieces))
    }
}

struct MiniPiece: View {
    let type: PieceType
    let cell: CGFloat

    var body: some View {
        let cells = ActivePiece(type: type, origin: Point(0, 0)).cells
        let minX = cells.map(\.x).min() ?? 0, maxX = cells.map(\.x).max() ?? 0
        let minY = cells.map(\.y).min() ?? 0, maxY = cells.map(\.y).max() ?? 0
        let image = Image(uiImage: BlockArt.block(Theme.uiColor(type), size: cell))

        Canvas { context, _ in
            for c in cells {
                let rect = CGRect(x: CGFloat(c.x - minX) * cell, y: CGFloat(c.y - minY) * cell,
                                  width: cell, height: cell)
                context.draw(image, in: rect)
            }
        }
        .frame(width: CGFloat(maxX - minX + 1) * cell, height: CGFloat(maxY - minY + 1) * cell)
        .shadow(color: Theme.color(type).opacity(0.45), radius: 4)
    }
}

// MARK: - Overlays

private struct StatusOverlay: View {
    let hud: HUDState
    let result: RunResult?
    let onResume: () -> Void
    let onRestart: () -> Void
    let onSettings: () -> Void
    let onMenu: () -> Void

    var body: some View {
        ZStack {
            Color(UIColor(hex: 0x150B2B)).opacity(0.6).ignoresSafeArea()
            VStack(spacing: 14) {
                CamelMascot(mood: overlayMood, size: 80)
                Text(title)
                    .font(Theme.rounded(30, .black))
                    .foregroundStyle(Theme.titleGradient)
                    .multilineTextAlignment(.center)

                if let result {
                    VStack(spacing: 4) {
                        if result.isNewBest {
                            Text("신기록!")
                                .font(Theme.rounded(12, .black))
                                .tracking(1)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3)
                                .background(Theme.candyGradient, in: Capsule())
                        }
                        Text(result.mode.title.uppercased())
                            .font(Theme.rounded(11, .bold))
                            .tracking(1.5)
                            .foregroundStyle(Theme.label)
                        Text(result.valueText)
                            .font(Theme.rounded(28).monospacedDigit())
                            .foregroundStyle(.white)
                        if let best = result.bestText, !result.isNewBest {
                            Text(best)
                                .font(Theme.rounded(13, .bold))
                                .foregroundStyle(Theme.label)
                        }
                    }
                }

                if hud.status == .paused {
                    OverlayButton(title: "계속하기", colors: [0xFF8FC7, 0xC77DFF], action: onResume)
                }
                OverlayButton(title: hud.status == .paused ? "처음부터" : "다시 하기",
                              colors: [0x5CE1E6, 0x4D96FF], action: onRestart)
                HStack(spacing: 12) {
                    if hud.status == .paused {
                        SmallButton(symbol: "gearshape.fill", title: "설정", action: onSettings)
                    }
                    SmallButton(symbol: "house.fill", title: "메뉴", action: onMenu)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .background(Color(UIColor(hex: 0x2E1D52)).opacity(0.94), in: RoundedRectangle(cornerRadius: 32))
            .overlay(RoundedRectangle(cornerRadius: 32).stroke(Theme.pink.opacity(0.6), lineWidth: 3))
            .shadow(color: Theme.pink.opacity(0.35), radius: 20)
        }
    }

    private var title: String {
        switch hud.status {
        case .paused: "잠깐 쉬는 중"
        case .finished: "해냈어요!"
        default: "앗! 게임 오버"
        }
    }

    private var overlayMood: CamelMascot.Mood {
        switch hud.status {
        case .paused: .sleepy
        case .finished: .happy
        default: result?.isNewBest == true ? .happy : .dizzy
        }
    }
}

struct SmallButton: View {
    let symbol: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(Theme.rounded(14, .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(Theme.panel, in: Capsule())
                .overlay(Capsule().stroke(Theme.panelStroke, lineWidth: 1.5))
        }
    }
}

struct OverlayButton: View {
    let title: String
    let colors: [UInt32]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.rounded(18, .heavy))
                .foregroundStyle(.white)
                .frame(width: 200, height: 50)
                .background(
                    LinearGradient(colors: colors.map { Color(UIColor(hex: $0)) },
                                   startPoint: .leading, endPoint: .trailing),
                    in: Capsule()
                )
                .background(Capsule().fill(Color(UIColor(hex: colors[1]).shaded(-0.35))).offset(y: 4))
        }
    }
}

extension PieceType {
    /// Letter name read by VoiceOver, e.g. "T".
    var spokenName: String {
        switch self {
        case .i: "I"
        case .o: "O"
        case .t: "T"
        case .s: "S"
        case .z: "Z"
        case .j: "J"
        case .l: "L"
        }
    }

    /// "다음: T, O, I 블록" / "보관: 비어 있음".
    static func spoken(title: String, _ pieces: [PieceType]) -> String {
        pieces.isEmpty ? "\(title): 비어 있음" : "\(title): \(pieces.map(\.spokenName).joined(separator: ", ")) 블록"
    }
}
