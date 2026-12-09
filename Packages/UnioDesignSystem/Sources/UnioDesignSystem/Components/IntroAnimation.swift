import SwiftUI

/// Launch animation: the two halves of the mark draw in and meet, the dot drops in with a ripple,
/// the wordmark rises, then the mark zooms through the screen into the app (about 2 s).
/// With Reduce Motion it is a short cross-fade.
public struct UnioIntroView: View {
    private let onFinish: @MainActor () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var solid: CGFloat = 0
    @State private var echo: CGFloat = 0
    @State private var dot: CGFloat = 0
    @State private var dotLift: CGFloat = -40
    @State private var ripple = false
    @State private var wordmark = false
    @State private var glow = false
    @State private var leaving = false

    public init(onFinish: @escaping @MainActor () -> Void) { self.onFinish = onFinish }

    public var body: some View {
        ZStack {
            UnioColor.heroGradient.ignoresSafeArea()
            OrbField(opacity: 0.55).ignoresSafeArea()
                .scaleEffect(glow ? 1.12 : 0.92)
            VStack(spacing: 22) {
                ZStack {
                    // Ripple from the dot when it lands (the mark is 150 pt, so 1 unit = 1.5 pt).
                    Circle()
                        .stroke(UnioColor.markDot.opacity(ripple ? 0 : 0.9), lineWidth: 3)
                        .frame(width: 28, height: 28)
                        .scaleEffect(ripple ? 4 : 0.6)
                        .position(x: 76 * 1.5, y: 22 * 1.5)
                    UnioLogoMark(solid: solid, echo: echo, dot: dot, dotLift: dotLift)
                }
                .frame(width: 150, height: 150)
                .shadow(color: .white.opacity(glow ? 0.35 : 0), radius: glow ? 28 : 0)

                Text("unio")
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .tracking(wordmark ? 1 : 14)
                    .foregroundStyle(.white)
                    .opacity(wordmark ? 1 : 0)
                    .offset(y: wordmark ? 0 : 14)
                    .blur(radius: wordmark ? 0 : 8)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .scaleEffect(leaving ? 7 : 1, anchor: UnitPoint(x: 0.5, y: 0.36))
            .opacity(leaving ? 0 : 1)
        }
        .opacity(leaving ? 0 : 1)
        .task { await play() }
        .sensoryFeedback(.impact(weight: .light), trigger: dot)
        .accessibilityHidden(true)
    }

    private func play() async {
        if reduceMotion {
            solid = 1; echo = 1; dot = 1; dotLift = 0; wordmark = true
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.easeOut(duration: 0.25)) { leaving = true }
            try? await Task.sleep(for: .milliseconds(250))
            onFinish()
            return
        }
        withAnimation(.easeInOut(duration: 0.7)) { solid = 1 }
        try? await Task.sleep(for: .milliseconds(220))
        withAnimation(.easeInOut(duration: 0.6)) { echo = 1 }
        try? await Task.sleep(for: .milliseconds(520))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { dot = 1; dotLift = 0 }
        try? await Task.sleep(for: .milliseconds(120))
        withAnimation(.easeOut(duration: 0.6)) { ripple = true }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { wordmark = true }
        withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) { glow = true }
        try? await Task.sleep(for: .milliseconds(750))
        withAnimation(.easeIn(duration: 0.4)) { leaving = true }
        try? await Task.sleep(for: .milliseconds(380))
        onFinish()
    }
}
