// ABOUTME: DesignSystem/Primitives/DSIconFilterBar.swift
// ROLE: Плоский ряд .chromeless-иконок быстрой фильтрации с опциональным выбором Binding<ID?> и цветами ThemePalette.
// BOUNDARIES: Принимает только POD-параметры; запрещены доменные модели, PresentationState и локальные магические числа.
// CONTEXT: Базовый примитив DesignSystem для верхних панелей фильтрации вкладок правого сайдбара.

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

    package var body: some View {
        HStack(spacing: DSSpacing.xxs) {
            filterButton(
                systemImage: allSystemImage,
                tooltip: allTooltip,
                tone: nil,
                usesPaletteCutout: false,
                isSelected: selection == nil,
                isHovered: isAllHovered,
                accessibilityID: allAccessibilityID,
                onHoverChanged: { isAllHovered = $0 },
                action: { selection = nil }
            )

            ForEach(items) { item in
                let isSelected = selection == item.id
                filterButton(
                    systemImage: item.systemImage,
                    tooltip: item.tooltip,
                    tone: item.tone,
                    usesPaletteCutout: item.usesPaletteCutout,
                    isSelected: isSelected,
                    isHovered: hoveredID == item.id,
                    accessibilityID: item.accessibilityID,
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
        systemImage: String,
        tooltip: String,
        tone: DSTone?,
        usesPaletteCutout: Bool,
        isSelected: Bool,
        isHovered: Bool,
        accessibilityID: String?,
        onHoverChanged: @escaping (Bool) -> Void,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(DSAnimation.micro) {
                action()
            }
        } label: {
            filterIcon(
                systemImage: systemImage,
                tone: tone,
                usesPaletteCutout: usesPaletteCutout,
                isSelected: isSelected,
                isHovered: isHovered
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
        .optionalHelp(tooltip)
        .optionalAccessibilityIdentifier(accessibilityID)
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
        let baseColor = theme.foregroundColor(for: tone)
        return (isSelected || isHovered) ? baseColor : baseColor.opacity(DSOpacity.inactiveIcon)
    }
}
