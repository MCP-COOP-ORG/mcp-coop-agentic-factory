// ABOUTME: DesignSystem/Patterns/DSPopoverAndModal.swift
// ROLE: Составные паттерны всплывающих поповеров (DSPopoverContainer, DSScrollablePopoverList, DSPopoverOptionRow) и модальных окон (DSModalFrame).
// BOUNDARIES: Чистые презентационные обёртки без прямой зависимости от ModalRouter или сторов PresentationState.
// CONTEXT: Оверлейные контейнеры DesignSystem/Patterns для контекстных селекторов, модальных листов и диалогов безопасности.

package import SwiftUI

private enum PopoverContainerTokens {
    static let shadowRadius: CGFloat = 14
    static let shadowYOffset: CGFloat = 6
}

/// Режим поверхности контейнера `DSPopoverContainer`.
package enum DSPopoverSurface: Sendable {
    /// Системный нативный Liquid Glass внутри SwiftUI `.popover` (macOS 26+).
    case nativeGlass
    /// Непрозрачная карточная подложка для встроенных плавающих оверлеев.
    case card
}

/// Всплывающий контейнер поповера с поддержкой нативного Liquid Glass и карточного режима.
package struct DSPopoverContainer<Content: View>: View {
    @Environment(\.theme) private var theme

    private let width: CGFloat?
    private let surface: DSPopoverSurface
    private let content: () -> Content

    package init(
        width: CGFloat? = DSControlMetrics.popoverDefaultWidth,
        surface: DSPopoverSurface = .nativeGlass,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.width = width
        self.surface = surface
        self.content = content
    }

    package var body: some View {
        let stack = VStack(alignment: .leading, spacing: DSSpacing.xs) {
            content()
        }
        .padding(DSSpacing.md)
        .frame(width: width)

        switch surface {
        case .nativeGlass:
            stack
        case .card:
            stack
                .background(
                    RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                        .fill(theme.surfaceContent)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                        .strokeBorder(theme.borderHover, lineWidth: DSStroke.subtle)
                )
                .shadow(
                    color: theme.cardShadowColor.opacity(DSOpacity.popoverShadow),
                    radius: PopoverContainerTokens.shadowRadius,
                    x: .zero,
                    y: PopoverContainerTokens.shadowYOffset
                )
        }
    }
}

/// Список элементов поповера с автоматическим вертикальным скроллом при превышении `maxVisibleItems`.
package struct DSScrollablePopoverList<Content: View>: View {
    private let itemCount: Int
    private let maxVisibleItems: Int
    private let rowEstimatedHeight: CGFloat
    private let content: Content

    package init(
        itemCount: Int,
        maxVisibleItems: Int,
        rowEstimatedHeight: CGFloat = DSControlMetrics.popoverRowEstimatedHeight,
        @ViewBuilder content: () -> Content
    ) {
        self.itemCount = itemCount
        self.maxVisibleItems = maxVisibleItems
        self.rowEstimatedHeight = rowEstimatedHeight
        self.content = content()
    }

    package var body: some View {
        let stack = VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            content
        }
        if itemCount > maxVisibleItems {
            ScrollView {
                stack
            }
            .scrollContentBackground(.hidden)
            .frame(height: CGFloat(maxVisibleItems) * rowEstimatedHeight)
        } else {
            stack
        }
    }
}

