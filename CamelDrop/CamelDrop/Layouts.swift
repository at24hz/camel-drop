import SwiftUI
import SpriteKit
import GameCore

typealias BoardGesture = (_ cell: CGFloat, _ width: CGFloat) -> AnyGesture<DragGesture.Value>

/// Which arrangement fits the space the app has right now.
enum ScreenMode: Equatable {
    /// Tall and narrow (folded iPhone Duo, regular iPhones): everything above the board.
    case compact
    /// Roomy (unfolded flat, iPad): board in the middle, panels on both sides.
    case wide
    /// Half-open like a book (fold runs top to bottom): board on one page, a button pad on the other.
    case tabletop
    /// Half-open like a laptop (fold runs side to side): board on the upright half, pad on the flat half.
    case laptop
    /// Laptop posture after "크게": a big board over the fold and a slim one-row pad at the bottom.
    case laptopBig

    /// `bigBoard`: the player asked to ignore the fold and use the whole screen for a bigger board.
    init(size: CGSize, posture: HingePosture, bigBoard: Bool = false) {
        if posture == .partiallyOpen {
            // The fold runs across the shorter middle of the window.
            if size.width > size.height {
                self = bigBoard ? .wide : .tabletop
            } else {
                self = bigBoard ? .laptopBig : .laptop
            }
        } else if size.height / max(size.width, 1) >= 1.3 {
            self = .compact
        } else {
            self = .wide
        }
    }
}

/// Board size including the margin around the grid for the rounded frame.
private func boardFrame(cell: CGFloat) -> CGSize {
    CGSize(width: cell * 10 + BoardScene.margin * 2, height: cell * 20 + BoardScene.margin * 2)
}

/// Largest whole-point cell size that fits a board into `width` × `height`.
private func fittingCell(width: CGFloat, height: CGFloat) -> CGFloat {
    let m = BoardScene.margin * 2
    return max(4, floor(min((width - m) / 10, (height - m) / 20)))
}

private struct Board: View {
    let scene: BoardScene
    let cell: CGFloat

    var body: some View {
        let size = boardFrame(cell: cell)
        SpriteView(scene: scene, preferredFramesPerSecond: 120, options: [.allowsTransparency])
            .frame(width: size.width, height: size.height)
            .accessibilityElement()
            .accessibilityLabel("게임 보드")
            .accessibilityHint("좌우로 끌어 이동, 탭해서 회전, 아래로 튕겨 바로 내리기, 위로 튕겨 보관")
    }
}

// MARK: - Compact (folded)

/// One header row (hold, next, score, pause) and the board filling the rest.
struct CompactLayout: View {
    let controller: GameController
    let scene: BoardScene
    let area: CGSize
    let gesture: BoardGesture
    /// Shown only while the device is half open.
    var boardToggle: BoardToggle? = nil

    private let baseHeader: CGFloat = 62
    /// Taller header that makes room for a bigger camel when it rides there.
    private let camelHeader: CGFloat = 74
    private let spacing: CGFloat = 8

    var body: some View {
        let baseCell = fittingCell(width: area.width, height: area.height - baseHeader - spacing)
        let hud = controller.hud
        // The camel stands beside the board when there is room (rotated Duo, wide phones);
        // otherwise (folded Duo, narrower phones) it rides in a slightly taller header.
        let margin = (area.width - boardFrame(cell: baseCell).width) / 2
        let besideBoard = margin - 4 >= 56
        let headerHeight = besideBoard ? baseHeader : camelHeader
        let cell = besideBoard ? baseCell
            : fittingCell(width: area.width, height: area.height - headerHeight - spacing)
        let camel = besideBoard ? min(margin - 4, 110) : 70
        let holdWidth: CGFloat = besideBoard ? baseHeader : 54
        let nextRoom = area.width - holdWidth - (besideBoard ? 0 : camel + 6) - 160
        VStack(spacing: spacing) {
            HStack(spacing: 6) {
                HoldBox(piece: hud.holdPiece, dimmed: !hud.canHold, cell: 11)
                    .frame(width: holdWidth)
                NextStrip(pieces: Array(hud.next.prefix(nextRoom >= 150 ? 3 : 2)), cell: 11)
                if !besideBoard {
                    Mascot(controller: controller, size: camel)
                }
                VStack(alignment: .leading, spacing: 4) {
                    ScorePill(score: hud.score, compact: true)
                    Text(hud.statsLine)
                        .font(Theme.rounded(11, .bold))
                        .foregroundStyle(Theme.label)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .fixedSize(horizontal: besideBoard, vertical: false)
                .layoutPriority(1)
                HStack(spacing: 8) {
                    if let boardToggle { BoardSizeButton(toggle: boardToggle) }
                    PauseButton(paused: hud.status == .paused, action: controller.togglePause)
                }
            }
            .frame(width: area.width, height: headerHeight)

            ZStack(alignment: .bottomTrailing) {
                Board(scene: scene, cell: cell)
                    .frame(maxWidth: .infinity)
                if besideBoard {
                    // Right of the board, facing it.
                    Mascot(controller: controller, size: camel)
                        .padding(.trailing, max(0, (margin - camel) / 2))
                }
            }
            .frame(width: area.width)
        }
        .contentShape(Rectangle())
        .gesture(gesture(cell, area.width))
    }
}

// MARK: - Wide (unfolded flat)

/// Board in the middle at full height, panels on both sides.
struct WideLayout: View {
    let controller: GameController
    let scene: BoardScene
    let area: CGSize
    let gesture: BoardGesture
    /// Shown only while the device is half open.
    var boardToggle: BoardToggle? = nil

