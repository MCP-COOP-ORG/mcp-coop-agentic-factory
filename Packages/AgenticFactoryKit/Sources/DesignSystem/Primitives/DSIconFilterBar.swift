// ABOUTME: DesignSystem/Primitives/DSIconFilterBar.swift
// ROLE: Примитивы правого сайдбара: DSIconFilterBar, DSDestructiveConfirmIconButton и DSFileNameLabel (подсветка расширения).
// BOUNDARIES: Принимает только POD-параметры; запрещены доменные модели, PresentationState и локальные магические числа.
// CONTEXT: Базовые переиспользуемые примитивы DesignSystem для вкладок FeatureDiagnostics и FeatureSourceControl.

package import SwiftUI

/// Описание одного иконочного элемента быстрой фильтрации в `DSIconFilterBar`.
package struct DSIconFilterItem<ID: Hashable & Sendable>: Identifiable, Sendable {
    package let id: ID
    package let systemImage: String
    package let tooltip: String
    package let tone: DSTone?
    package let usesPaletteCutout: Bool
    package let accessibilityID: String?

    package init(
        id: ID,
        systemImage: String,
        tooltip: String = "",
        tone: DSTone? = nil,
        usesPaletteCutout: Bool = false,
        accessibilityID: String? = nil
    ) {
        self.id = id
        self.systemImage = systemImage
        self.tooltip = tooltip
        self.tone = tone
        self.usesPaletteCutout = usesPaletteCutout
        self.accessibilityID = accessibilityID
    }
}

/// Плоский ряд `.chromeless`-иконок быстрой фильтрации с ведущей кнопкой сброса «Все» (`selection == nil`).
package struct DSIconFilterBar<ID: Hashable & Sendable>: View {
    @Environment(\.theme) private var theme
    @State private var hoveredID: ID?
    @State private var isAllHovered = false

    private let allSystemImage: String
    private let allTooltip: String
    private let allAccessibilityID: String?
    private let items: [DSIconFilterItem<ID>]
    @Binding private var selection: ID?

    package init(
        allSystemImage: String,
        allTooltip: String = "",
        allAccessibilityID: String? = nil,
        items: [DSIconFilterItem<ID>],
        selection: Binding<ID?>
    ) {
        self.allSystemImage = allSystemImage
        self.allTooltip = allTooltip
        self.allAccessibilityID = allAccessibilityID
        self.items = items
        self._selection = selection
    }

    private struct FilterButtonConfig {
        let systemImage: String
        let tooltip: String
        let tone: DSTone?
        let usesPaletteCutout: Bool
        let isSelected: Bool
        let isHovered: Bool
        let accessibilityID: String?
    }

    package var body: some View {
        HStack(spacing: DSSpacing.xxs) {
            filterButton(
                FilterButtonConfig(
                    systemImage: allSystemImage,
                    tooltip: allTooltip,
                    tone: nil,
                    usesPaletteCutout: false,
                    isSelected: selection == nil,
                    isHovered: isAllHovered,
                    accessibilityID: allAccessibilityID
                ),
                onHoverChanged: { isAllHovered = $0 },
                action: { selection = nil }
            )

            ForEach(items) { item in
                let isSelected = selection == item.id
                filterButton(
                    FilterButtonConfig(
                        systemImage: item.systemImage,
                        tooltip: item.tooltip,
                        tone: item.tone,
                        usesPaletteCutout: item.usesPaletteCutout,
                        isSelected: isSelected,
                        isHovered: hoveredID == item.id,
                        accessibilityID: item.accessibilityID
                    ),
                    onHoverChanged: { hovering in
                        hoveredID = hovering ? item.id : (hoveredID == item.id ? nil : hoveredID)
                    },
                    action: {
                        selection = isSelected ? nil : item.id
                    }
                )
            }
        }
    }

    private func filterButton(
        _ config: FilterButtonConfig,
        onHoverChanged: @escaping (Bool) -> Void,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(DSAnimation.micro) {
                action()
            }
        } label: {
            filterIcon(
                systemImage: config.systemImage,
                tone: config.tone,
                usesPaletteCutout: config.usesPaletteCutout,
                isSelected: config.isSelected,
                isHovered: config.isHovered
            )
            .frame(width: DSControlMetrics.iconSlot, height: DSControlMetrics.iconSlot)
            .contentShape(.rect(cornerRadius: DSRadius.sm))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                onHoverChanged(hovering)
            }
        }
        .optionalHelp(config.tooltip)
        .optionalAccessibilityIdentifier(config.accessibilityID)
    }

    @ViewBuilder
    private func filterIcon(
        systemImage: String,
        tone: DSTone?,
        usesPaletteCutout: Bool,
        isSelected: Bool,
        isHovered: Bool
    ) -> some View {
        let color = resolvedColor(tone: tone, isSelected: isSelected, isHovered: isHovered)

        if usesPaletteCutout {
            Image(systemName: systemImage)
                .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                .symbolRenderingMode(.palette)
                .foregroundStyle(theme.textOnAccent, color)
        } else {
            Image(systemName: systemImage)
                .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                .foregroundStyle(color)
        }
    }

    private func resolvedColor(
        tone: DSTone?,
        isSelected: Bool,
        isHovered: Bool
    ) -> Color {
        guard let tone else {
            return (isSelected || isHovered) ? theme.tabActiveIcon : theme.textSecondary
        }
        let baseColor = theme.toneColor(for: tone)
        return (isSelected || isHovered) ? baseColor : baseColor.opacity(DSOpacity.inactiveIcon)
    }
}

