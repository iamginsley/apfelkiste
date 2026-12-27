import SwiftUI

/// A little apple per app. Green and upright when used recently, yellow while it ripens, brown and fallen
/// over when it is windfall. Tilt carries the state too, not color alone. Never red: red means "is removed".
struct FreshnessApple: View {
    let freshness: Freshness
    var size: CGFloat = 14

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            AppleBody()
                .fill(freshness.color)
            Leaf()
                .fill(Color.leaf)
            Stem()
                .stroke(Color.woodDark, style: StrokeStyle(lineWidth: max(1, size / 14), lineCap: .round))
        }
        .frame(width: size, height: size)
        .rotationEffect(freshness == .windfall ? .degrees(100) : .zero)
        .animation(reduceMotion ? nil : .spring(duration: 0.4), value: freshness)
        .accessibilityElement()
        .accessibilityLabel(freshness.title)
    }
}

struct AppleBody: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.5, 0.32))
        path.addCurve(to: p(0.96, 0.56), control1: p(0.66, 0.2), control2: p(0.98, 0.26))
        path.addCurve(to: p(0.5, 1.0), control1: p(0.94, 0.86), control2: p(0.7, 1.0))
        path.addCurve(to: p(0.04, 0.56), control1: p(0.3, 1.0), control2: p(0.06, 0.86))
        path.addCurve(to: p(0.5, 0.32), control1: p(0.02, 0.26), control2: p(0.34, 0.2))
        path.closeSubpath()
        return path
    }
}

struct Leaf: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.52, 0.24))
        path.addQuadCurve(to: p(0.86, 0.02), control: p(0.6, 0.0))
        path.addQuadCurve(to: p(0.52, 0.24), control: p(0.82, 0.24))
        path.closeSubpath()
        return path
    }
}

struct Stem: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 0.5 * rect.width, y: rect.minY + 0.34 * rect.height))
        path.addQuadCurve(to: CGPoint(x: rect.minX + 0.42 * rect.width, y: rect.minY + 0.06 * rect.height),
                          control: CGPoint(x: rect.minX + 0.5 * rect.width, y: rect.minY + 0.14 * rect.height))
        return path
    }
}

/// What a removed app leaves behind: an apple core, with stem and seed.
struct CoreMark: View {
    var color: Color = .appleWindfall

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Stem().stroke(Color.woodDark, style: StrokeStyle(lineWidth: max(1.5, side / 16), lineCap: .round))
                AppleCore().fill(color)
                if side >= 20 {
                    // One seed: two of them look like eyes.
                    Ellipse()
                        .fill(.crateInside)
                        .frame(width: side * 0.08, height: side * 0.15)
                        .rotationEffect(.degrees(18))
                        .offset(y: side * 0.06)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct AppleCore: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.5, 0.2))
        path.addCurve(to: p(0.88, 0.26), control1: p(0.62, 0.1), control2: p(0.84, 0.1))
        path.addCurve(to: p(0.8, 0.88), control1: p(0.6, 0.42), control2: p(0.58, 0.72))
        path.addCurve(to: p(0.5, 0.96), control1: p(0.76, 0.98), control2: p(0.62, 1.0))
        path.addCurve(to: p(0.2, 0.88), control1: p(0.38, 1.0), control2: p(0.24, 0.98))
        path.addCurve(to: p(0.12, 0.26), control1: p(0.42, 0.72), control2: p(0.4, 0.42))
        path.addCurve(to: p(0.5, 0.2), control1: p(0.16, 0.1), control2: p(0.38, 0.1))
        path.closeSubpath()
        return path
    }
}

#Preview {
    HStack(spacing: 24) {
        ForEach(Freshness.allCases, id: \.self) { freshness in
            VStack {
                FreshnessApple(freshness: freshness, size: 48)
                Text(freshness.title)
            }
        }
    }
    .padding()
}
