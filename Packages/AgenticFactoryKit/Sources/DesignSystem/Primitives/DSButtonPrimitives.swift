// ABOUTME: DesignSystem/Primitives/DSButtonPrimitives.swift
// ROLE: Базовые интерактивные кнопки DSButton, DSIconButton, DSIconMenuButton и DSMenuOptionButton поверх .buttonStyle(.plain) и .pointingHandCursor().
// BOUNDARIES: Запрещены доменные модели и сырые магические числа; все стили читаются из ThemePalette и шкал DesignSystem.
// CONTEXT: Базовые кнопочные атомы DesignSystem, на которые опираются паттерны и виджеты фич.

package import SwiftUI

/// Визуальный вариант кнопки `DSButton`.
package nonisolated enum DSButtonVariant: String, CaseIterable, Sendable {
    case primary
    case secondary
    case ghost
    case destructive
    case success
    case warning
}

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

    var iconSlotSize: CGFloat {
        switch self {
        case .compact, .regular: DSControlMetrics.iconSlot
        case .large: DSControlMetrics.largeIconSlot
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .compact: DSSpacing.md
        case .regular: DSSpacing.lg
        case .large: DSSpacing.xl
        }
    }

    var iconPointSize: CGFloat {
        switch self {
        case .compact: 11
        case .regular: 12
        case .large: 13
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

/// Вариант иконочной кнопки `DSIconButton`.
package nonisolated enum DSIconButtonVariant: Sendable, Equatable {
    case ghost
    case outlined
    case chromeless
}

/// Универсальная текстовая/иконочная кнопка дизайн-системы с полной защитой от системных бейзелов macOS.
package struct DSButton: View {
    private enum Tokens {
        static let primaryHoverOverlayOpacity: Double = 0.10
        static let spinnerScale: CGFloat = 0.55
    }

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private let title: String
    private let leadingSymbol: String?
    private let trailingSymbol: String?
    private let variant: DSButtonVariant
    private let size: DSControlSize
    private let isLoading: Bool
    private let isDisabled: Bool
    private let accessibilityID: String?
    private let action: () -> Void

    package init(
        title: String,
        leadingSymbol: String? = nil,
        trailingSymbol: String? = nil,
        variant: DSButtonVariant = .secondary,
        size: DSControlSize = .regular,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        accessibilityID: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.leadingSymbol = leadingSymbol
        self.trailingSymbol = trailingSymbol
        self.variant = variant
        self.size = size
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.accessibilityID = accessibilityID
        self.action = action
    }

    private var isInteractive: Bool {
        !isDisabled && !isLoading
    }

    package var body: some View {
        Button(action: action) {
            HStack(spacing: DSSpacing.sm) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(Tokens.spinnerScale)
                        .frame(width: size.iconPointSize, height: size.iconPointSize)
                } else if let leadingSymbol {
                    Image(systemName: leadingSymbol)
                        .font(.system(size: size.iconPointSize, weight: .medium))
                }

                Text(title)
                    .font(size.font)
                    .lineLimit(1)

                if let trailingSymbol {
                    Image(systemName: trailingSymbol)
                        .font(.system(size: size.iconPointSize, weight: .medium))
                }
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, size.horizontalPadding)
            .frame(height: size.height)
            .background(backgroundShape)
            .overlay(borderShape)
            .contentShape(.rect(cornerRadius: DSRadius.sm))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!isInteractive)
        .opacity(isDisabled ? DSOpacity.disabled : 1.0)
        .pointingHandCursor(enabled: isInteractive)
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .optionalAccessibilityIdentifier(accessibilityID)
    }

    private var foregroundColor: Color {
        switch variant {
        case .primary:
            theme.textOnAccent
        case .secondary:
            theme.textPrimary
        case .ghost:
            isHovered ? theme.textPrimary : theme.textSecondary
        case .destructive:
            theme.statusError
        case .success:
            theme.statusSuccess
        case .warning:
            theme.statusWarning
        }
    }

    @ViewBuilder
    private var backgroundShape: some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
        switch variant {
        case .primary:
            shape
                .fill(theme.accentPrimary)
                .overlay(
                    shape.fill(Color.white.opacity(isHovered && isInteractive ? Tokens.primaryHoverOverlayOpacity : 0))
                )
        case .secondary:
            shape.fill(isHovered && isInteractive ? theme.surfaceHover : theme.surfaceElevated)
        case .ghost:
            shape.fill(isHovered && isInteractive ? theme.surfaceHover : .clear)
        case .destructive:
            tintedBackground(shape: shape, tone: .danger)
        case .success:
            tintedBackground(shape: shape, tone: .success)
        case .warning:
            tintedBackground(shape: shape, tone: .warning)
        }
    }

    private func tintedBackground(shape: RoundedRectangle, tone: DSTone) -> some View {
        shape
            .fill(theme.subtleFillColor(for: tone))
            .overlay(
                shape.fill(
                    theme.foregroundColor(for: tone)
                        .opacity(isHovered && isInteractive ? DSOpacity.tintSubtle : 0)
                )
            )
    }

    @ViewBuilder
    private var borderShape: some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
        switch variant {
        case .primary:
            shape.strokeBorder(theme.accentPrimary, lineWidth: DSStroke.subtle)
        case .secondary:
            shape.strokeBorder(
                isHovered && isInteractive ? theme.borderHover : theme.borderSubtle,
                lineWidth: DSStroke.subtle
            )
        case .ghost:
            EmptyView()
        case .destructive:
            shape.strokeBorder(theme.subtleBorderColor(for: .danger), lineWidth: DSStroke.subtle)
        case .success:
            shape.strokeBorder(theme.subtleBorderColor(for: .success), lineWidth: DSStroke.subtle)
        case .warning:
            shape.strokeBorder(theme.subtleBorderColor(for: .warning), lineWidth: DSStroke.subtle)
        }
    }
}

