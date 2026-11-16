// ABOUTME: DesignSystem/Shell/WorkbenchToolbarButtons.swift
// ROLE: Инкапсулированная верхняя шапка окна (WorkbenchHeaderBar) и кнопки управления сайдбарами вровень с системными тремя точками.
// BOUNDARIES: Запрещены кастомные фоны кнопок при наведении и использование системного NSToolbarItem.
// CONTEXT: Верхняя панель управления сайдбарами в WorkbenchShell поверх WorkbenchLayoutState и ThemePalette.

package import SwiftUI

/// Стабильные accessibility-идентификаторы кнопок верхней панели верстака.
package enum WorkbenchToolbarAccessibilityIDs {
    package static let toggleLeftSidebar = "af.shell.toggleLeftSidebar"
    package static let swapSidebarsLeading = "af.shell.swapSidebarsLeading"
    package static let search = "af.shell.search"
    package static let settings = "af.shell.settings"
    package static let swapSidebarsTrailing = "af.shell.swapSidebarsTrailing"
    package static let toggleRightSidebar = "af.shell.toggleRightSidebar"
}

private enum WorkbenchToolbarMetrics {
    static let headerHeight: CGFloat = 32
    static let trafficLightsLeadingInset: CGFloat = 78
    static let trailingEdgePadding: CGFloat = 16
    static let buttonSize: CGFloat = 24
    static let itemSpacing: CGFloat = 6
    static let bottomBorderHeight: CGFloat = 1
}

/// Иконка-кнопка верхней панели с нативным hover-состоянием (`.secondary` -> `.primary`) без фоновой подложки.
package struct WorkbenchToolbarIconButton: View {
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
                .foregroundStyle(isHovered ? .primary : .secondary)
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

    package init(layout: WorkbenchLayoutState) {
        self.layout = layout
    }

    package var body: some View {
        HStack(spacing: .zero) {
            HStack(spacing: WorkbenchToolbarMetrics.itemSpacing) {
                WorkbenchToolbarIconButton(
                    systemImage: layout.leftSidebarSymbol,
                    accessibilityID: WorkbenchToolbarAccessibilityIDs.toggleLeftSidebar,
                    action: { layout.toggleLeftSidebar() }
                )

                WorkbenchToolbarIconButton(
                    systemImage: layout.swapSidebarsSymbol,
                    accessibilityID: WorkbenchToolbarAccessibilityIDs.swapSidebarsLeading,
                    action: { layout.swapSidebars() }
                )

                WorkbenchToolbarIconButton(
                    systemImage: layout.searchSymbol,
                    accessibilityID: WorkbenchToolbarAccessibilityIDs.search,
                    action: {}
                )
            }
            .padding(.leading, WorkbenchToolbarMetrics.trafficLightsLeadingInset)

            Spacer(minLength: .zero)

            HStack(spacing: WorkbenchToolbarMetrics.itemSpacing) {
                WorkbenchToolbarIconButton(
                    systemImage: layout.settingsSymbol,
                    accessibilityID: WorkbenchToolbarAccessibilityIDs.settings,
                    action: {}
                )

                WorkbenchToolbarIconButton(
                    systemImage: layout.swapSidebarsSymbol,
                    accessibilityID: WorkbenchToolbarAccessibilityIDs.swapSidebarsTrailing,
                    action: { layout.swapSidebars() }
                )

                WorkbenchToolbarIconButton(
                    systemImage: layout.rightSidebarSymbol,
                    accessibilityID: WorkbenchToolbarAccessibilityIDs.toggleRightSidebar,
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
