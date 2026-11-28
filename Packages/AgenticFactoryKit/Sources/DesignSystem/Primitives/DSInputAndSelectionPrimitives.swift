// ABOUTME: DesignSystem/Primitives/DSInputAndSelectionPrimitives.swift
// ROLE: Базовые поля ввода и переключатели: DSTextField, DSToggle, DSSegmentItem и DSSegmentedControl.
// BOUNDARIES: Сбрасывает системный .textFieldStyle(.plain) и Aqua-контролы; не зависит от сторов или домена.
// CONTEXT: Базовые контролы ввода и выбора DesignSystem для форм, фильтров, настроек и тулбаров.

package import SwiftUI

/// Стандартная размерная сетка интерактивных контролов `DesignSystem`.
package nonisolated enum DSControlSize: String, CaseIterable, Sendable {
    case compact
    case regular
    case large

    var height: CGFloat {
        switch self {
        case .compact: DSControlMetrics.compactHeight
        case .regular: DSControlMetrics.regularHeight
        case .large: DSControlMetrics.largeHeight
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .compact: DSSpacing.md
        case .regular: DSSpacing.lg
        case .large: DSSpacing.xl
        }
    }

    private enum IconPointSizeTokens {
        static let compact: CGFloat = 11
        static let regular: CGFloat = 12
        static let large: CGFloat = 13
    }

    var iconPointSize: CGFloat {
        switch self {
        case .compact: IconPointSizeTokens.compact
        case .regular: IconPointSizeTokens.regular
        case .large: IconPointSizeTokens.large
        }
    }

    @MainActor
    var font: Font {
        switch self {
        case .compact: DSTypography.captionMedium
        case .regular: DSTypography.callout.weight(.medium)
        case .large: DSTypography.bodyMedium
        }
    }
}

/// Однострочное поле ввода с поддержкой поиска, кнопки очистки и фокусного контура `ThemePalette`.
package struct DSTextField: View {
    private enum Tokens {
        static let iconSize: CGFloat = 12
    }

    @Environment(\.theme) private var theme
    @FocusState private var isFocused: Bool
    @State private var isHovered = false

    private let placeholder: String
    @Binding private var text: String
    private let leadingSymbol: String?
    private let isSearch: Bool
    private let isSecure: Bool
    private let clearTooltip: String
    private let accessibilityID: String?
    private let onSubmit: (() -> Void)?

    package init(
        placeholder: String,
        text: Binding<String>,
        leadingSymbol: String? = nil,
        isSearch: Bool = false,
        isSecure: Bool = false,
        clearTooltip: String = "",
        accessibilityID: String? = nil,
        onSubmit: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.leadingSymbol = leadingSymbol
        self.isSearch = isSearch
        self.isSecure = isSecure
        self.clearTooltip = clearTooltip
        self.accessibilityID = accessibilityID
        self.onSubmit = onSubmit
    }

    private var effectiveLeadingSymbol: String? {
        leadingSymbol ?? (isSearch ? AppSymbols.search : nil)
    }

    package var body: some View {
        HStack(spacing: DSSpacing.sm) {
            if let symbol = effectiveLeadingSymbol {
                Image(systemName: symbol)
                    .font(.system(size: Tokens.iconSize, weight: .medium))
                    .foregroundStyle(isFocused ? theme.accentPrimary : theme.textMuted)
            }

            Group {
                if isSecure {
                    SecureField(
                        String(),
                        text: $text,
                        prompt: Text(verbatim: placeholder).foregroundStyle(theme.textMuted)
                    )
                } else {
                    TextField(
                        String(),
                        text: $text,
                        prompt: Text(verbatim: placeholder).foregroundStyle(theme.textMuted)
                    )
                }
            }
            .textFieldStyle(.plain)
            .font(DSTypography.callout)
            .foregroundStyle(theme.textPrimary)
            .focused($isFocused)
            .onSubmit {
                onSubmit?()
            }
            .optionalAccessibilityIdentifier(accessibilityID)

            if isSearch, !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    DSButtonLabel(leadingSymbol: AppSymbols.clearText)
                }
                .buttonStyle(.ds(.bare(
                    tone: .neutral,
                    size: .s,
                    behavior: DSButtonBehavior(tooltip: clearTooltip)
                )))
            }
        }
        .padding(.horizontal, DSSpacing.md)
        .frame(height: DSControlMetrics.regularHeight)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(theme.surfaceInput)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .strokeBorder(borderColor, lineWidth: isFocused ? DSStroke.focused : DSStroke.subtle)
        )
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
    }

    private var borderColor: Color {
        if isFocused {
            return theme.accentPrimary
        }
        return isHovered ? theme.borderHover : theme.borderSubtle
    }
}

// MARK: - Единый движок свитчеров (SSOT для DSToggle и DSSegmentedControl)