    private let spacing: CGFloat = 16

    var body: some View {
        let minSide: CGFloat = 130
        let cell = fittingCell(width: area.width - (minSide + spacing) * 2, height: area.height)
        let board = boardFrame(cell: cell)
        let side = min(220, (area.width - board.width) / 2 - spacing)
        let preview = floor(min(cell * 0.6, 18))
        let hud = controller.hud

        HStack(alignment: .top, spacing: spacing) {
            VStack(alignment: .leading, spacing: 12) {
                TitleText(size: 26)
                ScorePill(score: hud.score, compact: false)
                PiecePanel(title: "보관", pieces: hud.holdPiece.map { [$0] } ?? [],
                           cell: preview, dimmed: !hud.canHold)
                HStack(spacing: 8) {
                    ForEach(hud.stats, id: \.title) { StatChip(title: $0.title, value: $0.value) }
                }
                Spacer(minLength: 0)
                Mascot(controller: controller, size: min(cell * 3.2, side * 0.9))
                    .frame(maxWidth: .infinity)
            }
            .frame(width: side, height: board.height)

            Board(scene: scene, cell: cell)

            VStack(alignment: .trailing, spacing: 12) {
                HStack(spacing: 8) {
                    if let boardToggle { BoardSizeButton(toggle: boardToggle) }
                    PauseButton(paused: hud.status == .paused, action: controller.togglePause)
                }
                PiecePanel(title: "다음", pieces: hud.next, cell: preview, dimmed: false)
                Spacer(minLength: 0)
            }
            .frame(width: side, height: board.height)
        }
        .contentShape(Rectangle())
        .gesture(gesture(cell, area.width))
    }
}

// MARK: - Tabletop (half open)

/// The board sits on one page and a thumb-sized button pad on the other, so neither
/// crosses the fold. The fold of a book-style device runs down the middle of the window.
struct TabletopLayout: View {
    let controller: GameController
    let scene: BoardScene
    let area: CGSize
    let gesture: BoardGesture
    /// Shown only while the device is half open.
    var boardToggle: BoardToggle? = nil

    /// Keeps content off the crease.
    private let foldGutter: CGFloat = 40

    var body: some View {
        let page = (area.width - foldGutter) / 2
        let cell = fittingCell(width: page, height: area.height)
        let hud = controller.hud

        HStack(spacing: foldGutter) {
            Board(scene: scene, cell: cell)
                .frame(width: page, height: area.height)
                .contentShape(Rectangle())
                .gesture(gesture(cell, page))

            VStack(spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 6) {
                        TitleText(size: 22)
                        ScorePill(score: hud.score, compact: false)
                    }
                    Spacer(minLength: 8)
                    Mascot(controller: controller, size: 64)
                    HStack(spacing: 8) {
                    if let boardToggle { BoardSizeButton(toggle: boardToggle) }
                    PauseButton(paused: hud.status == .paused, action: controller.togglePause)
                }
                }
                HStack(spacing: 8) {
                    HoldBox(piece: hud.holdPiece, dimmed: !hud.canHold, cell: 13)
                        .frame(width: 72, height: 72)
                    NextStrip(pieces: Array(hud.next.prefix(4)), cell: 13)
                        .frame(height: 72)
                }
                Text(hud.statsLine)
                    .font(Theme.rounded(13, .bold))
                    .foregroundStyle(Theme.label)
                Spacer(minLength: 0)
                ControlPad(controller: controller, button: min(78, (page - 32) / 3))
            }
            .frame(width: page, height: area.height)
        }
    }
}

