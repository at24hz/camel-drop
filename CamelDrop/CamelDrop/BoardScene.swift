import SpriteKit
import UIKit
import GameCore

/// Draws the playfield and runs the frame loop. One sprite per visible cell is created
/// once; each frame only swaps textures, which keeps rendering cheap. Game events
/// (locks, clears, level ups) drive the effects and haptics in `BoardScene+Effects`.
final class BoardScene: SKScene {
    let controller: GameController

    /// Frame, grid, cells and in-board effects. Shaken as one on big moments.
    let content = SKNode()
    /// Text popups, kept still while the board shakes.
    let popups = SKNode()

    private var cellNodes: [[SKSpriteNode]] = []
    private(set) var blockTextures: [PieceType: SKTexture] = [:]
    private var ghostTextures: [PieceType: SKTexture] = [:]
    private(set) var cellSize: CGFloat = 0
    private(set) var boardOrigin: CGPoint = .zero
    private(set) var boardSize: CGSize = .zero
    private var lastTime: TimeInterval?

    /// The board as it was before this frame's tick, so cleared rows can show their colors.
    var boardBeforeTick = GameCore.Board()
    /// The piece that just locked, for coloring a clear it caused.
    var lastLock: (type: PieceType, cells: [Point])?
    /// Distance of a hard drop whose lock has not been drawn yet.
    var pendingDropDistance = 0
    let haptics = Haptics()

    init(controller: GameController) {
        self.controller = controller
        super.init(size: CGSize(width: 100, height: 200))
        scaleMode = .resizeFill
        backgroundColor = .clear
        addChild(content)
        addChild(popups)
        controller.onEvents = { [weak self] events in self?.handle(events) }
        #if DEBUG
        // Slow effects down so they can be inspected in screenshots.
        if UserDefaults.standard.bool(forKey: "CDDemoClear") { popups.speed = 0.1; content.speed = 0.1 }
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        haptics.attach(to: view)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        buildGrid()
    }

    override func update(_ currentTime: TimeInterval) {
        // Clamp so a stall (backgrounding, a breakpoint) does not drop pieces several rows.
        let dt = lastTime.map { min(currentTime - $0, 0.1) } ?? 0
        lastTime = currentTime
        boardBeforeTick = controller.game.board
        controller.tick(dt)
        render()
    }

    // MARK: Layout

    /// Space around the grid for the rounded frame.
    nonisolated static let margin: CGFloat = 6

    private func buildGrid() {
        content.removeAllChildren()
        popups.removeAllChildren()
        content.position = .zero
        cellNodes = []
        let columns = CGFloat(GameCore.Board.width), rows = CGFloat(GameCore.Board.visibleRows)
        let m = BoardScene.margin
        cellSize = floor(min((size.width - m * 2) / columns, (size.height - m * 2) / rows))
        guard cellSize > 0 else { return }

        boardSize = CGSize(width: cellSize * columns, height: cellSize * rows)
        boardOrigin = CGPoint(x: (size.width - boardSize.width) / 2, y: (size.height - boardSize.height) / 2)
        let frameRect = CGRect(origin: boardOrigin, size: boardSize).insetBy(dx: -m + 1.5, dy: -m + 1.5)

        let frame = SKShapeNode(rect: frameRect, cornerRadius: cellSize * 0.45)
        frame.fillColor = UIColor(hex: 0x1C1233, alpha: 0.88)
        frame.strokeColor = UIColor(hex: 0xFF8FC7, alpha: 0.85)
        frame.lineWidth = 3
        frame.glowWidth = 2
        content.addChild(frame)

        // Soft dots at grid intersections instead of hard lines.
        let dots = CGMutablePath()
        let r = max(1, cellSize * 0.05)
        for column in 1..<GameCore.Board.width {
            for row in 1..<GameCore.Board.visibleRows {
                let p = CGPoint(x: boardOrigin.x + CGFloat(column) * cellSize, y: boardOrigin.y + CGFloat(row) * cellSize)
                dots.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            }
        }
        let grid = SKShapeNode(path: dots)
        grid.fillColor = UIColor.white.withAlphaComponent(0.14)
        grid.strokeColor = .clear
        content.addChild(grid)

        for type in PieceType.allCases {
            blockTextures[type] = SKTexture(image: BlockArt.block(Theme.uiColor(type), size: cellSize))
            ghostTextures[type] = SKTexture(image: BlockArt.ghost(Theme.uiColor(type), size: cellSize))
        }

        for row in 0..<GameCore.Board.visibleRows {
            var line: [SKSpriteNode] = []
            for column in 0..<GameCore.Board.width {
                let node = SKSpriteNode(color: .clear, size: CGSize(width: cellSize, height: cellSize))
                node.position = position(column: column, row: row + GameCore.Board.hiddenRows)
                node.isHidden = true
                content.addChild(node)
                line.append(node)
            }
            cellNodes.append(line)
        }
    }

    /// Scene position of a board cell's center. `row` counts from the top of the
    /// whole board, hidden rows included; SpriteKit's y axis points up.
    func position(column: Int, row: Int) -> CGPoint {
        let visibleRow = CGFloat(row - GameCore.Board.hiddenRows)
        return CGPoint(x: boardOrigin.x + (CGFloat(column) + 0.5) * cellSize,
                       y: boardOrigin.y + boardSize.height - (visibleRow + 0.5) * cellSize)
    }

    // MARK: Rendering

    private func render() {
        guard !cellNodes.isEmpty else { return }
        let game = controller.game
        let board = game.board
        let hidden = GameCore.Board.hiddenRows

        for row in 0..<GameCore.Board.visibleRows {
            for column in 0..<GameCore.Board.width {
                show(board[Point(column, row + hidden)], at: row, column, ghost: false)
            }
        }
        if Settings.shared.ghostPiece, let ghost = game.ghost {
            for cell in ghost.cells where board[cell] == nil {
                show(ghost.type, at: cell.y - hidden, cell.x, ghost: true)
            }
        }
        if let active = game.active {
            for cell in active.cells {
                show(active.type, at: cell.y - hidden, cell.x, ghost: false)
            }
        }
    }

    private func show(_ type: PieceType?, at row: Int, _ column: Int, ghost: Bool) {
        guard row >= 0, row < GameCore.Board.visibleRows, column >= 0, column < GameCore.Board.width else { return }
        let node = cellNodes[row][column]
        guard let type else { node.isHidden = true; return }
        node.texture = ghost ? ghostTextures[type] : blockTextures[type]
        node.isHidden = false
    }
}
