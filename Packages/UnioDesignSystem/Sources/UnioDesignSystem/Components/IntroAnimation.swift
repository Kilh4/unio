import SwiftUI

/// Animated intro shown over the app on launch: the logo springs in, the wordmark types in, then everything zooms away.
/// Honours Reduce Motion (simple fade instead).
public struct UnioIntroView: View {
    private let onFinish: @MainActor () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var logoIn = false
    @State private var lettersShown = 0
    @State private var glow = false
    @State private var leaving = false
    private let word = Array("Unio")

    public init(onFinish: @escaping @MainActor () -> Void) { self.onFinish = onFinish }

    public var body: some View {
        ZStack {
            UnioColor.heroGradient.ignoresSafeArea()
            OrbField(opacity: 0.7).ignoresSafeArea()
                .scaleEffect(glow ? 1.15 : 0.9)
            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(.white.opacity(0.16))
                        .frame(width: 112, height: 112)
                        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(.white.opacity(0.35), lineWidth: 1))
                        .shadow(color: .white.opacity(glow ? 0.45 : 0), radius: glow ? 30 : 0)
                    Text("U").font(.system(size: 64, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                }
                .scaleEffect(logoIn ? 1 : 0.4)
                .rotationEffect(.degrees(logoIn ? 0 : -25))
                .opacity(logoIn ? 1 : 0)

                HStack(spacing: 2) {
                    ForEach(Array(word.enumerated()), id: \.offset) { index, letter in
                        Text(String(letter))
                            .font(.system(size: 44, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                            .opacity(index < lettersShown ? 1 : 0)
                            .offset(y: index < lettersShown ? 0 : 18)
                            .blur(radius: index < lettersShown ? 0 : 6)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .scaleEffect(leaving ? 1.6 : 1)
        }
        .opacity(leaving ? 0 : 1)
        .task { await play() }
        .accessibilityHidden(true)
    }

    private func play() async {
        if reduceMotion {
            logoIn = true; lettersShown = word.count
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.easeOut(duration: 0.25)) { leaving = true }
            try? await Task.sleep(for: .milliseconds(250))
            onFinish()
            return
        }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.62)) { logoIn = true }
        withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { glow = true }
        try? await Task.sleep(for: .milliseconds(350))
        for i in 1...word.count {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { lettersShown = i }
            try? await Task.sleep(for: .milliseconds(90))
        }
        try? await Task.sleep(for: .milliseconds(450))
        withAnimation(.easeIn(duration: 0.35)) { leaving = true }
        try? await Task.sleep(for: .milliseconds(350))
        onFinish()
    }
}