/// Компактная квадратная кнопка-иконка с поддержкой тултипа, поворота и активного состояния.
package struct DSIconButton: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private let systemImage: String
    private let tooltip: String
    private let variant: DSIconButtonVariant
    private let size: DSControlSize
    private let customIconSize: CGFloat?
    private let tone: DSTone?
    private let isActive: Bool
    private let rotationDegrees: Double
    private let accessibilityID: String?
    private let action: () -> Void

    package init(
        systemImage: String,
        tooltip: String = "",
        variant: DSIconButtonVariant = .ghost,
        size: DSControlSize = .regular,
        iconSize: CGFloat? = nil,
        tone: DSTone? = nil,
        isActive: Bool = false,
        rotationDegrees: Double = 0,
        accessibilityID: String? = nil,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.tooltip = tooltip
        self.variant = variant
        self.size = size
        self.customIconSize = iconSize
        self.tone = tone
        self.isActive = isActive
        self.rotationDegrees = rotationDegrees
        self.accessibilityID = accessibilityID
        self.action = action
    }

    package var body: some View {
        Button(action: action) {
            DSIconControlSlot(
                systemImage: systemImage,
                size: size,
                customIconSize: customIconSize,
                variant: variant,
                tone: tone,
                isHovered: isHovered,
                isActive: isActive,
                rotationDegrees: rotationDegrees
            )
            .contentShape(.rect(cornerRadius: DSRadius.sm))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .optionalHelp(tooltip)
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

/// Компактная квадратная кнопка-меню с иконкой: `DSIconControlSlot` рендерится отдельно от `Menu`, чтобы SwiftUI-ховер
/// на macOS стабильно обновлял цвет.
package struct DSIconMenuButton<MenuContent: View>: View {
    @State private var isHovered = false

    private let systemImage: String
    private let tooltip: String
    private let variant: DSIconButtonVariant
    private let size: DSControlSize
    private let customIconSize: CGFloat?
    private let isActive: Bool
    private let accessibilityID: String?
    @ViewBuilder private let menuContent: () -> MenuContent

    package init(
        systemImage: String,
        tooltip: String = "",
        variant: DSIconButtonVariant = .chromeless,
        size: DSControlSize = .regular,
        iconSize: CGFloat? = nil,
        isActive: Bool = false,
        accessibilityID: String? = nil,
        @ViewBuilder menuContent: @escaping () -> MenuContent
    ) {
        self.systemImage = systemImage
        self.tooltip = tooltip
        self.variant = variant
        self.size = size
        self.customIconSize = iconSize
        self.isActive = isActive
        self.accessibilityID = accessibilityID
        self.menuContent = menuContent
    }

    package var body: some View {
        ZStack {
            DSIconControlSlot(
                systemImage: systemImage,
                size: size,
                customIconSize: customIconSize,
                variant: variant,
                isHovered: isHovered,
                isActive: isActive,
                rotationDegrees: 0
            )

            Menu {
                menuContent()
            } label: {
                Color.clear
                    .frame(width: size.iconSlotSize, height: size.iconSlotSize)
                    .contentShape(.rect(cornerRadius: DSRadius.sm))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: size.iconSlotSize, height: size.iconSlotSize)
        }
        .frame(width: size.iconSlotSize, height: size.iconSlotSize)
        .contentShape(.rect(cornerRadius: DSRadius.sm))
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .optionalHelp(tooltip)
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

/// Пункт выпадающего `Menu` с опциональной галочкой выбранного состояния (`DRY` для `DSIconMenuButton`).
package struct DSMenuOptionButton: View {
    private let title: String
    private let isSelected: Bool
    private let accessibilityID: String?
    private let action: () -> Void

    package init(
        title: String,
        isSelected: Bool,
        accessibilityID: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isSelected = isSelected
        self.accessibilityID = accessibilityID
        self.action = action
    }

    package var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                if isSelected {
                    Image(systemName: AppSymbols.checkmark)
                }
            }
        }
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

private struct DSIconControlSlot: View {
    @Environment(\.theme) private var theme

    let systemImage: String
    let size: DSControlSize
    let customIconSize: CGFloat?
    let variant: DSIconButtonVariant
    var tone: DSTone?
    let isHovered: Bool
    let isActive: Bool
    let rotationDegrees: Double

    var body: some View {
        DSIconView(source: .symbol(systemImage), size: customIconSize ?? size.iconPointSize)
            .rotationEffect(.degrees(rotationDegrees))
            .foregroundStyle(foregroundColor)
            .frame(width: size.iconSlotSize, height: size.iconSlotSize)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(borderOverlay)
    }

    private var foregroundColor: Color {
        if let tone {
            let baseColor = theme.foregroundColor(for: tone)
            return (isActive || isHovered) ? baseColor : baseColor.opacity(DSOpacity.inactiveIcon)
        }
        if variant == .chromeless {
            if isHovered {
                return theme.textPrimary
            }
            return isActive ? theme.tabActiveIcon : theme.textSecondary
        }
        if isActive {
            return theme.accentPrimary
        }
        return isHovered ? theme.textPrimary : theme.textSecondary
    }

    private var backgroundColor: Color {
        if variant == .chromeless {
            return .clear
        }
        if isActive {
            return theme.surfaceSelected
        }
        if isHovered {
            return theme.surfaceHover
        }
        return variant == .outlined ? theme.surfaceElevated : .clear
    }

    @ViewBuilder
    private var borderOverlay: some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
        if variant != .chromeless, variant == .outlined || isActive {
            shape.strokeBorder(
                isActive ? theme.accentPrimary
                    .opacity(DSOpacity.borderTint) : (isHovered ? theme.borderHover : theme.borderSubtle),
                lineWidth: DSStroke.subtle
            )
        }
    }
}

package extension View {
    /// Применяет `.accessibilityIdentifier`, только если передан непустой идентификатор.
    @ViewBuilder
    func optionalAccessibilityIdentifier(_ id: String?) -> some View {
        if let id, !id.isEmpty {
            accessibilityIdentifier(id)
        } else {
            self
        }
    }

    /// Применяет `.help(...)`, только если передана непустая подсказка.
    @ViewBuilder
    func optionalHelp(_ tooltip: String) -> some View {
        if tooltip.isEmpty {
            self
        } else {
            help(tooltip)
        }
    }

    /// Включает курсор руки при наведении, когда контрол интерактивен.
    @ViewBuilder
    func pointingHandCursor(enabled: Bool) -> some View {
        if enabled {
            pointingHandCursor()
        } else {
            self
        }
    }
}
