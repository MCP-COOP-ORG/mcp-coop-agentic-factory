// ABOUTME: DesignSystem/Shell/WorkbenchToolbarButtons.swift
// ROLE: Переиспользуемые кнопки верхней панели инструментов верстака: переключатели сайдбаров, темы, настроек и статуса.
// BOUNDARIES: Кнопки тулбара поверх DSButtonStyle; побочные эффекты передаются через замыкания без прямых мутаций сторов.
// CONTEXT: Формирует верхний тулбар WorkbenchShell с кнопками скрытия панелей, выбора профиля и системных триггеров.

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

/// Верхняя панель окна вровень со стандартными системными кнопками `🔴🟡🟢` (`hiddenTitleBar`) на Liquid Glass подложке.
struct WorkbenchHeaderBar<CenterContent: View, TrailingAccessory: View>: View {
    private let layout: WorkbenchLayoutState
    private let onSearch: () -> Void
    private let onSettings: () -> Void
    private let centerContent: CenterContent
    private let trailingAccessory: TrailingAccessory

    init(
        layout: WorkbenchLayoutState,
        onSearch: @escaping () -> Void = {},
        onSettings: @escaping () -> Void = {},
        @ViewBuilder centerContent: () -> CenterContent,
        @ViewBuilder trailingAccessory: () -> TrailingAccessory
    ) {
        self.layout = layout
        self.onSearch = onSearch
        self.onSettings = onSettings
        self.centerContent = centerContent()
        self.trailingAccessory = trailingAccessory()
    }

    var body: some View {
        HStack(alignment: .center, spacing: .zero) {
            leadingControls
            Spacer(minLength: WorkbenchToolbarMetrics.itemSpacing)
            centerContent
                .frame(maxHeight: .infinity, alignment: .center)
            Spacer(minLength: WorkbenchToolbarMetrics.itemSpacing)
            trailingControls
        }
        .frame(height: WorkbenchToolbarMetrics.headerHeight, alignment: .center)
        .frame(maxWidth: .infinity)
        .background {
            Color.clear
                .contentShape(.rect)
                .onTapGesture(count: 2) {
                    handleHeaderDoubleClick()
                }
        }
        .dsLiquidGlassSurface(in: Rectangle(), hasMatteBacking: true)
    }

    private var leadingControls: some View {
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
    }

    private var trailingControls: some View {
        HStack(alignment: .center, spacing: WorkbenchToolbarMetrics.itemSpacing) {
            trailingAccessory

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
