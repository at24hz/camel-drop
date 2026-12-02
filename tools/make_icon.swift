// Renders the Camel Drop app icon (1024×1024 PNG) with SwiftUI on macOS.
// Usage: swift tools/make_icon.swift <output.png>
import SwiftUI
import AppKit

func rgb(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

/// Same chibi camel as the in-game mascot, happy mood.
struct Camel: View {
    var body: some View {
        Canvas { context, canvas in
            let s = canvas.width / 100
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: x * s, y: y * s, width: w * s, height: h * s)
            }
            func fill(_ p: Path, _ c: Color) { context.fill(p, with: .color(c)) }
            let fur = Color(red: 0.93, green: 0.73, blue: 0.48)
            let furDark = Color(red: 0.80, green: 0.57, blue: 0.34)
            let cream = Color(red: 1.0, green: 0.92, blue: 0.80)
            let ink = Color(red: 0.25, green: 0.14, blue: 0.10)

            for (x, c) in [(38.0, furDark), (74.0, furDark), (31.0, fur), (67.0, fur)] {
                fill(Path(roundedRect: rect(x, 66, 9, 26), cornerRadius: 4 * s), c)
                fill(Path(roundedRect: rect(x - 1, 87, 11, 6), cornerRadius: 3 * s), ink.opacity(0.55))
            }
            var tail = Path()
            tail.move(to: CGPoint(x: 88 * s, y: 56 * s))
            tail.addQuadCurve(to: CGPoint(x: 95 * s, y: 70 * s), control: CGPoint(x: 97 * s, y: 58 * s))
            context.stroke(tail, with: .color(furDark), style: StrokeStyle(lineWidth: 3 * s, lineCap: .round))
            fill(Path(ellipseIn: rect(26, 46, 64, 32)), fur)
            fill(Path(ellipseIn: rect(36, 30, 24, 28)), fur)
            fill(Path(ellipseIn: rect(58, 30, 24, 28)), fur)
            fill(Path(roundedRect: rect(42, 50, 34, 16), cornerRadius: 6 * s), Color(red: 1, green: 0.56, blue: 0.78))
            for (x, y) in [(48.0, 55.0), (58.0, 59.0), (68.0, 55.0)] {
                fill(Path(ellipseIn: rect(x, y, 4, 4)), .white.opacity(0.85))
            }
            fill(Path(roundedRect: rect(22, 30, 13, 34), cornerRadius: 6 * s), fur)
            fill(Path(ellipseIn: rect(6, 12, 32, 28)), fur)
            fill(Path(ellipseIn: rect(26, 8, 8, 11)), furDark)
            fill(Path(ellipseIn: rect(0, 24, 20, 15)), cream)
            fill(Path(ellipseIn: rect(4, 29, 3, 2.5)), ink.opacity(0.6))
            fill(Path(ellipseIn: rect(19, 28, 9, 5)), Color(red: 1, green: 0.42, blue: 0.6).opacity(0.45))
            for e in [CGPoint(x: 15 * s, y: 22 * s), CGPoint(x: 25 * s, y: 22 * s)] {
                var arc = Path()
                arc.addArc(center: CGPoint(x: e.x, y: e.y + 1.5 * s), radius: 3 * s,
                           startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
                context.stroke(arc, with: .color(ink), style: StrokeStyle(lineWidth: 2.2 * s, lineCap: .round))
            }
            var grin = Path()
            grin.addArc(center: CGPoint(x: 9 * s, y: 32 * s), radius: 3.5 * s,
                        startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            grin.closeSubpath()
            fill(grin, ink.opacity(0.8))
        }
    }
}

/// One jelly block with a smiley face.
struct Jelly: View {
    let color: UInt32
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3).fill(rgb(color).opacity(1)).brightness(-0.12)
            RoundedRectangle(cornerRadius: size * 0.3)
                .fill(LinearGradient(colors: [rgb(color).opacity(1), rgb(color)], startPoint: .top, endPoint: .bottom))
                .brightness(0.06)
                .padding(.bottom, size * 0.08)
            Capsule().fill(.white.opacity(0.5))
                .frame(width: size * 0.26, height: size * 0.13)
                .offset(x: -size * 0.2, y: -size * 0.3)
            HStack(spacing: size * 0.16) {
                Circle().frame(width: size * 0.12)
                Circle().frame(width: size * 0.12)
            }
            .foregroundStyle(Color.black.opacity(0.7))
            .offset(y: -size * 0.04)
            Capsule().fill(.pink.opacity(0.35)).frame(width: size * 0.18, height: size * 0.09)
                .offset(x: -size * 0.27, y: size * 0.1)
            Capsule().fill(.pink.opacity(0.35)).frame(width: size * 0.18, height: size * 0.09)
                .offset(x: size * 0.27, y: size * 0.1)
        }
        .frame(width: size, height: size)
    }
}

struct Icon: View {
    /// Android "maskable" variant: the launcher crops icons to a circle or squircle, keeping only
    /// the middle 80%, so the scene shrinks toward the center while the sky still fills the square.
    var maskable = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [rgb(0x221544), rgb(0x5B2A6E)], startPoint: .top, endPoint: .bottom)
            // Stars.
            ForEach(0..<14, id: \.self) { i in
                Circle().fill(.white.opacity(0.7))
                    .frame(width: CGFloat(6 + (i * 7) % 9))
                    .position(x: CGFloat((i * 173) % 1000 + 12), y: CGFloat((i * 97) % 380 + 40))
            }
            if maskable {
                // Full-size dunes behind the shrunken ones, so the sand still reaches the edges.
                Ellipse().fill(rgb(0xE89A6B).opacity(0.35)).frame(width: 1700, height: 560).position(x: 260, y: 1080)
                Ellipse().fill(rgb(0xE89A6B).opacity(0.45)).frame(width: 1600, height: 500).position(x: 860, y: 1130)
            }
            scene.scaleEffect(maskable ? 0.66 : 1, anchor: UnitPoint(x: 0.5, y: 0.5))
        }
        .frame(width: 1024, height: 1024)
    }

    private var scene: some View {
        ZStack {
            // Dunes.
            Ellipse().fill(rgb(0xE89A6B).opacity(0.45)).frame(width: 1500, height: 520).position(x: 300, y: 1060)
            Ellipse().fill(rgb(0xE89A6B).opacity(0.7)).frame(width: 1400, height: 460).position(x: 820, y: 1120)
            // Jelly stack.
            let b: CGFloat = 150
            Group {
                Jelly(color: 0x5CE1E6, size: b).position(x: 150, y: 860)
                Jelly(color: 0xFF6B8B, size: b).position(x: 150 + b, y: 860)
                Jelly(color: 0xFFD93D, size: b).position(x: 150, y: 860 - b)
                Jelly(color: 0xC77DFF, size: b).position(x: 874, y: 860)
                Jelly(color: 0x6BCB77, size: b).position(x: 874 - b, y: 860)
            }
            Camel().frame(width: 660, height: 660).position(x: 540, y: 460)
        }
        .frame(width: 1024, height: 1024)
    }
}

// Usage: swift tools/make_icon.swift [output.png] [--maskable]
let args = CommandLine.arguments.dropFirst()
let output = args.first { !$0.hasPrefix("--") } ?? "AppIcon.png"
let maskable = args.contains("--maskable")
MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: Icon(maskable: maskable))
    renderer.scale = 1
    guard let cg = renderer.cgImage else { fatalError("render failed") }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
    print("wrote \(output) \(cg.width)x\(cg.height)")
}
