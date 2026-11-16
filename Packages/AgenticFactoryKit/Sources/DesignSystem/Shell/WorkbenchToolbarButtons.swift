// ABOUTME: DesignSystem/Shell/WorkbenchToolbarButtons.swift
// ROLE: Верхняя шапка окна (WorkbenchHeaderBar) и кнопки управления сайдбарами, поиском и настройками на базе ThemePalette.
// BOUNDARIES: Запрещены кастомные фоны кнопок при наведении, системный NSToolbarItem и пустые захардкоженные действия.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, DesignSystem/Shell)

package import SwiftUI

/// Псевдоним канонического реестра `AppAccessibilityIDs.Shell` для обратной совместимости вызовов и тестов.
package typealias WorkbenchToolbarAccessibilityIDs = AppAccessibilityIDs.Shell

private enum WorkbenchToolbarMetrics {
    static let headerHeight: CGFloat = 32
    static let trafficLightsLeadingInset: CGFloat = 78
    static let trailingEdgePadding: CGFloat = 16
    static let buttonSize: CGFloat = 24
    static let itemSpacing: CGFloat = 6
    static let bottomBorderHeight: CGFloat = 1
}

/// Иконка-кнопка верхней панели с hover-переходом по палитре активной темы (`textSecondary -> textPrimary`) без подложки.
package struct WorkbenchToolbarIconButton: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private let systemImage: String
    private let accessibilityID: String
    private let action: () -> Void

    package init(
        systemImage: String,
        accessibilityID: String,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.accessibilityID = accessibilityID
        self.action = action
    }

    package var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .imageScale(.large)
                .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                .frame(
                    width: WorkbenchToolbarMetrics.buttonSize,
                    height: WorkbenchToolbarMetrics.buttonSize
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { isHovered = $0 }
        .accessibilityIdentifier(accessibilityID)
    }
}

/// Верхняя панель окна вровень со стандартными системными кнопками `🔴🟡🟢` (`hiddenTitleBar`) и фоном активной темы.
package struct WorkbenchHeaderBar: View {
    @Environment(\.theme) private var theme

    private let layout: WorkbenchLayoutState
    private let onSearch: () -> Void
    private let onSettings: () -> Void

    package init(
        layout: WorkbenchLayoutState,
        onSearch: @escaping () -> Void = {},
        onSettings: @escaping () -> Void = {}
    ) {
        self.layout = layout
        self.onSearch = onSearch
        self.onSettings = onSettings
    }

    package var body: some View {
        HStack(spacing: .zero) {
            HStack(spacing: WorkbenchToolbarMetrics.itemSpacing) {
                WorkbenchToolbarIconButton(
                    systemImage: layout.leftSidebarSymbol,
                    accessibilityID: AppAccessibilityIDs.Shell.toggleLeftSidebar,
                    action: { layout.toggleLeftSidebar() }
                )

                WorkbenchToolbarIconButton(
                    systemImage: layout.swapSidebarsSymbol,
                    accessibilityID: AppAccessibilityIDs.Shell.swapSidebarsLeading,
                    action: { layout.swapSidebars() }
                )

                WorkbenchToolbarIconButton(
                    systemImage: layout.searchSymbol,
                    accessibilityID: AppAccessibilityIDs.Shell.search,
                    action: onSearch
                )
            }
            .padding(.leading, WorkbenchToolbarMetrics.trafficLightsLeadingInset)

            Spacer(minLength: .zero)

            HStack(spacing: WorkbenchToolbarMetrics.itemSpacing) {
                WorkbenchToolbarIconButton(
                    systemImage: layout.settingsSymbol,
                    accessibilityID: AppAccessibilityIDs.Shell.settings,
                    action: onSettings
                )

                WorkbenchToolbarIconButton(
                    systemImage: layout.swapSidebarsSymbol,
                    accessibilityID: AppAccessibilityIDs.Shell.swapSidebarsTrailing,
                    action: { layout.swapSidebars() }
                )

                WorkbenchToolbarIconButton(
                    systemImage: layout.rightSidebarSymbol,
                    accessibilityID: AppAccessibilityIDs.Shell.toggleRightSidebar,
                    action: { layout.toggleRightSidebar() }
                )
            }
            .padding(.trailing, WorkbenchToolbarMetrics.trailingEdgePadding)
        }
        .frame(height: WorkbenchToolbarMetrics.headerHeight)
        .frame(maxWidth: .infinity)
        .background(theme.surfaceContent)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.borderSubtle)
                .frame(height: WorkbenchToolbarMetrics.bottomBorderHeight)
        }
    }
}