// MARK: - Laptop (half open, upright top half)

/// The fold runs across the middle of the window: the board stands on the upright top
/// half with the panels beside it, and the flat bottom half holds the button pad.
struct LaptopLayout: View {
    let controller: GameController
    let scene: BoardScene
    let area: CGSize
    let gesture: BoardGesture
    /// Shown only while the device is half open.
    var boardToggle: BoardToggle? = nil

    /// Keeps content off the crease.
    private let foldGutter: CGFloat = 24
    private let spacing: CGFloat = 12

    var body: some View {
        let page = (area.height - foldGutter) / 2
        let minSide: CGFloat = 110
        let cell = fittingCell(width: area.width - (minSide + spacing) * 2, height: page)
        let board = boardFrame(cell: cell)
        let side = min(180, (area.width - board.width) / 2 - spacing)
        let preview = floor(min(cell * 0.6, 15))
        let hud = controller.hud

        VStack(spacing: foldGutter) {
            // Upright half: watch here.
            HStack(alignment: .top, spacing: spacing) {
                VStack(spacing: 10) {
                    HoldBox(piece: hud.holdPiece, dimmed: !hud.canHold, cell: preview)
                        .frame(height: 80)
                    ForEach(hud.stats, id: \.title) { StatChip(title: $0.title, value: $0.value) }
                    Spacer(minLength: 0)
                    Mascot(controller: controller, size: min(side * 0.9, 110))
                }
                .frame(width: side, height: board.height)

                Board(scene: scene, cell: cell)
                    .contentShape(Rectangle())
                    .gesture(gesture(cell, board.width))

                VStack(alignment: .trailing, spacing: 10) {
                    HStack(spacing: 8) {
                    if let boardToggle { BoardSizeButton(toggle: boardToggle) }
                    PauseButton(paused: hud.status == .paused, action: controller.togglePause)
                }
                    PiecePanel(title: "다음", pieces: Array(hud.next.prefix(4)), cell: preview, dimmed: false)
                    Spacer(minLength: 0)
                }
                .frame(width: side, height: board.height)
            }
            .frame(height: page)

            // Flat half: play here.
            VStack(spacing: 14) {
                HStack {
                    TitleText(size: 22)
                    Spacer(minLength: 8)
                    ScorePill(score: hud.score, compact: false)
                }
                .frame(maxWidth: 420)
                Spacer(minLength: 0)
                ControlPad(controller: controller, button: min(88, (area.width - 28) / 3, (page - 80) / 2.8))
                Spacer(minLength: 0)
            }
            .frame(height: page)
        }
        .frame(width: area.width, height: area.height)
    }
}

// MARK: - Laptop, big board

/// Laptop posture with "크게": the board takes nearly the full height (its lower rows sit on
/// the flat half, past the fold), panels go beside it, and a slim row of buttons stays
/// along the bottom edge for the thumbs.
struct LaptopBigLayout: View {
    let controller: GameController
    let scene: BoardScene
    let area: CGSize
    let gesture: BoardGesture
    /// Shown only while the device is half open.
    var boardToggle: BoardToggle? = nil

    private let padHeight: CGFloat = 64
    private let spacing: CGFloat = 8

    var body: some View {
        let minSide: CGFloat = 92
        let cell = fittingCell(width: area.width - (minSide + spacing) * 2,
                               height: area.height - padHeight - spacing)
        let board = boardFrame(cell: cell)
        let side = (area.width - board.width) / 2 - spacing
        let preview = floor(min(cell * 0.4, 14))
        let hud = controller.hud

        VStack(spacing: spacing) {
            HStack(alignment: .top, spacing: spacing) {
                VStack(spacing: 8) {
                    ScorePill(score: hud.score, compact: true)
                    HoldBox(piece: hud.holdPiece, dimmed: !hud.canHold, cell: preview)
                        .frame(height: 72)
                    ForEach(hud.stats, id: \.title) { StatChip(title: $0.title, value: $0.value) }
                    Spacer(minLength: 0)
                    Mascot(controller: controller, size: min(side * 0.95, 96))
                }
                .frame(width: side, height: board.height)

                Board(scene: scene, cell: cell)
                    .contentShape(Rectangle())
                    .gesture(gesture(cell, board.width))

                VStack(alignment: .trailing, spacing: 8) {
                    // The column is narrow, so the two buttons stack instead of sitting side by side.
                    PauseButton(paused: hud.status == .paused, action: controller.togglePause)
                    if let boardToggle { BoardSizeButton(toggle: boardToggle) }
                    PiecePanel(title: "다음", pieces: Array(hud.next.prefix(4)), cell: preview, dimmed: false)
                    Spacer(minLength: 0)
                }
                .frame(width: side, height: board.height)
            }

            SlimPad(controller: controller, width: area.width, height: padHeight)
        }
        .frame(width: area.width, height: area.height)
    }
}

