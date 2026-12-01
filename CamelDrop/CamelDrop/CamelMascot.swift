import SwiftUI

/// Chibi camel drawn with shapes, so it scales cleanly and matches the candy style.
struct CamelMascot: View {
    enum Mood: Equatable { case idle, happy, sleepy, dizzy }

    let mood: Mood
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Canvas { context, canvas in
            let s = canvas.width / 100
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: x * s, y: y * s, width: w * s, height: h * s)
            }
            func fill(_ path: Path, _ color: Color) { context.fill(path, with: .color(color)) }

            let fur = Color(red: 0.93, green: 0.73, blue: 0.48)
            let furDark = Color(red: 0.80, green: 0.57, blue: 0.34)
            let cream = Color(red: 1.0, green: 0.92, blue: 0.80)
            let ink = Color(red: 0.25, green: 0.14, blue: 0.10)

            // Legs (back pair darker for depth).
            for (x, color) in [(38.0, furDark), (74.0, furDark), (31.0, fur), (67.0, fur)] {
                fill(Path(roundedRect: rect(x, 66, 9, 26), cornerRadius: 4 * s), color)
                fill(Path(roundedRect: rect(x - 1, 87, 11, 6), cornerRadius: 3 * s), ink.opacity(0.55))
            }
            // Tail.
            var tail = Path()
            tail.move(to: CGPoint(x: 88 * s, y: 56 * s))
            tail.addQuadCurve(to: CGPoint(x: 95 * s, y: 70 * s), control: CGPoint(x: 97 * s, y: 58 * s))
            context.stroke(tail, with: .color(furDark), style: StrokeStyle(lineWidth: 3 * s, lineCap: .round))

            // Body and two humps.
            fill(Path(ellipseIn: rect(26, 46, 64, 32)), fur)
            fill(Path(ellipseIn: rect(36, 30, 24, 28)), fur)
            fill(Path(ellipseIn: rect(58, 30, 24, 28)), fur)
            // Saddle blanket with polka dots.
            let blanket = Path(roundedRect: rect(42, 50, 34, 16), cornerRadius: 6 * s)
            fill(blanket, Color(red: 1.0, green: 0.56, blue: 0.78))
            for (x, y) in [(48.0, 55.0), (58.0, 59.0), (68.0, 55.0)] {
                fill(Path(ellipseIn: rect(x, y, 4, 4)), .white.opacity(0.85))
            }

            // Neck and head (facing left, toward the board on most layouts).
            fill(Path(roundedRect: rect(22, 30, 13, 34), cornerRadius: 6 * s), fur)
            fill(Path(ellipseIn: rect(6, 12, 32, 28)), fur)
            fill(Path(ellipseIn: rect(26, 8, 8, 11)), furDark)            // ear
            fill(Path(ellipseIn: rect(0, 24, 20, 15)), cream)             // snout
            fill(Path(ellipseIn: rect(4, 29, 3, 2.5)), ink.opacity(0.6))  // nostril
            // Blush.
            fill(Path(ellipseIn: rect(19, 28, 9, 5)), Color(red: 1, green: 0.42, blue: 0.6).opacity(0.45))

            // Eyes by mood.
            let eyeL = CGPoint(x: 15 * s, y: 22 * s), eyeR = CGPoint(x: 25 * s, y: 22 * s)
            let line = StrokeStyle(lineWidth: 2.2 * s, lineCap: .round)
            switch mood {
            case .idle:
                for e in [eyeL, eyeR] {
                    fill(Path(ellipseIn: CGRect(x: e.x - 2.6 * s, y: e.y - 3 * s, width: 5.2 * s, height: 6 * s)), ink)
                    fill(Path(ellipseIn: CGRect(x: e.x - 1.4 * s, y: e.y - 2 * s, width: 1.8 * s, height: 1.8 * s)), .white)
                }
            case .happy:
                for e in [eyeL, eyeR] {
                    var arc = Path()
                    arc.addArc(center: CGPoint(x: e.x, y: e.y + 1.5 * s), radius: 3 * s,
                               startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
                    context.stroke(arc, with: .color(ink), style: line)
                }
            case .sleepy:
                for e in [eyeL, eyeR] {
                    var lid = Path()
                    lid.move(to: CGPoint(x: e.x - 3 * s, y: e.y))
                    lid.addQuadCurve(to: CGPoint(x: e.x + 3 * s, y: e.y), control: CGPoint(x: e.x, y: e.y + 2.5 * s))
                    context.stroke(lid, with: .color(ink), style: line)
                }
            case .dizzy:
                for e in [eyeL, eyeR] {
                    var x = Path()
                    x.move(to: CGPoint(x: e.x - 2.5 * s, y: e.y - 2.5 * s))
                    x.addLine(to: CGPoint(x: e.x + 2.5 * s, y: e.y + 2.5 * s))
                    x.move(to: CGPoint(x: e.x + 2.5 * s, y: e.y - 2.5 * s))
                    x.addLine(to: CGPoint(x: e.x - 2.5 * s, y: e.y + 2.5 * s))
                    context.stroke(x, with: .color(ink), style: line)
                }
            }

            // Mouth: smile, open grin when happy, small "o" when dizzy.
            switch mood {
            case .happy:
                var grin = Path()
                grin.addArc(center: CGPoint(x: 9 * s, y: 32 * s), radius: 3.5 * s,
                            startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
                grin.closeSubpath()
                fill(grin, ink.opacity(0.8))
            case .dizzy:
                fill(Path(ellipseIn: rect(7, 32, 4, 4)), ink.opacity(0.7))
            default:
                var smile = Path()
                smile.addArc(center: CGPoint(x: 9 * s, y: 32 * s), radius: 3 * s,
                             startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false)
                context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) { bubble }
        .phaseAnimator([false, true], trigger: reduceMotion ? 0 : 1) { [breathes] view, breathe in
            // Gentle idle breathing; skipped with Reduce Motion.
            view.scaleEffect(x: 1, y: breathe && breathes ? 1.03 : 1, anchor: .bottom)
        } animation: { _ in
            .easeInOut(duration: 1.2)
        }
        .accessibilityHidden(true)
    }

    private var breathes: Bool { !reduceMotion && mood != .dizzy }

    @ViewBuilder private var bubble: some View {
        switch mood {
        case .sleepy:
            Text("z z").font(Theme.rounded(size * 0.18, .black)).foregroundStyle(Theme.cream)
                .offset(x: -size * 0.05, y: -size * 0.05)
        case .dizzy:
            Text("✦").font(.system(size: size * 0.2)).foregroundStyle(Color(UIColor(hex: 0xFFD93D)))
                .offset(x: -size * 0.45, y: -size * 0.02)
        case .happy:
            Text("♪").font(Theme.rounded(size * 0.22, .black)).foregroundStyle(Theme.pink)
                .offset(x: -size * 0.1, y: -size * 0.02)
        case .idle:
            EmptyView()
        }
    }
}