/// Единая красная `.chromeless`-кнопка разрушительного действия с подтверждающим поповером (`DRY` для Revert / Delete).
package struct DSDestructiveConfirmIconButton<ExtraContent: View>: View {
    @Environment(\.theme) private var theme
    @State private var isPresented = false

    private let systemImage: String
    private let tooltip: String
    private let confirmTitle: String
    private let confirmMessage: String
    private let confirmActionTitle: String
    private let cancelTitle: String
    private let buttonAccessibilityID: String?
    private let popoverAccessibilityID: String?
    private let confirmAccessibilityID: String?
    private let cancelAccessibilityID: String?
    private let onPopoverWillOpen: (() -> Void)?
    private let extraContent: () -> ExtraContent
    private let onConfirm: () -> Void

    package init(
        systemImage: String,
        tooltip: String,
        confirmTitle: String,
        confirmMessage: String,
        confirmActionTitle: String,
        cancelTitle: String,
        buttonAccessibilityID: String? = nil,
        popoverAccessibilityID: String? = nil,
        confirmAccessibilityID: String? = nil,
        cancelAccessibilityID: String? = nil,
        onPopoverWillOpen: (() -> Void)? = nil,
        @ViewBuilder extraContent: @escaping () -> ExtraContent,
        onConfirm: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.tooltip = tooltip
        self.confirmTitle = confirmTitle
        self.confirmMessage = confirmMessage
        self.confirmActionTitle = confirmActionTitle
        self.cancelTitle = cancelTitle
        self.buttonAccessibilityID = buttonAccessibilityID
        self.popoverAccessibilityID = popoverAccessibilityID
        self.confirmAccessibilityID = confirmAccessibilityID
        self.cancelAccessibilityID = cancelAccessibilityID
        self.onPopoverWillOpen = onPopoverWillOpen
        self.extraContent = extraContent
        self.onConfirm = onConfirm
    }

    package init(
        systemImage: String,
        tooltip: String,
        confirmTitle: String,
        confirmMessage: String,
        confirmActionTitle: String,
        cancelTitle: String,
        buttonAccessibilityID: String? = nil,
        popoverAccessibilityID: String? = nil,
        confirmAccessibilityID: String? = nil,
        cancelAccessibilityID: String? = nil,
        onConfirm: @escaping () -> Void
    ) where ExtraContent == EmptyView {
        self.init(
            systemImage: systemImage,
            tooltip: tooltip,
            confirmTitle: confirmTitle,
            confirmMessage: confirmMessage,
            confirmActionTitle: confirmActionTitle,
            cancelTitle: cancelTitle,
            buttonAccessibilityID: buttonAccessibilityID,
            popoverAccessibilityID: popoverAccessibilityID,
            confirmAccessibilityID: confirmAccessibilityID,
            cancelAccessibilityID: cancelAccessibilityID,
            onPopoverWillOpen: nil,
            extraContent: { EmptyView() },
            onConfirm: onConfirm
        )
    }

    package var body: some View {
        DSIconButton(
            systemImage: systemImage,
            tooltip: tooltip,
            variant: .chromeless,
            size: .compact,
            iconSize: DSControlMetrics.barIconSize,
            tone: .danger,
            isActive: isPresented,
            accessibilityID: buttonAccessibilityID
        ) {
            if !isPresented {
                onPopoverWillOpen?()
            }
            isPresented.toggle()
        }
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            DSPopoverContainer {
                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    HStack(spacing: DSSpacing.xs) {
                        Image(systemName: AppSymbols.statusError)
                            .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                            .foregroundStyle(theme.statusError)
                        Text(confirmTitle)
                            .font(DSTypography.cardTitle)
                            .foregroundStyle(theme.textPrimary)
                    }

                    Text(confirmMessage)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    extraContent()

                    HStack(spacing: DSSpacing.xs) {
                        Spacer(minLength: 0)

                        DSButton(
                            title: cancelTitle,
                            variant: .secondary,
                            size: .compact,
                            accessibilityID: cancelAccessibilityID
                        ) {
                            isPresented = false
                        }

                        DSButton(
                            title: confirmActionTitle,
                            variant: .destructive,
                            size: .compact,
                            accessibilityID: confirmAccessibilityID
                        ) {
                            isPresented = false
                            onConfirm()
                        }
                    }
                }
                .padding(DSSpacing.xs)
            }
            .optionalAccessibilityIdentifier(popoverAccessibilityID)
        }
    }
}

/// Отображение имени файла с оранжевой подсветкой расширения (`.swift`, `.md`, `.png`) в едином стиле сайдбара.
package struct DSFileNameLabel: View {
    private enum Tokens {
        static let extensionDot: Character = "."
    }

    @Environment(\.theme) private var theme

    private let fileName: String
    private let baseColor: Color

    package init(fileName: String, baseColor: Color) {
        self.fileName = fileName
        self.baseColor = baseColor
    }

    private var splitName: (stem: String, ext: String) {
        guard let dotIndex = fileName.lastIndex(of: Tokens.extensionDot),
              dotIndex != fileName.startIndex else {
            return (fileName, "")
        }
        return (String(fileName[..<dotIndex]), String(fileName[dotIndex...]))
    }

    package var body: some View {
        let parts = splitName
        if parts.ext.isEmpty {
            Text(verbatim: parts.stem)
                .foregroundStyle(baseColor)
        } else {
            Text(attributedFileName(stem: parts.stem, ext: parts.ext))
        }
    }

    private func attributedFileName(stem: String, ext: String) -> AttributedString {
        var stemPart = AttributedString(stem)
        stemPart.foregroundColor = baseColor
        var extPart = AttributedString(ext)
        extPart.foregroundColor = theme.statusWarning
        return stemPart + extPart
    }
}
