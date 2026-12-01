import SwiftUI
import UIKit
import GameCore

/// Candy palette on a twilight-desert background, with rounded "squishy" shapes.
enum Theme {
    static func uiColor(_ type: PieceType) -> UIColor {
        switch type {
        case .i: UIColor(hex: 0x5CE1E6)   // sky
        case .o: UIColor(hex: 0xFFD93D)   // lemon
        case .t: UIColor(hex: 0xC77DFF)   // grape
        case .s: UIColor(hex: 0x6BCB77)   // mint
        case .z: UIColor(hex: 0xFF6B8B)   // strawberry
        case .j: UIColor(hex: 0x4D96FF)   // blueberry
        case .l: UIColor(hex: 0xFF9F45)   // tangerine
        }
    }

    static func color(_ type: PieceType) -> Color { Color(uiColor(type)) }

    static let skyTop = Color(UIColor(hex: 0x221544))
    static let skyBottom = Color(UIColor(hex: 0x5B2A6E))
    static let dune = Color(UIColor(hex: 0xE89A6B))
    static let cream = Color(UIColor(hex: 0xFFF1D6))
    static let pink = Color(UIColor(hex: 0xFF8FC7))
    static let panel = Color.white.opacity(0.10)
    static let panelStroke = Color.white.opacity(0.22)
    static let label = Color(UIColor(hex: 0xFFE3B3)).opacity(0.85)

    static let candyGradient = LinearGradient(colors: [Color(UIColor(hex: 0xFF8FC7)), Color(UIColor(hex: 0xC77DFF))],
                                              startPoint: .topLeading, endPoint: .bottomTrailing)
    static let titleGradient = LinearGradient(colors: [Color(UIColor(hex: 0xFFD93D)), Color(UIColor(hex: 0xFF8FC7)),
                                                       Color(UIColor(hex: 0x5CE1E6))],
                                              startPoint: .leading, endPoint: .trailing)

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Twilight sky with a few stars and soft sand dunes at the bottom.
struct DesertBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.skyTop, Theme.skyBottom], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                var rng = SeededStars()
                for _ in 0..<40 {
                    let x = CGFloat.random(in: 0...size.width, using: &rng)
                    let y = CGFloat.random(in: 0...size.height * 0.75, using: &rng)
                    let r = CGFloat.random(in: 0.6...1.8, using: &rng)
                    let alpha = Double.random(in: 0.25...0.8, using: &rng)
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                                 with: .color(.white.opacity(alpha)))
                }
                // Back dune, then front dune.
                context.fill(dune(size, base: 0.80, amp: 0.05, phase: 0.3), with: .color(Theme.dune.opacity(0.22)))
                context.fill(dune(size, base: 0.88, amp: 0.04, phase: 1.7), with: .color(Theme.dune.opacity(0.35)))
            }
        }
        .ignoresSafeArea()
    }

    private func dune(_ size: CGSize, base: CGFloat, amp: CGFloat, phase: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for x in stride(from: 0, through: size.width, by: 4) {
            let t = x / size.width * .pi * 2
            path.addLine(to: CGPoint(x: x, y: size.height * (base - amp * sin(t + phase))))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }
}

/// Fixed sequence so the stars do not jump around on every redraw.
struct SeededStars: RandomNumberGenerator {
    private var state: UInt64 = 0xCA3E1D20
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }

    /// Mixes toward white (positive) or black (negative).
    func shaded(_ amount: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        let target: CGFloat = amount >= 0 ? 1 : 0
        let t = abs(amount)
        return UIColor(red: r + (target - r) * t, green: g + (target - g) * t, blue: b + (target - b) * t, alpha: a)
    }
}

/// Draws the squishy block faces used by both the SpriteKit board and the SwiftUI previews.
enum BlockArt {
    static func block(_ color: UIColor, size: CGFloat, face: Bool = true) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
            let cg = ctx.cgContext
            let inset = max(0.8, size * 0.04)
            let rect = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: inset, dy: inset)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: size * 0.3)

            // Darker bottom edge gives a soft, jelly-like thickness.
            color.shaded(-0.28).setFill()
            path.fill()

            let top = UIBezierPath(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width,
                                                       height: rect.height - size * 0.08),
                                   cornerRadius: size * 0.3)
            cg.saveGState()
            top.addClip()
            let colors = [color.shaded(0.30).cgColor, color.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: rect.minY),
                                      end: CGPoint(x: 0, y: rect.maxY), options: [])
            }
            cg.restoreGState()

            // Shine.
            UIColor.white.withAlphaComponent(0.55).setFill()
            UIBezierPath(ovalIn: CGRect(x: rect.minX + size * 0.14, y: rect.minY + size * 0.10,
                                        width: size * 0.26, height: size * 0.14)).fill()
            UIBezierPath(ovalIn: CGRect(x: rect.minX + size * 0.44, y: rect.minY + size * 0.11,
                                        width: size * 0.08, height: size * 0.08)).fill()

            guard face, size >= 12 else { return }
            let ink = color.shaded(-0.75)

            // Blush.
            UIColor(hex: 0xFF5C8A, alpha: 0.35).setFill()
            for cx in [0.24, 0.76] {
                UIBezierPath(ovalIn: CGRect(x: size * cx - size * 0.09, y: size * 0.58,
                                            width: size * 0.18, height: size * 0.1)).fill()
            }
            // Eyes with a tiny sparkle.
            for cx in [0.36, 0.64] {
                let eye = CGRect(x: size * cx - size * 0.06, y: size * 0.40, width: size * 0.12, height: size * 0.14)
                ink.setFill()
                UIBezierPath(ovalIn: eye).fill()
                UIColor.white.setFill()
                UIBezierPath(ovalIn: CGRect(x: eye.minX + size * 0.025, y: eye.minY + size * 0.025,
                                            width: size * 0.04, height: size * 0.04)).fill()
            }
            // Little smile.
            let mouth = UIBezierPath()
            mouth.addArc(withCenter: CGPoint(x: size * 0.5, y: size * 0.58), radius: size * 0.07,
                         startAngle: .pi * 0.15, endAngle: .pi * 0.85, clockwise: true)
            ink.setStroke()
            mouth.lineWidth = max(1, size * 0.045)
            mouth.lineCapStyle = .round
            mouth.stroke()
        }
    }

    static func ghost(_ color: UIColor, size: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            let inset = max(1.5, size * 0.1)
            let rect = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: inset, dy: inset)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: size * 0.28)
            color.withAlphaComponent(0.15).setFill()
            path.fill()
            color.withAlphaComponent(0.8).setStroke()
            path.lineWidth = max(1.2, size * 0.07)
            path.setLineDash([size * 0.14, size * 0.1], count: 2, phase: 0)
            path.lineCapStyle = .round
            path.stroke()
        }
    }
}
