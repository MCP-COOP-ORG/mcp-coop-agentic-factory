// ABOUTME: DesignSystem/Patterns/DSPopoverAndModal.swift
// ROLE: Составные паттерны всплывающих поповеров (DSPopoverContainer, DSPopoverHeader, DSAdaptivePopoverScrollView, DSScrollablePopoverList, DSPopoverOptionRow).
// BOUNDARIES: Чистые презентационные обёртки без прямой зависимости от ModalRouter или сторов PresentationState.
// CONTEXT: Оверлейные контейнеры DesignSystem/Patterns для контекстных селекторов, инспекторов и плавающих тултипов.

package import SwiftUI

/// Режим поверхности контейнера `DSPopoverContainer`.
package enum DSPopoverSurface: Sendable, Equatable {
    /// Системный нативный Liquid Glass внутри SwiftUI `.popover` (macOS 26+).
    case nativeGlass
    /// Самостоятельная Liquid Glass поверхность для плавающих оверлеев и hover-карточек (с опциональным хвостиком).
    case floatingGlass(showsBottomTail: Bool = false)
    /// Компактная плавающая Liquid Glass капсула для ховер-тултипов и мини-превью.
    case floatingCapsule
}

/// Единый контейнер поповеров и плавающих карточек с нативным и автономным Liquid Glass.
package struct DSPopoverContainer<Content: View>: View {
    private let width: CGFloat?
    private let spacing: CGFloat
    private let surface: DSPopoverSurface
    private let content: () -> Content

    package init(
        width: CGFloat? = DSControlMetrics.popoverDefaultWidth,
        spacing: CGFloat = DSSpacing.xs,
        surface: DSPopoverSurface = .nativeGlass,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.width = width
        self.spacing = spacing
        self.surface = surface
        self.content = content
    }

    package var body: some View {
        switch surface {
        case .nativeGlass:
            popoverStack
        case let .floatingGlass(showsBottomTail):
            floatingGlassSurface(for: popoverStack, showsBottomTail: showsBottomTail)
        case .floatingCapsule:
            content()
                .padding(.horizontal, DSSpacing.sm)
                .padding(.vertical, DSSpacing.xs)
                .dsLiquidGlassSurface(
                    in: Capsule(style: .continuous),
                    tintOpacity: DSOpacity.glassTint,
                    hasMatteBacking: true,
                    showsRimStroke: true
                )
        }
    }

    private var popoverStack: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content()
        }
        .padding(DSSpacing.md)
        .frame(width: width, alignment: .leading)
    }

    private func floatingGlassSurface(for contentView: some View, showsBottomTail: Bool) -> some View {
        let resolvedWidth = width ?? DSControlMetrics.popoverDefaultWidth
        let tailHeight = showsBottomTail ? FloatingMenuPanelTokens.tailHeight : 0
        let centeredTailInset = max(
            0,
            (resolvedWidth - FloatingMenuPanelTokens.tailWidth) * FloatingMenuPanelTokens.halfFactor
        )
        let shape = FloatingMenuBubbleShape(
            cornerRadius: FloatingMenuPanelTokens.cornerRadius,
            tailWidth: FloatingMenuPanelTokens.tailWidth,
            tailHeight: tailHeight,
            tailLeadingInset: centeredTailInset
        )

        return contentView
            .padding(.bottom, tailHeight)
            .floatingGlassBubbleSurface(in: shape)
    }
}

/// Унифицированная шапка инспекторного и паспортного поповера с опциональным подзаголовком, слотом справа и
/// разделителем.
package struct DSPopoverHeader<Trailing: View>: View {
    @Environment(\.theme) private var theme

    private let systemImage: String
    private let title: String
    private let subtitle: String?
    private let tone: DSTone
    private var showsDivider = true
    private let trailing: () -> Trailing

    package init(
        systemImage: String,
        title: String,
        subtitle: String? = nil,
        tone: DSTone = .accent,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
        self.tone = tone
        self.trailing = trailing
    }

    package func showsDivider(_ visible: Bool) -> Self {
        var copy = self
        copy.showsDivider = visible
        return copy
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: systemImage)
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.toneColor(for: tone))
                VStack(alignment: .leading, spacing: .zero) {
                    Text(title)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textMuted)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: DSSpacing.xs)
                trailing()
            }
            if showsDivider {
                DSDivider()
            }
        }
    }
}

package extension DSPopoverHeader where Trailing == EmptyView {
    init(
        systemImage: String,
        title: String,
        subtitle: String? = nil,
        tone: DSTone = .accent
    ) {
        self.init(
            systemImage: systemImage,
            title: title,
            subtitle: subtitle,
            tone: tone,
            trailing: { EmptyView() }
        )
    }
}

/// Адаптивная прокручиваемая область инспекторного поповера с автоматическим ограничением высоты и пружинной анимацией.
package struct DSAdaptivePopoverScrollView<Content: View>: View {
    @State private var contentHeight: CGFloat = 0

    private let maxHeight: CGFloat
    private let spacing: CGFloat
    private let content: () -> Content

    package init(
        maxHeight: CGFloat = DSControlMetrics.popoverMaxBodyHeight,
        spacing: CGFloat = DSSpacing.sm,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.maxHeight = maxHeight
        self.spacing = spacing
        self.content = content
    }

    package var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { newHeight in
                if newHeight > 0 {
                    contentHeight = newHeight
                }
            }
        }
        .frame(height: contentHeight > 0 ? min(contentHeight, maxHeight) : nil)
        .scrollDisabled(contentHeight <= maxHeight)
        .animation(DSAnimation.panelSpring, value: contentHeight)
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
                                : (tone == .neutral ? theme.textSecondary : theme.toneColor(for: tone))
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

package extension View {
    /// Монтирует системный `.popover` лениво только при активном `isPresented`, снижая нагрузку на `AttributeGraph`
    /// списков.
    func dsLazyPopover(
        isPresented: Binding<Bool>,
        arrowEdge: Edge = .bottom,
        @ViewBuilder content: @escaping () -> some View
    ) -> some View {
        background {
            if isPresented.wrappedValue {
                Color.clear
                    .popover(isPresented: isPresented, arrowEdge: arrowEdge, content: content)
            }
        }
    }
}
