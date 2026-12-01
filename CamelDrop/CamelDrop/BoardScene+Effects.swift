import SpriteKit
import UIKit
import GameCore

/// Juice: squishy locks, drop trails, candy bursts on clears, popups and haptics.
extension BoardScene {
    /// Sparkly extras off: Reduce Motion, or the player turned them off in Settings.
    private var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled || !Settings.shared.sparklyEffects }
    private var sound: SoundEngine { .shared }

    func handle(_ events: [GameEvent]) {
        guard cellSize > 0 else { return }
        for event in events {
            switch event {
            case .hardDropped(let distance):
                pendingDropDistance = distance
                haptics.impact(.medium, intensity: 0.9)
                sound.play(.drop)

            case .locked(let type, let cells):
                if pendingDropDistance > 0 { dropTrail(type: type, cells: cells, distance: pendingDropDistance) }
                else { haptics.impact(.soft, intensity: 0.5); sound.play(.lock) }
                pendingDropDistance = 0
                squish(type: type, cells: cells)
                // A clear that follows can read this piece's colors.
                lastLock = (type, cells)

            case .cleared(let clear, let rows):
                if !rows.isEmpty { burst(rows: rows) }
                popup(for: clear)
                if clear.spin != .none { sound.play(.spin) }
                else if clear.lines >= 4 || clear.perfectClear { sound.play(.clear4) }
                else if clear.lines > 0 { sound.play([.clear1, .clear2, .clear3][clear.lines - 1]) }
                if clear.isDifficult || clear.perfectClear {
                    haptics.notify(.success)
                    shake(strength: clear.lines >= 4 || clear.perfectClear ? 7 : 4)
                } else if clear.lines > 0 {
                    haptics.impact(.rigid, intensity: 0.8)
                }

            case .held:
                haptics.impact(.light, intensity: 0.6)
                sound.play(.hold)

            case .moved:
                sound.play(.move)

            case .rotated:
                sound.play(.rotate)

            case .levelUp(let level):
                showPopup(lines: [("레벨 업!", 0.9), ("레벨 \(level)", 1.25)],
                          colors: [0xFFD93D, 0xFF9F45], at: 0.62, delay: 0.25)
                haptics.notify(.success)
                sound.play(.levelUp)

            case .gameOver:
                haptics.notify(.error)
                sound.play(.gameOver)

            case .finished:
                haptics.notify(.success)
                sound.play(.levelUp)

            default:
                break
            }
        }
        boardBeforeTick = controller.game.board
        lastLock = nil
    }

    // MARK: Lock

    /// The landed piece flattens and springs back like jelly.
    private func squish(type: PieceType, cells: [Point]) {
        guard let texture = blockTextures[type], !reduceMotion else { return }
        for cell in cells where cell.y >= GameCore.Board.hiddenRows {
            let sprite = SKSpriteNode(texture: texture, size: CGSize(width: cellSize, height: cellSize))
            sprite.position = position(column: cell.x, row: cell.y)
            sprite.zPosition = 5
            content.addChild(sprite)
            sprite.xScale = 1.14
            sprite.yScale = 0.82
            let spring = SKAction.group([
                .scaleX(to: 1, duration: 0.18),
                .scaleY(to: 1, duration: 0.18),
            ])
            spring.timingMode = .easeOut
            sprite.run(.sequence([spring, .removeFromParent()]))
        }
    }

    /// Soft streaks above a hard-dropped piece, fading quickly.
    private func dropTrail(type: PieceType, cells: [Point], distance: Int) {
        guard !reduceMotion else { return }
        let color = Theme.uiColor(type)
        let tops = Dictionary(grouping: cells, by: \.x).compactMapValues { $0.map(\.y).min() }
        for (column, top) in tops {
            let length = CGFloat(min(distance, 8)) * cellSize
            let bottom = position(column: column, row: top)
            let trail = SKSpriteNode(color: color, size: CGSize(width: cellSize * 0.7, height: length))
            trail.anchorPoint = CGPoint(x: 0.5, y: 0)
            trail.position = CGPoint(x: bottom.x, y: bottom.y + cellSize * 0.3)
            trail.alpha = 0.35
            trail.zPosition = 1
            content.addChild(trail)
            trail.run(.sequence([
                .group([.fadeOut(withDuration: 0.25), .scaleY(to: 0.2, duration: 0.25)]),
                .removeFromParent(),
            ]))
        }
    }

    // MARK: Clears

    /// White flash across each cleared row, then candy stars and hearts in the row's colors.
    private func burst(rows: [Int]) {
        for row in rows {
            let center = CGPoint(x: boardOrigin.x + boardSize.width / 2, y: position(column: 0, row: row).y)

            let flash = SKShapeNode(rectOf: CGSize(width: boardSize.width, height: cellSize * 0.9),
                                    cornerRadius: cellSize * 0.4)
            flash.fillColor = .white
            flash.strokeColor = .clear
            flash.position = center
            flash.zPosition = 6
            flash.alpha = 0.9
            content.addChild(flash)
            flash.run(.sequence([
                .group([.fadeOut(withDuration: 0.3), .scaleY(to: 1.6, duration: 0.3)]),
                .removeFromParent(),
            ]))

            guard !reduceMotion else { continue }
            let colors = rowColors(row)
            for i in 0..<16 {
                let sprite = SKSpriteNode(texture: i.isMultiple(of: 2) ? EffectArt.star : EffectArt.heart)
                let side = cellSize * .random(in: 0.3...0.6)
                sprite.size = CGSize(width: side, height: side)
                sprite.color = colors[i % colors.count]
                sprite.colorBlendFactor = 1
                sprite.position = CGPoint(x: center.x + .random(in: -0.45...0.45) * boardSize.width,
                                          y: center.y + .random(in: -0.3...0.3) * cellSize)
                sprite.zPosition = 7
                content.addChild(sprite)

                // Pop up and out, then fall back down while shrinking and fading.
                let up = SKAction.moveBy(x: .random(in: -1.5...1.5) * cellSize,
                                         y: .random(in: 1.2...3.2) * cellSize, duration: 0.3)
                up.timingMode = .easeOut
                let down = SKAction.moveBy(x: .random(in: -0.5...0.5) * cellSize, y: -2.5 * cellSize, duration: 0.5)
                down.timingMode = .easeIn
                sprite.run(.sequence([
                    .group([
                        .sequence([up, down]),
                        .rotate(byAngle: .random(in: -4...4), duration: 0.8),
                        .sequence([.wait(forDuration: 0.4), .group([.fadeOut(withDuration: 0.4),
                                                                    .scale(to: 0.3, duration: 0.4)])]),
                    ]),
                    .removeFromParent(),
                ]))
            }
        }
    }

    /// Up to three distinct colors that were in the row just before it cleared.
    private func rowColors(_ row: Int) -> [UIColor] {
        var seen: [PieceType] = []
        for column in 0..<GameCore.Board.width {
            if let type = boardBeforeTick[Point(column, row)], !seen.contains(type) { seen.append(type) }
        }
        if let lock = lastLock, lock.cells.contains(where: { $0.y == row }), !seen.contains(lock.type) {
            seen.insert(lock.type, at: 0)
        }
        if seen.isEmpty { seen = [.z, .o, .i] }
        return seen.prefix(3).map(Theme.uiColor)
    }

    private func shake(strength: CGFloat) {
        guard !reduceMotion else { return }
        content.removeAction(forKey: "shake")
        let offsets: [CGFloat] = [1, -0.8, 0.6, -0.4, 0.2, 0]
        let moves = offsets.map { SKAction.move(to: CGPoint(x: $0 * strength, y: -abs($0) * strength * 0.5),
                                                duration: 0.035) }
        content.run(.sequence(moves), withKey: "shake")
    }

    // MARK: Popups

    private func popup(for clear: LineClear) {
        var lines: [(String, CGFloat)] = []
        if clear.backToBack { lines.append(("연속 보너스", 0.55)) }

        let main: String? = switch (clear.spin, clear.lines) {
        case (.full, 0): "T-스핀!"
        case (.full, let n): "T-스핀 \(["", "싱글", "더블", "트리플"][min(n, 3)])!"
        case (.mini, _): "미니 T-스핀!"
        case (_, 4): "CAMEL DROP!"
        case (_, 3): "최고예요!"
        case (_, 2): "잘했어요!"
        case (_, 1): "좋아요!"
        default: nil
        }
        if let main { lines.append((main, clear.lines >= 4 || clear.spin == .full ? 1.2 : 1)) }
        if clear.perfectClear { lines.append(("퍼펙트!!", 1.1)) }
        if clear.combo > 0 { lines.append(("콤보 ×\(clear.combo + 1)", 0.7)) }
        if clear.points > 0 { lines.append(("+\(clear.points.formatted())", 0.6)) }
        guard !lines.isEmpty else { return }

        let colors: [UInt32] = switch true {
        case clear.lines >= 4: [0x5CE1E6, 0xC77DFF]
        case clear.spin != .none: [0xC77DFF, 0xFF8FC7]
        default: [0xFF8FC7, 0xFF9F45]
        }
        showPopup(lines: lines, colors: colors, at: 0.45, delay: 0)
    }

    /// Bubbly text that pops in, floats up and fades. `at` is a fraction of board height.
    private func showPopup(lines: [(String, CGFloat)], colors: [UInt32], at height: CGFloat, delay: Double) {
        let base = max(16, cellSize * 1.1)
        let group = SKNode()
        var y: CGFloat = 0
        for (text, scale) in lines.reversed() {
            let image = EffectArt.label(text, size: base * scale, colors: colors)
            let sprite = SKSpriteNode(texture: SKTexture(image: image))
            sprite.position = CGPoint(x: 0, y: y + image.size.height / 2)
            group.addChild(sprite)
            y += image.size.height * 0.9
        }
        group.position = CGPoint(x: boardOrigin.x + boardSize.width / 2,
                                 y: boardOrigin.y + boardSize.height * height - y / 2)
        group.zPosition = 20
        group.setScale(0.3)
        group.alpha = 0
        popups.addChild(group)

        let rise = reduceMotion ? 0 : cellSize * 1.5
        let pop = SKAction.group([.fadeIn(withDuration: 0.12), .scale(to: 1.1, duration: 0.14)])
        pop.timingMode = .easeOut
        group.run(.sequence([
            .wait(forDuration: delay),
            pop,
            .scale(to: 1, duration: 0.08),
            .wait(forDuration: 0.45),
            .group([.moveBy(x: 0, y: rise, duration: 0.5), .fadeOut(withDuration: 0.5)]),
            .removeFromParent(),
        ]))
    }
}

