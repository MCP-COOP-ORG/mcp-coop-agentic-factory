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

/// Кастомный тактильный переключатель в стиле `DesignSystem` без системной обводки Aqua.
package struct DSToggle: View {
    private enum Tokens {
        static let trackWidth: CGFloat = 34
        static let trackHeight: CGFloat = 18
        static let thumbSize: CGFloat = 14
        static let thumbInset: CGFloat = 2
    }

    @Environment(\.theme) private var theme
    @State private var isHovered = false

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
        Button {
            withAnimation(DSAnimation.micro) {
                isOn.toggle()
            }
        } label: {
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

                Capsule(style: .continuous)
                    .fill(isOn ? theme.accentPrimary : theme.surfaceInput)
                    .frame(width: Tokens.trackWidth, height: Tokens.trackHeight)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isOn ? theme.accentPrimary : (isHovered ? theme.borderHover : theme.borderSubtle),
                                lineWidth: DSStroke.subtle
                            )
                    )
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Circle()
                            .fill(isOn ? theme.textOnAccent : theme.textSecondary)
                            .frame(width: Tokens.thumbSize, height: Tokens.thumbSize)
                            .padding(Tokens.thumbInset)
                    }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

/// Элемент сегментного переключателя `DSSegmentedControl`.
package struct DSSegmentItem<ID: Hashable & Sendable>: Identifiable, Sendable {
    package let id: ID
    package let title: String
    package let systemImage: String?
    package let isDisabled: Bool
    package let accessibilityID: String?

    package init(
        id: ID,
        title: String,
        systemImage: String? = nil,
        isDisabled: Bool = false,
        accessibilityID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.isDisabled = isDisabled
        self.accessibilityID = accessibilityID
    }
}

private enum SegmentedControlTokens {
    static let trackPadding: CGFloat = 2
    static let disabledOpacity: Double = 0.45
}

/// Горизонтальный сегментный переключатель в треке `surfaceInput` с активной плашкой `surfaceContent`.
package struct DSSegmentedControl<ID: Hashable & Sendable>: View {
    @Environment(\.theme) private var theme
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

    package var body: some View {
        HStack(spacing: DSSpacing.xxs) {
            ForEach(items) { item in
                segmentButton(for: item)
            }
        }
        .padding(SegmentedControlTokens.trackPadding)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceInput)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
        .optionalAccessibilityIdentifier(accessibilityID)
    }

    private func segmentButton(for item: DSSegmentItem<ID>) -> some View {
        let isSelected = item.id == selection
        let isHovered = hoveredID == item.id && !item.isDisabled

        return Button {
            withAnimation(DSAnimation.micro) {
                selection = item.id
            }
        } label: {
            HStack(spacing: DSSpacing.xs) {
                if let systemImage = item.systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: size.iconPointSize, weight: .medium))
                }
                Text(item.title)
                    .font(size.font)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected || isHovered ? theme.textPrimary : theme.textSecondary)
            .padding(.horizontal, size.horizontalPadding)
            .frame(height: max(
                DSControlMetrics.compactHeight - SegmentedControlTokens.trackPadding * 2,
                size.height - SegmentedControlTokens.trackPadding * 2
            ))
            .background(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .fill(isSelected ? theme.surfaceContent : (isHovered ? theme.surfaceHover : .clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .strokeBorder(
                        isSelected ? theme.borderHover : .clear,
                        lineWidth: DSStroke.subtle
                    )
            )
            .contentShape(.rect(cornerRadius: DSRadius.sm))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(item.isDisabled)
        .opacity(item.isDisabled ? SegmentedControlTokens.disabledOpacity : 1)
        .pointingHandCursor()
        .onHover { hovering in
            hoveredID = (hovering && !item.isDisabled) ? item.id : (hoveredID == item.id ? nil : hoveredID)
        }
        .optionalAccessibilityIdentifier(item.accessibilityID)
    }
}