/// One row of buttons: moves for the left thumb, rotation, hold and drop for the right.
private struct SlimPad: View {
    let controller: GameController
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let gap: CGFloat = 6
        let button = (width - gap * 6) / 7
        HStack(spacing: gap) {
            PadButton(symbol: "chevron.left", size: height, width: button, height: height,
                      colors: [0x5CE1E6, 0x4D96FF], label: "왼쪽 이동",
                      onPress: { controller.pressDirection(.left) },
                      onRelease: { controller.releaseDirection(.left) })
            PadButton(symbol: "chevron.down", size: height, width: button, height: height,
                      colors: [0x6BCB77, 0x3FAE5A], label: "천천히 내리기",
                      onPress: { controller.setSoftDrop(true) },
                      onRelease: { controller.setSoftDrop(false) })
            PadButton(symbol: "chevron.right", size: height, width: button, height: height,
                      colors: [0x5CE1E6, 0x4D96FF], label: "오른쪽 이동",
                      onPress: { controller.pressDirection(.right) },
                      onRelease: { controller.releaseDirection(.right) })
            PadButton(text: "보관", size: height, width: button, height: height,
                      colors: [0xFF8FC7, 0xFF6B8B], label: "보관") { controller.perform(.hold) }
            PadButton(symbol: "arrow.counterclockwise", size: height, width: button, height: height,
                      colors: [0xC77DFF, 0x9D5CFF], label: "왼쪽으로 회전") { controller.perform(.rotateCounterClockwise) }
            PadButton(symbol: "arrow.clockwise", size: height, width: button, height: height,
                      colors: [0xC77DFF, 0x9D5CFF], label: "오른쪽으로 회전") { controller.perform(.rotateClockwise) }
            PadButton(symbol: "arrow.down.to.line", size: height, width: button, height: height,
                      colors: [0xFFD93D, 0xFF9F45], label: "바로 내리기") { controller.perform(.hardDrop) }
        }
    }
}

/// Big candy buttons for playing on the lower page. Moves and soft drop repeat while held.
private struct ControlPad: View {
    let controller: GameController
    let button: CGFloat

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                PadButton(symbol: "arrow.counterclockwise", size: button, colors: [0xC77DFF, 0x9D5CFF],
                          label: "왼쪽으로 회전") { controller.perform(.rotateCounterClockwise) }
                PadButton(text: "보관", size: button, colors: [0xFF8FC7, 0xFF6B8B],
                          label: "보관") { controller.perform(.hold) }
                PadButton(symbol: "arrow.clockwise", size: button, colors: [0xC77DFF, 0x9D5CFF],
                          label: "오른쪽으로 회전") { controller.perform(.rotateClockwise) }
            }
            HStack(spacing: 14) {
                PadButton(symbol: "chevron.left", size: button, colors: [0x5CE1E6, 0x4D96FF], label: "왼쪽 이동",
                          onPress: { controller.pressDirection(.left) },
                          onRelease: { controller.releaseDirection(.left) })
                PadButton(symbol: "chevron.down", size: button, colors: [0x6BCB77, 0x3FAE5A], label: "천천히 내리기",
                          onPress: { controller.setSoftDrop(true) },
                          onRelease: { controller.setSoftDrop(false) })
                PadButton(symbol: "chevron.right", size: button, colors: [0x5CE1E6, 0x4D96FF], label: "오른쪽 이동",
                          onPress: { controller.pressDirection(.right) },
                          onRelease: { controller.releaseDirection(.right) })
            }
            PadButton(symbol: "arrow.down.to.line", text: "바로 내리기", size: button, width: button * 3 + 28,
                      colors: [0xFFD93D, 0xFF9F45], label: "바로 내리기") { controller.perform(.hardDrop) }
        }
    }
}

private struct PadButton: View {
    var symbol: String?
    var text: String?
    let size: CGFloat
    var width: CGFloat?
    var height: CGFloat?
    let colors: [UInt32]
    let label: String
    var onPress: () -> Void
    var onRelease: (() -> Void)?

    @State private var pressed = false

