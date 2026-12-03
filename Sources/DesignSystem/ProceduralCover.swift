import SwiftUI

/// Simple drawn covers (shapes and duotones, no image assets) for songs without a thumbnail and
/// for the fictional DEBUG demo library. A seed of the form `style:palette:LABEL` picks them
/// explicitly (e.g. `bridge:night:SODIUM HOUR`); any other string is hashed to a style/palette.
struct ProceduralCover: View {
    let seed: String

    var body: some View {
        let spec = CoverSpec(seed: seed)
        Canvas { context, size in
            spec.draw(in: &context, size: size)
        }
        .accessibilityHidden(true)
    }
}

struct CoverPalette: Sendable {
    let top: Color
    let bottom: Color
    let a: Color
    let b: Color
    let c: Color
    let ink: Color

    static let named: [String: CoverPalette] = [
        "night": CoverPalette(top: Color(hex: 0x0E1730), bottom: Color(hex: 0x2A2440), a: Color(hex: 0xF2B45A), b: Color(hex: 0xC8553D), c: Color(hex: 0xE9D9B8), ink: Color(hex: 0xE9CF9A)),
        "ocean": CoverPalette(top: Color(hex: 0x0D1C36), bottom: Color(hex: 0x123257), a: Color(hex: 0x2E6EA6), b: Color(hex: 0x4E93C9), c: Color(hex: 0x1B4A7A), ink: Color(hex: 0xE8EEF5)),
        "atlas": CoverPalette(top: Color(hex: 0x0E1E3D), bottom: Color(hex: 0x0B1730), a: Color(hex: 0xC7A86B), b: Color(hex: 0xE0553B), c: Color(hex: 0x29406B), ink: Color(hex: 0xC7A86B)),
        "void": CoverPalette(top: Color(hex: 0x131316), bottom: Color(hex: 0x1F1F24), a: Color(hex: 0x5A5A62), b: Color(hex: 0xE56A3C), c: Color(hex: 0x8A8A92), ink: Color(hex: 0xB9B9C0)),
        "dusk": CoverPalette(top: Color(hex: 0xC9D3CF), bottom: Color(hex: 0xF0C9A0), a: Color(hex: 0x2F5A5E), b: Color(hex: 0x1D3B3F), c: Color(hex: 0xFFF1DC), ink: Color(hex: 0x1A2426)),
        "rust": CoverPalette(top: Color(hex: 0x7A2E1A), bottom: Color(hex: 0x5C2416), a: Color(hex: 0xC9652E), b: Color(hex: 0xF0C98A), c: Color(hex: 0xA8442A), ink: Color(hex: 0xF7E3C4)),
        "ember": CoverPalette(top: Color(hex: 0xE7A34E), bottom: Color(hex: 0xB4602A), a: Color(hex: 0x3A1E10), b: Color(hex: 0xF3C27A), c: Color(hex: 0x8A4A22), ink: Color(hex: 0x3A1E10)),
        "forest": CoverPalette(top: Color(hex: 0x0F2A22), bottom: Color(hex: 0x0A1712), a: Color(hex: 0xCFE3C0), b: Color(hex: 0xF5E9C8), c: Color(hex: 0xF2C14E), ink: Color(hex: 0xCFE3C0)),
        "paper": CoverPalette(top: Color(hex: 0xDCCDBD), bottom: Color(hex: 0xCDBBA8), a: Color(hex: 0xC4545A), b: Color(hex: 0x5E8C7E), c: Color(hex: 0xD99A3C), ink: Color(hex: 0x3B2E2A)),
        "concrete": CoverPalette(top: Color(hex: 0xD2D5D6), bottom: Color(hex: 0xB9BDBF), a: Color(hex: 0x8E9497), b: Color(hex: 0xA8ADB0), c: Color(hex: 0x5E8C4A), ink: Color(hex: 0x2E3133)),
        "linen": CoverPalette(top: Color(hex: 0xDDD3C2), bottom: Color(hex: 0xCFC3AE), a: Color(hex: 0x7FA6C9), b: Color(hex: 0xD0643A), c: Color(hex: 0x9DBE8C), ink: Color(hex: 0x3A3226)),
        "rose": CoverPalette(top: Color(hex: 0xEBB1A3), bottom: Color(hex: 0x4A2B4F), a: Color(hex: 0x2A1830), b: Color(hex: 0xF6D2C2), c: Color(hex: 0x8C4F78), ink: Color(hex: 0xFBE9E1)),
    ]

