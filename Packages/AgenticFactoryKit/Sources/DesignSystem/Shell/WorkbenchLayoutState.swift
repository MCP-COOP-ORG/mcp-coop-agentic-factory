// ABOUTME: DesignSystem/Shell/WorkbenchLayoutState.swift
// ROLE: Реактивное состояние четырёхслотовой компоновки верстака (сайдбары, своп, метрики и SF Symbols).
// BOUNDARIES: Запрещена зависимость от бизнес-сторов сессий, движка рантайма и хардкод размеров или символов.
// CONTEXT: Состояние раскладки верстака для управления видимостью панелей в WorkbenchShell и WorkbenchToolbarModifier.

package import CoreGraphics
package import Observation

/// Токены геометрических размеров панелей и разделителей верстака.
package enum WorkbenchLayoutMetrics {
    package static let sidebarWidth: CGFloat = 360
    package static let bottomAreaHeight: CGFloat = 300
    // periphery:ignore
    package static let dividerThickness: CGFloat = 1
    package static let slotPadding: CGFloat = 20
    package static let centerVerticalOverlapPadding: CGFloat = -8
}

/// Токены системных SF Symbols для управления сайдбарами и тулбаром верстака.
package enum WorkbenchToolbarSymbols {
    package static let leftSidebarOpen = "rectangle.lefthalf.inset.filled"
    package static let leftSidebarClosed = "sidebar.leading"
    package static let rightSidebarOpen = "rectangle.righthalf.inset.filled"
    package static let rightSidebarClosed = "sidebar.trailing"
    package static let swapSidebars = "arrow.left.arrow.right.square"
    package static let search = "magnifyingglass"
    package static let settings = "gearshape"
}

/// Реактивная модель состояния компоновки четырёх слотов главного верстака.
@Observable
package final class WorkbenchLayoutState {
    package var isLeftSidebarOpen: Bool
    package var isRightSidebarOpen: Bool
    package var isSidebarsSwapped: Bool

    package init(
        isLeftSidebarOpen: Bool = true,
        isRightSidebarOpen: Bool = true,
        isSidebarsSwapped: Bool = false
    ) {
        self.isLeftSidebarOpen = isLeftSidebarOpen
        self.isRightSidebarOpen = isRightSidebarOpen
        self.isSidebarsSwapped = isSidebarsSwapped
    }

    package var leftSidebarSymbol: String {
        isLeftSidebarOpen ? WorkbenchToolbarSymbols.leftSidebarOpen : WorkbenchToolbarSymbols.leftSidebarClosed
    }

    package var rightSidebarSymbol: String {
        isRightSidebarOpen ? WorkbenchToolbarSymbols.rightSidebarOpen : WorkbenchToolbarSymbols.rightSidebarClosed
    }

    package var swapSidebarsSymbol: String {
        WorkbenchToolbarSymbols.swapSidebars
    }

    package var searchSymbol: String {
        WorkbenchToolbarSymbols.search
    }

    package var settingsSymbol: String {
        WorkbenchToolbarSymbols.settings
    }

    package var effectiveLeftSidebarWidth: CGFloat {
        isLeftSidebarOpen ? WorkbenchLayoutMetrics.sidebarWidth : .zero
    }

    package var effectiveRightSidebarWidth: CGFloat {
        isRightSidebarOpen ? WorkbenchLayoutMetrics.sidebarWidth : .zero
    }

    package func toggleLeftSidebar() {
        isLeftSidebarOpen.toggle()
    }

    package func toggleRightSidebar() {
        isRightSidebarOpen.toggle()
    }

    package func swapSidebars() {
        isSidebarsSwapped.toggle()
    }
}