private enum DSSwitchTokens {
    static let trackPadding: CGFloat = DSSpacing.xxs
    static let trackPaddingDouble: CGFloat = DSSpacing.xxs * 2
    static let trackRadius: CGFloat = DSRadius.md
    static let thumbRadius: CGFloat = DSRadius.sm
    static let thumbShadowRadius: CGFloat = 2
    static let thumbShadowY: CGFloat = 1
    static let thumbShadowOpacity: Double = 0.22
    static let indicatorGeometryID = "ds.switch.active.thumb"
    static let accessibilityOnValue = "1"
    static let accessibilityOffValue = "0"
    static let stepBackward = -1
    static let stepForward = 1
    static let toggleRegularWidth: CGFloat = 38
    static let toggleRegularHeight: CGFloat = 22
    static let toggleCompactWidth: CGFloat = 32
    static let toggleCompactHeight: CGFloat = 18
    static let toggleOnTrackOpacity: Double = 0.06
    static let toggleOnThumbTintOpacity: Double = 0.42
}

/// Единая стеклянная плашка-ползунок для всех свитчеров (`DSToggle` и `DSSegmentedControl`).
private struct DSSwitchGlassThumb: View {
    @Environment(\.theme) private var theme

    var tintColor: Color?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DSSwitchTokens.thumbRadius, style: .continuous)
        let glassTint = tintColor?.opacity(DSSwitchTokens.toggleOnThumbTintOpacity)
            ?? theme.surfaceContent.opacity(DSOpacity.glassTint)

        GlassEffectContainer(spacing: DSSpacing.sm) {
            Color.clear
                .glassEffect(.regular.tint(glassTint).interactive(), in: shape)
        }
        .allowsHitTesting(false)
        .overlay(shape.strokeBorder(theme.borderHover, lineWidth: DSStroke.subtle))
        .shadow(
            color: theme.cardShadowColor.opacity(DSSwitchTokens.thumbShadowOpacity),
            radius: DSSwitchTokens.thumbShadowRadius,
            x: .zero,
            y: DSSwitchTokens.thumbShadowY
        )
    }
}

/// Единый трек для всех свитчеров (`DSToggle` и `DSSegmentedControl`) с деликатной подсветкой `ON`.
private struct DSSwitchTrackModifier: ViewModifier {
    @Environment(\.theme) private var theme

    var highlightColor: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DSSwitchTokens.trackRadius, style: .continuous)
        content
            .padding(DSSwitchTokens.trackPadding)
            .background {
                ZStack {
                    shape.fill(theme.surfaceInput)
                    if let highlightColor {
                        shape.fill(highlightColor.opacity(DSSwitchTokens.toggleOnTrackOpacity))
                    }
                }
            }
            .overlay(
                shape.strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
            )
    }
}

/// Единый `ToggleStyle` для бинарных тумблеров поверх общего трека и стеклянного ползунка `DesignSystem`.
struct DSSwitchToggleStyle: ToggleStyle {
    @Environment(\.theme) private var theme

    var isCompact = false

    private var trackWidth: CGFloat {
        isCompact ? DSSwitchTokens.toggleCompactWidth : DSSwitchTokens.toggleRegularWidth
    }

    private var trackHeight: CGFloat {
        isCompact ? DSSwitchTokens.toggleCompactHeight : DSSwitchTokens.toggleRegularHeight
    }

    private var thumbSide: CGFloat {
        trackHeight - DSSwitchTokens.trackPaddingDouble
    }

    func makeBody(configuration: Configuration) -> some View {
        let activeColor: Color? = configuration.isOn ? theme.statusSuccess : nil
        Button {
            configuration.isOn.toggle()
        } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Color.clear
                    .frame(
                        width: trackWidth - DSSwitchTokens.trackPaddingDouble,
                        height: thumbSide
                    )
                DSSwitchGlassThumb(tintColor: activeColor)
                    .frame(width: thumbSide, height: thumbSide)
            }
            .animation(DSAnimation.panelSpring, value: configuration.isOn)
            .modifier(DSSwitchTrackModifier(highlightColor: activeColor))
            .contentShape(.rect(cornerRadius: DSSwitchTokens.trackRadius))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(
            Text(verbatim: configuration.isOn
                ? DSSwitchTokens.accessibilityOnValue
                : DSSwitchTokens.accessibilityOffValue)
        )
    }
}

/// Переключатель в стиле `DesignSystem` поверх единого трека и стеклянного ползунка (`DSSwitchToggleStyle`).
package struct DSToggle: View {
    @Environment(\.theme) private var theme

    private let title: String
    private let subtitle: String?
    @Binding private var isOn: Bool
    private let accessibilityID: String?

    package init(
        title: String,
        subtitle: String? = nil,
        isOn: Binding<Bool>,
        accessibilityID: String? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self._isOn = isOn
        self.accessibilityID = accessibilityID
    }

    package var body: some View {
        HStack(spacing: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                Text(title)
                    .font(DSTypography.callout.weight(.medium))
                    .foregroundStyle(theme.textPrimary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
            }

            Spacer(minLength: DSSpacing.sm)

            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(DSSwitchToggleStyle())
                .optionalAccessibilityIdentifier(accessibilityID)
        }
    }
}

