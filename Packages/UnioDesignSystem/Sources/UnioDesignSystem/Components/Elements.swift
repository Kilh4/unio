import SwiftUI
import SFSafeSymbols
import Pow

public struct SectionHeader: View {
    private let title: LocalizedStringKey
    private let symbol: SFSymbol?
    private let bundle: Bundle?

    public init(_ title: LocalizedStringKey, symbol: SFSymbol? = nil, bundle: Bundle? = nil) {
        self.title = title
        self.symbol = symbol
        self.bundle = bundle
    }

    public var body: some View {
        HStack(spacing: UnioSpacing.xs) {
            if let symbol { Image(systemSymbol: symbol).foregroundStyle(UnioColor.brand) }
            Text(title, bundle: bundle).font(UnioFont.headline).foregroundStyle(UnioColor.textPrimary)
            Spacer()
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// Number + caption tile (GPA, hours, absences).
public struct StatTile: View {
    private let value: String
    private let caption: String
    private let symbol: SFSymbol
    private let tint: Color

    public init(value: String, caption: String, symbol: SFSymbol, tint: Color = UnioColor.brand) {
        self.value = value
        self.caption = caption
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: UnioSpacing.xs) {
            Image(systemSymbol: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: UnioRadius.sm, style: .continuous))
            Text(value)
                .font(UnioFont.number)
                .foregroundStyle(UnioColor.textPrimary)
                .contentTransition(.numericText())
                .changeEffect(.shine, value: value)
            Text(caption).font(UnioFont.caption).foregroundStyle(UnioColor.textSecondary)
        }
        .padding(UnioSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .unioGlass(cornerRadius: UnioRadius.lg)
        .accessibilityElement(children: .combine)
    }
}

public struct Chip: View {
    private let text: String
    private let symbol: SFSymbol?
    private let tint: Color

    public init(_ text: String, symbol: SFSymbol? = nil, tint: Color = UnioColor.brand) {
        self.text = text
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemSymbol: symbol) }
            Text(text)
        }
        .font(UnioFont.caption)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .foregroundStyle(tint)
        .background(tint.opacity(0.13), in: Capsule())
    }
}

/// Big "Join now" button for online classes (min 44pt target, haptic on tap).
public struct JoinButton: View {
    private let title: LocalizedStringKey
    private let bundle: Bundle?
    private let action: () -> Void
    @State private var tapped = 0

    public init(_ title: LocalizedStringKey, bundle: Bundle? = nil, action: @escaping () -> Void) {
        self.title = title
        self.bundle = bundle
        self.action = action
    }

    public var body: some View {
        Button {
            tapped += 1
            action()
        } label: {
            Label { Text(title, bundle: bundle) } icon: { Image(systemSymbol: .videoFill) }
                .font(UnioFont.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.borderedProminent)
        .tint(.white)
        .foregroundStyle(UnioColor.brand)
        .clipShape(Capsule())
        .sensoryFeedback(.impact(weight: .medium), trigger: tapped)
    }
}

/// Live countdown text ("بعد ١٢ دقيقة") that updates every second without a timer object.
public struct CountdownText: View {
    private let target: Date
    private let now: () -> Date

    public init(to target: Date, now: @escaping () -> Date = Date.init) {
        self.target = target
        self.now = now
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            Text(target, style: .relative)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
        }
    }
}