/// Интерактивная строка выбора внутри `DSPopoverContainer`.
package struct DSPopoverOptionRow: View {
    private enum Tokens {
        static let iconSize: CGFloat = 12
        static let checkSize: CGFloat = 11
        static let submenuChevronSize: CGFloat = 10
        static let accentSubtitleOpacity: Double = 0.85
    }

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private let title: String
    private let subtitle: String?
    private let iconSource: DSIconSource?
    private let isSelected: Bool
    private let isKeyboardHighlighted: Bool
    private let hasSubmenu: Bool
    private let tone: DSTone
    private let useSystemMenuHighlight: Bool
    private let accessibilityID: String?
    private let onHoverChanged: ((Bool) -> Void)?
    private let action: () -> Void

    package init(
        title: String,
        subtitle: String? = nil,
        systemImage: String? = nil,
        iconSource: DSIconSource? = nil,
        isSelected: Bool = false,
        isKeyboardHighlighted: Bool = false,
        hasSubmenu: Bool = false,
        tone: DSTone = .neutral,
        useSystemMenuHighlight: Bool = false,
        accessibilityID: String? = nil,
        onHoverChanged: ((Bool) -> Void)? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.iconSource = iconSource ?? systemImage.map { .symbol($0) }
        self.isSelected = isSelected
        self.isKeyboardHighlighted = isKeyboardHighlighted
        self.hasSubmenu = hasSubmenu
        self.tone = tone
        self.useSystemMenuHighlight = useSystemMenuHighlight
        self.accessibilityID = accessibilityID
        self.onHoverChanged = onHoverChanged
        self.action = action
    }

    private var isHighlighted: Bool {
        isHovered || isKeyboardHighlighted
    }

    private var isAccentHighlighted: Bool {
        useSystemMenuHighlight && isHighlighted
    }

    private var rowBackgroundColor: Color {
        if isAccentHighlighted {
            return theme.accentPrimary
        }
        if isSelected {
            return useSystemMenuHighlight ? .clear : theme.surfaceSelected
        }
        return isHighlighted ? theme.surfaceHover : .clear
    }

    package var body: some View {
        Button(action: action) {
            HStack(spacing: DSSpacing.sm) {
                if let iconSource {
                    DSIconView(source: iconSource, size: Tokens.iconSize)
                        .foregroundStyle(
                            isAccentHighlighted
                                ? theme.textOnAccent
                                : (tone == .neutral ? theme.textSecondary : theme.foregroundColor(for: tone))
                        )
                }

                VStack(alignment: .leading, spacing: .zero) {
                    Text(title)
                        .font(DSTypography.callout.weight(isSelected ? .medium : .regular))
                        .foregroundStyle(isAccentHighlighted ? theme.textOnAccent : theme.textPrimary)
                        .lineLimit(1)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(DSTypography.caption)
                            .foregroundStyle(isAccentHighlighted ? theme.textOnAccent
                                .opacity(Tokens.accentSubtitleOpacity) : theme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: DSSpacing.sm)

                if isSelected {
                    Image(systemName: AppSymbols.checkmark)
                        .font(.system(size: Tokens.checkSize, weight: .semibold))
                        .foregroundStyle(isAccentHighlighted ? theme.textOnAccent : theme.accentPrimary)
                }

                if hasSubmenu {
                    Image(systemName: AppSymbols.chevronRight)
                        .font(.system(size: Tokens.submenuChevronSize, weight: .semibold))
                        .foregroundStyle(isAccentHighlighted ? theme.textOnAccent : theme.textMuted)
                }
            }
            .padding(.horizontal, DSSpacing.sm)
            .padding(.vertical, DSSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .fill(rowBackgroundColor)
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
            onHoverChanged?(hovering)
        }
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

private enum ModalFrameTokens {
    static let headerIconSize: CGFloat = 15
    static let shadowRadius: CGFloat = 20
}

/// Модальный каркас в фирменном стиле папочных карточек (`2pt borderStrong`, `12pt DSRadius.card`).
package struct DSModalFrame<Content: View, FooterContent: View>: View {
    @Environment(\.theme) private var theme

    private let title: String
    private let systemImage: String?
    private let tone: DSTone
    private let width: CGFloat
    private let closeTooltip: String
    private let accessibilityID: String?
    private let closeAccessibilityID: String?
    private let onClose: (() -> Void)?
    private let content: () -> Content
    private let footer: () -> FooterContent

    package init(
        title: String,
        systemImage: String? = nil,
        tone: DSTone = .neutral,
        width: CGFloat = DSControlMetrics.modalDefaultWidth,
        closeTooltip: String = "",
        accessibilityID: String? = nil,
        closeAccessibilityID: String? = nil,
        onClose: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder footer: @escaping () -> FooterContent
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
        self.width = width
        self.closeTooltip = closeTooltip
        self.accessibilityID = accessibilityID
        self.closeAccessibilityID = closeAccessibilityID
        self.onClose = onClose
        self.content = content
        self.footer = footer
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: .zero) {
            HStack(spacing: DSSpacing.sm) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: ModalFrameTokens.headerIconSize, weight: .semibold))
                        .foregroundStyle(tone == .neutral ? theme.accentPrimary : theme.foregroundColor(for: tone))
                }

                Text(title)
                    .font(DSTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: DSSpacing.md)

                if let onClose {
                    DSIconButton(
                        systemImage: AppSymbols.close,
                        tooltip: closeTooltip,
                        variant: .ghost,
                        size: .regular,
                        accessibilityID: closeAccessibilityID,
                        action: onClose
                    )
                }
            }
            .padding(.horizontal, DSSpacing.xl)
            .padding(.vertical, DSSpacing.lg)

            DSDivider()

            VStack(alignment: .leading, spacing: DSSpacing.md) {
                content()
            }
            .padding(DSSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)

            if FooterContent.self != EmptyView.self {
                DSDivider()
                HStack(spacing: DSSpacing.md) {
                    Spacer(minLength: 0)
                    footer()
                }
                .padding(.horizontal, DSSpacing.xl)
                .padding(.vertical, DSSpacing.lg)
            }
        }
        .frame(width: width)
        .frame(minHeight: DSControlMetrics.modalMinHeight)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.card, style: .continuous)
                .fill(theme.surfaceContent)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.card, style: .continuous)
                .strokeBorder(theme.borderStrong, lineWidth: DSStroke.strong)
        )
        .shadow(
            color: theme.cardShadowColor.opacity(DSOpacity.cardShadow),
            radius: ModalFrameTokens.shadowRadius,
            x: .zero,
            y: .zero
        )
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

package extension DSModalFrame where FooterContent == EmptyView {
    /// Упрощённый инициализатор модального каркаса без футера кнопок.
    init(
        title: String,
        systemImage: String? = nil,
        tone: DSTone = .neutral,
        width: CGFloat = DSControlMetrics.modalDefaultWidth,
        closeTooltip: String = "",
        accessibilityID: String? = nil,
        closeAccessibilityID: String? = nil,
        onClose: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            title: title,
            systemImage: systemImage,
            tone: tone,
            width: width,
            closeTooltip: closeTooltip,
            accessibilityID: accessibilityID,
            closeAccessibilityID: closeAccessibilityID,
            onClose: onClose,
            content: content,
            footer: { EmptyView() }
        )
    }
}