// MARK: - Haptics

@MainActor
final class Haptics {
    private var impacts: [UIImpactFeedbackGenerator.FeedbackStyle: UIImpactFeedbackGenerator] = [:]
    private var notification: UINotificationFeedbackGenerator?
    private weak var view: UIView?

    func attach(to view: UIView) {
        self.view = view
        impacts = [:]
        notification = UINotificationFeedbackGenerator(view: view)
    }

    func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, intensity: CGFloat) {
        guard let view, Settings.shared.haptics else { return }
        let generator = impacts[style] ?? UIImpactFeedbackGenerator(style: style, view: view)
        impacts[style] = generator
        generator.impactOccurred(intensity: intensity)
    }

    func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard Settings.shared.haptics else { return }
        notification?.notificationOccurred(type)
    }
}

// MARK: - Effect art

@MainActor
enum EffectArt {
    static let star = SKTexture(image: shape(size: 40) { rect in
        let path = UIBezierPath()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        for i in 0..<10 {
            let r = i.isMultiple(of: 2) ? rect.width / 2 : rect.width / 4.2
            let a = CGFloat(i) * .pi / 5 - .pi / 2
            let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
            i == 0 ? path.move(to: p) : path.addLine(to: p)
        }
        path.close()
        return path
    })

    static let heart = SKTexture(image: shape(size: 40) { rect in
        let w = rect.width, h = rect.height
        let path = UIBezierPath()
        path.move(to: CGPoint(x: w / 2, y: h * 0.9))
        path.addCurve(to: CGPoint(x: 0.05 * w, y: h * 0.35), controlPoint1: CGPoint(x: w * 0.2, y: h * 0.75),
                      controlPoint2: CGPoint(x: 0.05 * w, y: h * 0.55))
        path.addArc(withCenter: CGPoint(x: w * 0.28, y: h * 0.3), radius: w * 0.23,
                    startAngle: .pi, endAngle: 0, clockwise: true)
        path.addArc(withCenter: CGPoint(x: w * 0.72, y: h * 0.3), radius: w * 0.23,
                    startAngle: .pi, endAngle: 0, clockwise: true)
        path.addCurve(to: CGPoint(x: w / 2, y: h * 0.9), controlPoint1: CGPoint(x: 0.95 * w, y: h * 0.55),
                      controlPoint2: CGPoint(x: w * 0.8, y: h * 0.75))
        path.close()
        return path
    })

