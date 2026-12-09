import SwiftUI

/// The Unio mark: a U whose left half is solid and right half translucent (two halves joining),
/// with a gold dot above the right stem (the student). Geometry lives in a 100×100 box and matches
/// the app icon generator in `design/logo/make_icons.py`.
public struct UnioLogoMark: View {
    /// 0…1: how much of the solid (left) half is drawn.
    private let solid: CGFloat
    /// 0…1: how much of the translucent (right) half is drawn.
    private let echo: CGFloat
    /// 0…1: dot size.
    private let dot: CGFloat
    /// Vertical offset of the dot in mark units (negative = above its resting place), for the drop-in animation.
    private let dotLift: CGFloat
    private let ink: Color

    public init(solid: CGFloat = 1, echo: CGFloat = 1, dot: CGFloat = 1, dotLift: CGFloat = 0, ink: Color = .white) {
        self.solid = solid
        self.echo = echo
        self.dot = dot
        self.dotLift = dotLift
        self.ink = ink
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let unit = side / 100
            let stroke = StrokeStyle(lineWidth: 14 * unit, lineCap: .round, lineJoin: .round)
            ZStack {
                MarkEcho().trim(from: 0, to: echo).stroke(ink.opacity(0.55), style: stroke)
                MarkSolid().trim(from: 0, to: solid).stroke(ink, style: stroke)
                    .shadow(color: .black.opacity(0.25), radius: 1.8 * unit, y: 1.6 * unit)
                Circle()
                    .fill(UnioColor.markDot)
                    .frame(width: 19 * unit, height: 19 * unit)
                    .scaleEffect(dot)
                    .position(x: 76 * unit, y: (22 + dotLift) * unit)
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)  // a logo never mirrors
        .accessibilityHidden(true)
    }
}

/// Left stem down and around the bottom: M 24 16 L 24 54 A 26 26 0 0 0 66 74.6
struct MarkSolid: Shape {
    func path(in rect: CGRect) -> Path {
        let u = min(rect.width, rect.height) / 100
        var path = Path()
        path.move(to: CGPoint(x: 24 * u, y: 16 * u))
        path.addLine(to: CGPoint(x: 24 * u, y: 54 * u))
        // From the left (180°) through the bottom (90°) to 52.2° (y grows downward, so this is a negative sweep).
        path.addRelativeArc(center: CGPoint(x: 50 * u, y: 54 * u), radius: 26 * u,
                            startAngle: .degrees(180), delta: .degrees(-127.8))
        return path
    }
}

/// Right stem down and around the bottom the other way: M 76 44 L 76 54 A 26 26 0 0 1 34 74.6
struct MarkEcho: Shape {
    func path(in rect: CGRect) -> Path {
        let u = min(rect.width, rect.height) / 100
        var path = Path()
        path.move(to: CGPoint(x: 76 * u, y: 44 * u))
        path.addLine(to: CGPoint(x: 76 * u, y: 54 * u))
        path.addRelativeArc(center: CGPoint(x: 50 * u, y: 54 * u), radius: 26 * u,
                            startAngle: .degrees(0), delta: .degrees(127.8))
        return path
    }
}

public extension UnioColor {
    /// Gold of the logo's dot.
    static let markDot = Color(red: 1, green: 0.784, blue: 0.341)
}