    static let fallbackOrder = ["night", "ocean", "atlas", "void", "rust", "ember", "forest", "rose"]
}

enum CoverStyle: String, CaseIterable, Sendable {
    case bridge, waves, rings, gridCube, horizon, stripes, sun, candle, circles, blocks, stillLife, portrait
}

struct CoverSpec: Sendable {
    let style: CoverStyle
    let palette: CoverPalette
    let label: String?

    init(seed: String) {
        let parts = seed.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        if parts.count >= 2, let style = CoverStyle(rawValue: parts[0]), let palette = CoverPalette.named[parts[1]] {
            self.style = style
            self.palette = palette
            self.label = parts.count == 3 && !parts[2].isEmpty ? parts[2] : nil
            return
        }
        let hash = StableHash.fnv1a(seed)
        let styles = CoverStyle.allCases
        self.style = styles[Int(hash % UInt64(styles.count))]
        let name = CoverPalette.fallbackOrder[Int((hash / 17) % UInt64(CoverPalette.fallbackOrder.count))]
        self.palette = CoverPalette.named[name] ?? CoverPalette.named["night"]!
        self.label = nil
    }

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height, s = min(w, h)
        let p = palette
        let full = Path(CGRect(origin: .zero, size: size))
        context.fill(full, with: .linearGradient(Gradient(colors: [p.top, p.bottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))

        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
        }

        switch style {
        case .bridge:
            let glows: [(CGFloat, CGFloat)] = [(0.2, 0.3), (0.38, 0.18), (0.6, 0.27), (0.78, 0.15), (0.3, 0.7), (0.66, 0.66), (0.86, 0.42)]
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: s * 0.025))
                for (x, y) in glows {
                    layer.fill(circle(w * x, h * y, s * 0.045), with: .color(p.a.opacity(0.35)))
                }
            }
            var deck = Path()
            deck.move(to: CGPoint(x: 0, y: h * 0.6))
            deck.addQuadCurve(to: CGPoint(x: w, y: h * 0.57), control: CGPoint(x: w * 0.5, y: h * 0.5))
            deck.addLine(to: CGPoint(x: w, y: h * 0.64))
            deck.addQuadCurve(to: CGPoint(x: 0, y: h * 0.67), control: CGPoint(x: w * 0.5, y: h * 0.57))
            deck.closeSubpath()
            context.fill(deck, with: .color(Color(hex: 0x080C18)))
            for x in [0.15, 0.38, 0.62, 0.85] as [CGFloat] {
                context.fill(Path(CGRect(x: w * x - w * 0.018, y: h * 0.6, width: w * 0.036, height: h * 0.4)), with: .color(Color(hex: 0x080C18).opacity(x == 0.15 || x == 0.85 ? 0 : 1)))
                context.fill(circle(w * x, h * (0.555 - 0.04 * (1 - abs(x - 0.5) * 2)), s * 0.012), with: .color(p.a))
            }
            for (index, color) in [p.a, p.c, p.b].enumerated() {
                var trail = Path()
                let y = h * (0.84 + 0.04 * CGFloat(index))
                trail.move(to: CGPoint(x: 0, y: y))
                trail.addQuadCurve(to: CGPoint(x: w, y: y - h * 0.08), control: CGPoint(x: w * 0.5, y: y - h * 0.01))
                context.stroke(trail, with: .color(color.opacity(0.85)), lineWidth: max(0.5, s * 0.008))
            }
        case .waves:
            context.fill(circle(w * 0.74, h * 0.22, s * 0.045), with: .color(p.ink))
            for index in 0..<3 {
                let y = h * (0.56 + 0.12 * CGFloat(index))
                var wave = Path()
                wave.move(to: CGPoint(x: 0, y: y))
                wave.addCurve(to: CGPoint(x: w * 0.5, y: y), control1: CGPoint(x: w * 0.17, y: y - h * 0.07), control2: CGPoint(x: w * 0.33, y: y + h * 0.07))
                wave.addCurve(to: CGPoint(x: w, y: y), control1: CGPoint(x: w * 0.67, y: y - h * 0.07), control2: CGPoint(x: w * 0.83, y: y + h * 0.07))
                wave.addLine(to: CGPoint(x: w, y: h))
                wave.addLine(to: CGPoint(x: 0, y: h))
                wave.closeSubpath()
                context.fill(wave, with: .color([p.a, p.b, p.c][index].opacity(0.9)))
            }
        case .rings:
            let center = CGPoint(x: w * 0.5, y: h * 0.55)
            var radius = s * 0.05
            while radius < s * 0.62 {
                context.stroke(circle(center.x, center.y, radius), with: .color(p.a.opacity(0.75)), lineWidth: max(0.5, s * 0.005))
                radius += s * 0.055
            }
            context.fill(circle(w * 0.54, h * 0.5, s * 0.022), with: .color(p.b))
        case .gridCube:
            let vanishing = CGPoint(x: w * 0.5, y: h * 0.5)
            for index in -6...6 {
                var line = Path()
                line.move(to: vanishing)
                line.addLine(to: CGPoint(x: w * 0.5 + CGFloat(index) * w * 0.22, y: h))
                context.stroke(line, with: .color(p.a.opacity(0.55)), lineWidth: max(0.5, s * 0.004))
            }
            for step in 1...6 {
                let t = CGFloat(step) / 6
                let y = vanishing.y + (h - vanishing.y) * t * t
                context.stroke(Path(CGRect(x: 0, y: y, width: w, height: 0.01)), with: .color(p.a.opacity(0.45)), lineWidth: max(0.5, s * 0.004))
            }
            var cube = context
            cube.translateBy(x: w * 0.6, y: h * 0.3)
            cube.rotate(by: .degrees(12))
            cube.fill(Path(CGRect(x: -s * 0.065, y: -s * 0.065, width: s * 0.13, height: s * 0.13)), with: .color(p.b))
        case .horizon:
            let sea = CGRect(x: 0, y: h * 0.6, width: w, height: h * 0.4)
            context.fill(circle(w * 0.5, h * 0.6, s * 0.08), with: .color(p.c))
            context.fill(Path(sea), with: .linearGradient(Gradient(colors: [p.a, p.b]), startPoint: CGPoint(x: 0, y: sea.minY), endPoint: CGPoint(x: 0, y: h)))
            context.fill(Path(CGRect(x: w * 0.5 - s * 0.015, y: h * 0.6, width: s * 0.03, height: h * 0.25)), with: .color(p.c.opacity(0.35)))
            context.fill(Path(CGRect(x: w * 0.36, y: h * 0.575, width: w * 0.14, height: h * 0.022)), with: .color(p.ink))
            context.fill(Path(CGRect(x: w * 0.41, y: h * 0.55, width: w * 0.04, height: h * 0.026)), with: .color(p.ink))
        case .stripes:
            let heights: [CGFloat] = [0.16, 0.05, 0.03, 0.1, 0.05, 0.12, 0.03, 0.09, 0.06, 0.31]
            let colors = [p.top, p.b, p.c, p.a, p.b, p.c, p.ink, p.a, p.b, p.bottom]
            var y: CGFloat = 0
            for (height, color) in zip(heights, colors) {
                context.fill(Path(CGRect(x: 0, y: y, width: w, height: h * height + 0.5)), with: .color(color))
                y += h * height
            }
            var wedge = Path()
            wedge.move(to: CGPoint(x: 0, y: h * 0.62))
            wedge.addLine(to: CGPoint(x: w, y: h * 0.48))
            wedge.addLine(to: CGPoint(x: w, y: h * 0.66))
            wedge.addLine(to: CGPoint(x: 0, y: h * 0.82))
            wedge.closeSubpath()
            context.fill(wedge, with: .color(p.bottom.opacity(0.75)))
        case .sun:
            context.fill(circle(w * 0.5, h * 0.44, s * 0.27), with: .color(p.a))
            context.stroke(circle(w * 0.5, h * 0.44, s * 0.3), with: .color(p.b.opacity(0.6)), lineWidth: max(0.5, s * 0.006))
            context.fill(Path(CGRect(x: 0, y: h * 0.74, width: w, height: h * 0.26)), with: .color(p.c))
            for index in 0..<4 {
                let y = h * (0.78 + 0.05 * CGFloat(index))
                context.fill(Path(CGRect(x: 0, y: y, width: w, height: max(0.5, h * 0.006))), with: .color(p.b.opacity(0.5)))
            }
            context.fill(Path(CGRect(x: w * 0.493, y: h * 0.62, width: w * 0.014, height: h * 0.13)), with: .color(p.a))
        case .candle:
            var beam = Path()
            beam.move(to: CGPoint(x: w * 0.46, y: 0))
            beam.addLine(to: CGPoint(x: w * 0.54, y: 0))
            beam.addLine(to: CGPoint(x: w * 0.64, y: h * 0.86))
            beam.addLine(to: CGPoint(x: w * 0.36, y: h * 0.86))
            beam.closeSubpath()
            context.fill(beam, with: .linearGradient(Gradient(colors: [p.a.opacity(0.05), p.a.opacity(0.32)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.86)))
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: s * 0.04))
                layer.fill(circle(w * 0.5, h * 0.62, s * 0.06), with: .color(p.c.opacity(0.6)))
            }
            context.fill(Path(ellipseIn: CGRect(x: w * 0.49, y: h * 0.585, width: w * 0.02, height: h * 0.05)), with: .color(p.c))
            context.fill(Path(CGRect(x: w * 0.485, y: h * 0.64, width: w * 0.03, height: h * 0.2)), with: .color(p.b))
        case .circles:
            context.blendMode = .multiply
            context.fill(circle(w * 0.4, h * 0.44, s * 0.21), with: .color(p.a.opacity(0.9)))
            context.fill(circle(w * 0.6, h * 0.42, s * 0.21), with: .color(p.b.opacity(0.9)))
            context.fill(circle(w * 0.5, h * 0.6, s * 0.18), with: .color(p.c.opacity(0.9)))
            context.blendMode = .normal
            context.stroke(circle(w * 0.42, h * 0.46, s * 0.21), with: .color(p.ink.opacity(0.5)), lineWidth: max(0.5, s * 0.004))
        case .blocks:
            let buildings: [(CGFloat, CGFloat, CGFloat, Color)] = [(0.1, 0.4, 0.26, p.a), (0.34, 0.22, 0.24, p.b), (0.6, 0.46, 0.3, p.a)]
            for (x, top, width, color) in buildings {
                let rect = CGRect(x: w * x, y: h * top, width: w * width, height: h * (0.86 - top))
                context.fill(Path(rect), with: .color(color))
                var line = rect.minY + h * 0.06
                while line < rect.maxY - h * 0.04 {
                    context.fill(Path(CGRect(x: rect.minX + rect.width * 0.15, y: line, width: rect.width * 0.7, height: max(0.5, h * 0.008))), with: .color(p.ink.opacity(0.35)))
                    line += h * 0.07
                }
            }
            context.fill(Path(CGRect(x: 0, y: h * 0.86, width: w, height: h * 0.14)), with: .color(p.ink.opacity(0.75)))
            context.fill(circle(w * 0.6, h * 0.8, s * 0.09), with: .color(p.c))
            context.fill(circle(w * 0.7, h * 0.83, s * 0.07), with: .color(p.c.opacity(0.85)))
        case .stillLife:
            context.fill(Path(CGRect(x: 0, y: h * 0.72, width: w, height: h * 0.28)), with: .color(p.bottom.opacity(0.9)))
            context.fill(Path(roundedRect: CGRect(x: w * 0.2, y: h * 0.38, width: w * 0.14, height: h * 0.36), cornerRadius: w * 0.02), with: .color(p.a))
            context.fill(Path(ellipseIn: CGRect(x: w * 0.2, y: h * 0.36, width: w * 0.14, height: h * 0.05)), with: .color(p.a.opacity(0.7)))
            context.fill(circle(w * 0.5, h * 0.66, s * 0.075), with: .color(p.b))
            context.fill(Path(CGRect(x: w * 0.62, y: h * 0.57, width: s * 0.17, height: s * 0.16)), with: .color(p.c))
        case .portrait:
            context.fill(circle(w * 0.5, h * 0.42, s * 0.15), with: .color(p.a))
            context.fill(Path(ellipseIn: CGRect(x: w * 0.16, y: h * 0.62, width: w * 0.68, height: h * 0.6)), with: .color(p.a))
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: s * 0.05))
                layer.fill(circle(w * 0.8, h * 0.2, s * 0.12), with: .color(p.b.opacity(0.35)))
            }
        }

        if let label, s >= 96 {
            let text = Text(label)
                .font(.system(size: max(6, s * 0.05), weight: .heavy))
                .tracking(s * 0.008)
                .foregroundStyle(p.ink.opacity(0.9))
            context.draw(text, at: CGPoint(x: w * 0.08, y: h * 0.08), anchor: .topLeading)
        }
    }
}

/// FNV-1a, stable across launches (unlike `Hasher`).
enum StableHash {
    static func fnv1a(_ string: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return hash
    }
}