    /// White shape (tinted per particle).
    private static func shape(size: CGFloat, _ make: (CGRect) -> UIBezierPath) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            UIColor.white.setFill()
            make(CGRect(x: 0, y: 0, width: size, height: size)).fill()
        }
    }

    /// Chunky rounded text with a gradient fill and a soft dark outline.
    static func label(_ text: String, size: CGFloat, colors: [UInt32]) -> UIImage {
        let base = UIFont.systemFont(ofSize: size, weight: .black)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        let outline = NSAttributedString(string: text, attributes: [
            .font: font, .strokeColor: UIColor(hex: 0x2A1545), .strokeWidth: 18,
        ])
        let textSize = outline.size()
        let pad = size * 0.3
        let canvas = CGSize(width: ceil(textSize.width + pad * 2), height: ceil(textSize.height + pad * 2))

        return UIGraphicsImageRenderer(size: canvas).image { ctx in
            let origin = CGPoint(x: pad, y: pad)
            ctx.cgContext.setShadow(offset: CGSize(width: 0, height: size * 0.08), blur: size * 0.25,
                                    color: UIColor(hex: 0xFF8FC7, alpha: 0.6).cgColor)
            outline.draw(at: origin)
            ctx.cgContext.setShadow(offset: .zero, blur: 0, color: nil)

            // Gradient fill clipped to the glyphs.
            let mask = UIGraphicsImageRenderer(size: canvas).image { _ in
                NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.white])
                    .draw(at: origin)
            }
            guard let maskImage = mask.cgImage else { return }
            let cg = ctx.cgContext
            cg.saveGState()
            cg.translateBy(x: 0, y: canvas.height)
            cg.scaleBy(x: 1, y: -1)
            cg.clip(to: CGRect(origin: .zero, size: canvas), mask: maskImage)
            let gradientColors = [UIColor.white.cgColor] + colors.map { UIColor(hex: $0).cgColor }
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: gradientColors as CFArray, locations: nil) {
                cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: canvas.height),
                                      end: CGPoint(x: 0, y: 0), options: [])
            }
            cg.restoreGState()
        }
    }
}
