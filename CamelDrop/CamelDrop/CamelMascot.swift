import SwiftUI

/// Chibi camel drawn with shapes, so it scales cleanly and matches the candy style.
struct CamelMascot: View {
    enum Mood: Equatable { case idle, happy, sleepy, dizzy, worried }

    let mood: Mood
    let size: CGFloat
    /// Where the eyes look: -1 left … +1 right.
    var look: CGFloat = 0
    /// Shakes on the spot (the stack is about to top out).
    var trembling = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var blinking = false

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
            let shift = look * 1.6 * s
            switch mood {
            case .idle, .worried:
                if blinking {
                    for e in [eyeL, eyeR] {
                        var lid = Path()
                        lid.move(to: CGPoint(x: e.x - 2.8 * s, y: e.y))
                        lid.addLine(to: CGPoint(x: e.x + 2.8 * s, y: e.y))
                        context.stroke(lid, with: .color(ink), style: line)
                    }
                } else {
                    for e in [eyeL, eyeR] {
                        let c = CGPoint(x: e.x + shift, y: e.y)
                        fill(Path(ellipseIn: CGRect(x: c.x - 2.6 * s, y: c.y - 3 * s, width: 5.2 * s, height: 6 * s)), ink)
                        fill(Path(ellipseIn: CGRect(x: c.x - 1.4 * s, y: c.y - 2 * s, width: 1.8 * s, height: 1.8 * s)), .white)
                    }
                }
                if mood == .worried {
                    // Brows tilted up in the middle.
                    for (e, dir) in [(eyeL, 1.0), (eyeR, -1.0)] {
                        var brow = Path()
                        brow.move(to: CGPoint(x: e.x - 3 * s * dir, y: e.y - 5.5 * s))
                        brow.addLine(to: CGPoint(x: e.x + 2.5 * s * dir, y: e.y - 7.5 * s))
                        context.stroke(brow, with: .color(ink), style: StrokeStyle(lineWidth: 1.6 * s, lineCap: .round))
                    }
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
            case .worried:
                // Wobbly mouth.
                var wobble = Path()
                wobble.move(to: CGPoint(x: 6 * s, y: 33 * s))
                wobble.addQuadCurve(to: CGPoint(x: 9 * s, y: 33 * s), control: CGPoint(x: 7.5 * s, y: 31.5 * s))
                wobble.addQuadCurve(to: CGPoint(x: 12 * s, y: 33 * s), control: CGPoint(x: 10.5 * s, y: 34.5 * s))
                context.stroke(wobble, with: .color(ink), style: StrokeStyle(lineWidth: 1.6 * s, lineCap: .round))
            default:
                var smile = Path()
                smile.addArc(center: CGPoint(x: 9 * s, y: 32 * s), radius: 3 * s,
                             startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false)
                context.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) { bubble }
        // Always alive: breathing with a little sway, looping forever (Reduce Motion turns it off).
        .phaseAnimator([false, true]) { [breathes] view, breathe in
            view
                .scaleEffect(x: 1, y: breathe && breathes ? 1.05 : 1, anchor: .bottom)
                .rotationEffect(.degrees(breathes ? (breathe ? 2 : -2) : 0), anchor: .bottom)
        } animation: { _ in
            .easeInOut(duration: 1.1)
        }
        // Nervous shiver while the stack is high.
        .phaseAnimator([-1.0, 1.0]) { [shivers, size] view, side in
            view.offset(x: shivers ? side * size * 0.02 : 0)
        } animation: { _ in
            .linear(duration: 0.07)
        }
        .task(id: blinks) {
            // Blink every few seconds.
            guard blinks else { blinking = false; return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 2.2...4.2)))
                if Task.isCancelled { break }
                blinking = true
                try? await Task.sleep(for: .milliseconds(140))
                blinking = false
            }
        }
        .accessibilityHidden(true)
    }

    private var breathes: Bool { !reduceMotion && mood != .dizzy }
    private var shivers: Bool { trembling && !reduceMotion }
    private var blinks: Bool { !reduceMotion && (mood == .idle || mood == .worried) }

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
        case .worried:
            Image(systemName: "drop.fill")
                .font(.system(size: size * 0.14))
                .foregroundStyle(Color(UIColor(hex: 0x5CE1E6)))
                .offset(x: -size * 0.58, y: size * 0.06)
        case .idle:
            EmptyView()
        }
    }
}