/// Элемент сегментного переключателя `DSSegmentedControl`.
package struct DSSegmentItem<ID: Hashable & Sendable>: Identifiable, Sendable {
    package let id: ID
    package let title: String
    package let systemImage: String?
    package let tooltip: String
    package let isDisabled: Bool

    package init(
        id: ID,
        title: String = "",
        systemImage: String? = nil,
        tooltip: String = "",
        isDisabled: Bool = false
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.tooltip = tooltip
        self.isDisabled = isDisabled
    }

    var effectiveAccessibilityLabel: String {
        if !title.isEmpty {
            return title
        }
        return tooltip
    }
}

/// Единый горизонтальный сегментный переключатель macOS поверх общего трека и стеклянного ползунка `DesignSystem`
/// с концентрическими углами, клавиатурной навигацией (`←`/`→`) и VoiceOver.
package struct DSSegmentedControl<ID: Hashable & Sendable>: View {
    @Environment(\.theme) private var theme
    @Namespace private var selectionNamespace
    @State private var hoveredID: ID?

    private let items: [DSSegmentItem<ID>]
    @Binding private var selection: ID
    private let size: DSControlSize
    private let accessibilityID: String?

    package init(
        items: [DSSegmentItem<ID>],
        selection: Binding<ID>,
        size: DSControlSize = .regular,
        accessibilityID: String? = nil
    ) {
        self.items = items
        self._selection = selection
        self.size = size
        self.accessibilityID = accessibilityID
    }

    private var segmentHeight: CGFloat {
        max(
            DSControlMetrics.compactHeight - DSSwitchTokens.trackPaddingDouble,
            size.height - DSSwitchTokens.trackPaddingDouble
        )
    }

    package var body: some View {
        HStack(spacing: DSSpacing.xxs) {
            ForEach(items) { item in
                segmentButton(for: item)
            }
        }
        .animation(DSAnimation.panelSpring, value: selection)
        .modifier(DSSwitchTrackModifier())
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { moveSelection(by: DSSwitchTokens.stepBackward) }
        .onKeyPress(.rightArrow) { moveSelection(by: DSSwitchTokens.stepForward) }
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(accessibilityID)
    }

    private func segmentButton(for item: DSSegmentItem<ID>) -> some View {
        let isSelected = item.id == selection
        let isHovered = hoveredID == item.id && !item.isDisabled

        return Button {
            select(item.id)
        } label: {
            segmentLabel(for: item)
                .foregroundStyle(isSelected || isHovered ? theme.textPrimary : theme.textSecondary)
                .padding(.horizontal, item.title.isEmpty ? DSSpacing.md : size.horizontalPadding)
                .frame(height: segmentHeight)
                .background {
                    segmentBackground(isSelected: isSelected)
                }
                .contentShape(.rect(cornerRadius: DSSwitchTokens.thumbRadius))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(item.isDisabled)
        .opacity(item.isDisabled ? DSOpacity.disabled : 1)
        .pointingHandCursor()
        .onHover { hovering in
            hoveredID = (hovering && !item.isDisabled) ? item.id : (hoveredID == item.id ? nil : hoveredID)
        }
        .help(item.tooltip)
        .accessibilityLabel(item.effectiveAccessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }

    private func segmentLabel(for item: DSSegmentItem<ID>) -> some View {
        HStack(spacing: DSSpacing.xs) {
            if let systemImage = item.systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: size.iconPointSize, weight: .medium))
            }
            if !item.title.isEmpty {
                Text(item.title)
                    .font(size.font)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private func segmentBackground(isSelected: Bool) -> some View {
        if isSelected {
            DSSwitchGlassThumb()
                .matchedGeometryEffect(
                    id: DSSwitchTokens.indicatorGeometryID,
                    in: selectionNamespace
                )
        }
    }

    private func select(_ id: ID) {
        guard selection != id else { return }
        selection = id
    }

    private func moveSelection(by delta: Int) -> KeyPress.Result {
        let enabledItems = items.filter { !$0.isDisabled }
        guard !enabledItems.isEmpty,
              let currentIndex = enabledItems.firstIndex(where: { $0.id == selection }) else {
            return .ignored
        }
        let targetIndex = min(max(currentIndex + delta, 0), enabledItems.count - 1)
        guard targetIndex != currentIndex else {
            return .handled
        }
        select(enabledItems[targetIndex].id)
        return .handled
    }
}
