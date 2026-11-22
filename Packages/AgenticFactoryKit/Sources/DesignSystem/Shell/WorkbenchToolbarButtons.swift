// ABOUTME: DesignSystem/Shell/WorkbenchToolbarButtons.swift
// ROLE: Верхняя шапка окна (WorkbenchHeaderBar) и кнопки управления сайдбарами, поиском и настройками на базе ThemePalette.
// BOUNDARIES: Запрещены кастомные фоны кнопок при наведении, системный NSToolbarItem и пустые захардкоженные действия.
// CONTEXT: Модуль DesignSystem (Shell) пакета AgenticFactoryKit.

package import SwiftUI
internal import AppKit

/// Псевдоним канонического реестра `AppAccessibilityIDs.Shell` для обратной совместимости вызовов и тестов.
package typealias WorkbenchToolbarAccessibilityIDs = AppAccessibilityIDs.Shell

private enum WorkbenchToolbarMetrics {
    static let headerHeight: CGFloat = 38
    static let trafficLightsLeadingInset: CGFloat = 78
    static let trailingEdgePadding: CGFloat = 16
    static let itemSpacing: CGFloat = 8
    static let doubleClickActionDefaultsKey = "AppleActionOnDoubleClick"
    static let doubleClickMinimizeAction = "Minimize"
    static let doubleClickNoneAction = "None"
}

/// Иконка-кнопка верхней панели на едином стиле `DSButtonStyle` (`.bare`, `.neutral`, `.m`).
struct WorkbenchToolbarIconButton: View {
    private let systemImage: String
    private let isActive: Bool
    private let tooltip: String
    private let accessibilityID: String
    private let action: () -> Void

    init(
        systemImage: String,
        isActive: Bool = false,
        tooltip: String = "",
        accessibilityID: String,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.isActive = isActive
        self.tooltip = tooltip
        self.accessibilityID = accessibilityID
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            DSButtonLabel(leadingSymbol: systemImage)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(isActive: isActive, tooltip: tooltip)
        )))
        .frame(minHeight: DSControlMetrics.compactHeight, alignment: .center)
        .accessibilityIdentifier(accessibilityID)
    }
}

/// Верхняя панель окна вровень со стандартными системными кнопками `🔴🟡🟢` (`hiddenTitleBar`) и фоном активной темы.
struct WorkbenchHeaderBar<CenterContent: View>: View {
    @Environment(\.theme) private var theme

    private let layout: WorkbenchLayoutState
    private let onSearch: () -> Void
    private let onSettings: () -> Void
    private let centerContent: CenterContent

    init(
        layout: WorkbenchLayoutState,
        onSearch: @escaping () -> Void = {},
        onSettings: @escaping () -> Void = {},
        @ViewBuilder centerContent: () -> CenterContent
    ) {
        self.layout = layout
        self.onSearch = onSearch
        self.onSettings = onSettings
        self.centerContent = centerContent()
    }

    var body: some View {
        HStack(alignment: .center, spacing: .zero) {
            HStack(alignment: .center, spacing: WorkbenchToolbarMetrics.itemSpacing) {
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
            .frame(maxHeight: .infinity, alignment: .center)

            Spacer(minLength: WorkbenchToolbarMetrics.itemSpacing)

            centerContent
                .frame(maxHeight: .infinity, alignment: .center)

            Spacer(minLength: WorkbenchToolbarMetrics.itemSpacing)

            HStack(alignment: .center, spacing: WorkbenchToolbarMetrics.itemSpacing) {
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
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: WorkbenchToolbarMetrics.headerHeight, alignment: .center)
        .frame(maxWidth: .infinity)
        .background {
            theme.surfaceContent
                .contentShape(.rect)
                .onTapGesture(count: 2) {
                    handleHeaderDoubleClick()
                }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.borderStrong)
                .frame(height: DSStroke.strong)
        }
    }

    private func handleHeaderDoubleClick() {
        let action = UserDefaults.standard.string(forKey: WorkbenchToolbarMetrics.doubleClickActionDefaultsKey)
        switch action {
        case WorkbenchToolbarMetrics.doubleClickMinimizeAction:
            NSApp.keyWindow?.miniaturize(nil)
        case WorkbenchToolbarMetrics.doubleClickNoneAction:
            break
        default:
            NSApp.keyWindow?.performZoom(nil)
        }
    }
}
