import SwiftUI

/// Glass-like card. Uses Liquid Glass on iOS 26+, material + hairline on older systems.
public struct UnioCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    public init(padding: CGFloat = UnioSpacing.md, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .unioGlass(cornerRadius: UnioRadius.lg)
    }
}

/// Featured card with the hero gradient and soft orbs.
public struct HeroCard<Content: View>: View {
    private let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        content
            .padding(UnioSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .background {
                ZStack {
                    UnioColor.heroGradient
                    OrbField(opacity: 0.55)
                }
                .clipShape(RoundedRectangle(cornerRadius: UnioRadius.xl, style: .continuous))
            }
            .shadow(color: UnioColor.brand.opacity(0.35), radius: 24, y: 12)
    }
}

extension View {
    @ViewBuilder
    public func unioGlass(cornerRadius: CGFloat) -> some View {
        #if compiler(>=6.2) && os(iOS)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            legacyGlass(cornerRadius: cornerRadius)
        }
        #else
        legacyGlass(cornerRadius: cornerRadius)
        #endif
    }

    private func legacyGlass(cornerRadius: CGFloat) -> some View {
        background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
    }
}

/// Slowly drifting gradient orbs (the visual signature of Unio). Static when Reduce Motion is on.
public struct OrbField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let opacity: Double

    public init(opacity: Double = 0.4) { self.opacity = opacity }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { proxy in
                let size = proxy.size
                ZStack {
                    orb(UnioColor.violet, diameter: size.width * 0.7)
                        .offset(x: size.width * (0.35 + 0.05 * sin(t / 6)), y: -size.height * (0.3 + 0.05 * cos(t / 7)))
                    orb(Color(red: 1, green: 0.35, blue: 0.5), diameter: size.width * 0.55)
                        .offset(x: -size.width * (0.3 + 0.04 * cos(t / 5)), y: size.height * (0.35 + 0.05 * sin(t / 8)))
                    orb(UnioColor.accent, diameter: size.width * 0.35)
                        .offset(x: size.width * 0.1 * sin(t / 9), y: size.height * 0.1 * cos(t / 6))
                }
                .frame(width: size.width, height: size.height)
            }
        }
        .opacity(opacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func orb(_ color: Color, diameter: CGFloat) -> some View {
        Circle().fill(RadialGradient(colors: [color, color.opacity(0)], center: .center, startRadius: 0, endRadius: diameter / 2))
            .frame(width: diameter, height: diameter)
            .blur(radius: 30)
    }
}

/// App background: tinted canvas with faint orbs.
public struct UnioBackground: View {
    public init() {}
    public var body: some View {
        ZStack {
            UnioColor.background
            OrbField(opacity: 0.18)
        }
        .ignoresSafeArea()
    }
}
