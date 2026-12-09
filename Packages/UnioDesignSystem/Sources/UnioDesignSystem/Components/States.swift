import SwiftUI
import SFSafeSymbols

/// Placeholder block with a shimmer (static when Reduce Motion is on).
public struct SkeletonBlock: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1
    private let height: CGFloat

    public init(height: CGFloat = 72) { self.height = height }

    public var body: some View {
        RoundedRectangle(cornerRadius: UnioRadius.lg, style: .continuous)
            .fill(UnioColor.textSecondary.opacity(0.12))
            .frame(height: height)
            .overlay {
                if !reduceMotion {
                    GeometryReader { proxy in
                        LinearGradient(colors: [.clear, .white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: proxy.size.width * 0.6)
                            .offset(x: phase * proxy.size.width)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: UnioRadius.lg, style: .continuous))
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1.4 }
            }
            .accessibilityLabel(Text("جاري التحميل", bundle: .module))
    }
}

/// A column of skeleton rows shown while a list loads for the first time. Matches list row rhythm
/// so the screen does not jump when the real rows arrive.
public struct SkeletonList: View {
    private let count: Int
    private let rowHeight: CGFloat

    public init(count: Int = 5, rowHeight: CGFloat = 72) {
        self.count = count
        self.rowHeight = rowHeight
    }

    public var body: some View {
        VStack(spacing: UnioSpacing.sm) {
            ForEach(0..<count, id: \.self) { _ in SkeletonBlock(height: rowHeight) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, UnioSpacing.lg)
        .padding(.top, UnioSpacing.lg)
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}

public struct EmptyStateView: View {
    private let title: LocalizedStringKey
    private let message: LocalizedStringKey
    private let symbol: SFSymbol
    private let bundle: Bundle?

    // Discrete bounce once on appear (the indefinite variant needs iOS 18).
    @State private var appeared = false

    public init(_ title: LocalizedStringKey, message: LocalizedStringKey, symbol: SFSymbol, bundle: Bundle? = nil) {
        self.title = title
        self.message = message
        self.symbol = symbol
        self.bundle = bundle
    }

    public var body: some View {
        VStack(spacing: UnioSpacing.sm) {
            Image(systemSymbol: symbol)
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(UnioColor.brand.gradient)
                .symbolEffect(.bounce, value: appeared)
            Text(title, bundle: bundle).font(UnioFont.title)
            Text(message, bundle: bundle).font(UnioFont.body).foregroundStyle(UnioColor.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(UnioSpacing.xl)
        .frame(maxWidth: .infinity)
        .onAppear { appeared = true }
    }
}

/// Inline banner for stale data / errors, always with a way forward.
public struct StatusBanner: View {
    public enum Kind: Sendable { case stale, error, info }
    private let kind: Kind
    private let text: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    public init(_ kind: Kind, text: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.kind = kind
        self.text = text
        self.actionTitle = actionTitle
        self.action = action
    }

    private var tint: Color {
        switch kind {
        case .stale: UnioColor.warning
        case .error: UnioColor.danger
        case .info: UnioColor.violet
        }
    }

    private var symbol: SFSymbol {
        switch kind {
        case .stale: .clockArrowCirclepath
        case .error: .exclamationmarkTriangleFill
        case .info: .infoCircleFill
        }
    }

    public var body: some View {
        HStack(spacing: UnioSpacing.sm) {
            Image(systemSymbol: symbol).foregroundStyle(tint)
            Text(text).font(UnioFont.caption).foregroundStyle(UnioColor.textPrimary)
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(actionTitle, action: action).font(UnioFont.caption.bold()).tint(tint)
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, UnioSpacing.md)
        .padding(.vertical, UnioSpacing.xs)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: UnioRadius.md, style: .continuous))
    }
}

/// Screen state used by every feature (idle / loading / loaded / empty / failed with cached data).
public enum LoadState<Value> {
    case idle
    case loading
    case loaded(Value, isStale: Bool)
    case empty
    case failed(message: String, cached: Value?)

    public var value: Value? {
        switch self {
        case .loaded(let value, _): value
        case .failed(_, let cached): cached
        default: nil
        }
    }
}

extension LoadState: Sendable where Value: Sendable {}