    init(symbol: String? = nil, text: String? = nil, size: CGFloat, width: CGFloat? = nil, height: CGFloat? = nil,
         colors: [UInt32], label: String, onPress: @escaping () -> Void, onRelease: (() -> Void)? = nil) {
        self.symbol = symbol
        self.text = text
        self.size = size
        self.width = width
        self.height = height
        self.colors = colors
        self.label = label
        self.onPress = onPress
        self.onRelease = onRelease
    }

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.system(size: size * 0.32, weight: .black)) }
            if let text { Text(text).font(Theme.rounded(size * 0.22, .black)) }
        }
        .foregroundStyle(.white)
        .frame(width: width ?? size, height: height ?? size * (width == nil ? 1 : 0.7))
        .background(
            LinearGradient(colors: colors.map { Color(UIColor(hex: $0)) }, startPoint: .top, endPoint: .bottom),
            in: Capsule()
        )
        .background(Capsule().fill(Color(UIColor(hex: colors[1]).shaded(-0.35))).offset(y: pressed ? 1 : 5))
        .offset(y: pressed ? 4 : 0)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressed else { return }
                    pressed = true
                    onPress()
                }
                .onEnded { _ in
                    pressed = false
                    onRelease?()
                }
        )
        .animation(.spring(duration: 0.15), value: pressed)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onPress(); onRelease?() }
    }
}

// MARK: - Small shared parts

/// Switch between the half-open arrangement (board on one half, button pad on the other)
/// and a big board that uses the whole screen.
struct BoardToggle {
    let isBig: Bool
    let action: () -> Void
}

struct BoardSizeButton: View {
    let toggle: BoardToggle

    var body: some View {
        Button(action: toggle.action) {
            HStack(spacing: 4) {
                Image(systemName: toggle.isBig ? "rectangle.split.1x2" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .black))
                Text(toggle.isBig ? "패드" : "크게")
                    .font(Theme.rounded(13, .heavy))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background(LinearGradient(colors: [Color(UIColor(hex: 0xFFD93D)), Color(UIColor(hex: 0xFF9F45))],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
            .shadow(color: Color(UIColor(hex: 0xFF9F45)).opacity(0.5), radius: 5, y: 2)
        }
        .accessibilityLabel(toggle.isBig ? "버튼 패드 화면으로" : "보드 크게 보기")
    }
}

struct TitleText: View {
    let size: CGFloat

    var body: some View {
        Text("Camel Drop")
            .font(Theme.rounded(size, .black))
            .foregroundStyle(Theme.titleGradient)
            .shadow(color: Theme.pink.opacity(0.5), radius: 6)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

struct ScorePill: View {
    let score: Int
    let compact: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "star.fill")
                .font(.system(size: compact ? 11 : 13, weight: .bold))
                .foregroundStyle(Color(UIColor(hex: 0xFFD93D)))
            Text(score.formatted())
                .font(Theme.rounded(compact ? 15 : 18).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, compact ? 9 : 12)
        .frame(height: compact ? 28 : 36)
        .background(Theme.panel, in: Capsule())
        .overlay(Capsule().stroke(Theme.panelStroke, lineWidth: 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("점수 \(score)")
    }
}

struct PauseButton: View {
    let paused: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: paused ? "play.fill" : "pause.fill")
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Theme.candyGradient, in: Circle())
                .shadow(color: Theme.pink.opacity(0.5), radius: 5, y: 2)
        }
        .accessibilityLabel(paused ? "계속하기" : "일시정지")
    }
}

/// Square hold slot with a small label.
struct HoldBox: View {
    let piece: PieceType?
    let dimmed: Bool
    let cell: CGFloat

    var body: some View {
        VStack(spacing: 4) {
            PanelLabel(text: "보관")
            ZStack {
                if let piece { MiniPiece(type: piece, cell: cell) }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.panelStroke, lineWidth: 1.5))
        .opacity(dimmed ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PieceType.spoken(title: "보관", piece.map { [$0] } ?? []))
    }
}

/// Upcoming pieces in a row, the nearest one a little larger.
struct NextStrip: View {
    let pieces: [PieceType]
    let cell: CGFloat

    var body: some View {
        VStack(spacing: 4) {
            PanelLabel(text: "다음")
            HStack(spacing: cell * 0.9) {
                ForEach(Array(pieces.enumerated()), id: \.offset) { index, piece in
                    MiniPiece(type: piece, cell: index == 0 ? cell : floor(cell * 0.8))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.panelStroke, lineWidth: 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PieceType.spoken(title: "다음", pieces))
    }
}

struct PanelLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.rounded(9, .heavy))
            .tracking(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Theme.candyGradient, in: Capsule())
    }
}
