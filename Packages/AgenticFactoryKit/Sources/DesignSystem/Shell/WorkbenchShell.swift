// ABOUTME: DesignSystem/Shell/WorkbenchShell.swift
// ROLE: Четырёхслотовый контейнер компоновки верстака (левый сайдбар, центр, диалоговая область, правый сайдбар).
// BOUNDARIES: Запрещены кастомные переопределения системных кнопок окна и прямая привязка к бизнес-сторам.
// CONTEXT: Корневой 4-слотовый геометрический каркас окна поверх AppBackgroundPatternView и WorkbenchLayoutState.

package import SwiftUI

private enum WorkbenchShellMetrics {
    static let zeroSpacing: CGFloat = 0
    static let sidebarAnimationDuration: Double = 0.24
    static let sidebarAnimationBounce: Double = 0
}

/// Четырёхслотовый каркас главного верстака `MCP COOP` с верхней панелью `WorkbenchHeaderBar`, адаптивными сайдбарами и нижним слотом диалога.
package struct WorkbenchShell<
    LeadingSidebar: View,
    CenterMain: View,
    CenterBottom: View,
    TrailingSidebar: View
>: View {
    private let layout: WorkbenchLayoutState
    private let leadingSidebar: LeadingSidebar
    private let centerMain: CenterMain
    private let centerBottom: CenterBottom
    private let trailingSidebar: TrailingSidebar

    package init(
        layout: WorkbenchLayoutState,
        @ViewBuilder leadingSidebar: () -> LeadingSidebar,
        @ViewBuilder centerMain: () -> CenterMain,
        @ViewBuilder centerBottom: () -> CenterBottom,
        @ViewBuilder trailingSidebar: () -> TrailingSidebar
    ) {
        self.layout = layout
        self.leadingSidebar = leadingSidebar()
        self.centerMain = centerMain()
        self.centerBottom = centerBottom()
        self.trailingSidebar = trailingSidebar()
    }

    package var body: some View {
        VStack(spacing: WorkbenchShellMetrics.zeroSpacing) {
            WorkbenchHeaderBar(layout: layout)

            HStack(spacing: WorkbenchShellMetrics.zeroSpacing) {
                Group {
                    if layout.isSidebarsSwapped {
                        trailingSidebar
                    } else {
                        leadingSidebar
                    }
                }
                .padding(WorkbenchLayoutMetrics.slotPadding)
                .frame(width: WorkbenchLayoutMetrics.sidebarWidth)
                .frame(maxHeight: .infinity)
                .frame(width: layout.effectiveLeftSidebarWidth, alignment: .trailing)
                .clipped()
                .allowsHitTesting(layout.isLeftSidebarOpen)

                VStack(spacing: WorkbenchShellMetrics.zeroSpacing) {
                    centerMain
                        .padding(WorkbenchLayoutMetrics.slotPadding)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    centerBottom
                        .padding(WorkbenchLayoutMetrics.slotPadding)
                        .frame(maxWidth: .infinity)
                        .frame(height: WorkbenchLayoutMetrics.bottomAreaHeight)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Group {
                    if layout.isSidebarsSwapped {
                        leadingSidebar
                    } else {
                        trailingSidebar
                    }
                }
                .padding(WorkbenchLayoutMetrics.slotPadding)
                .frame(width: WorkbenchLayoutMetrics.sidebarWidth)
                .frame(maxHeight: .infinity)
                .frame(width: layout.effectiveRightSidebarWidth, alignment: .leading)
                .clipped()
                .allowsHitTesting(layout.isRightSidebarOpen)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(
                .spring(
                    duration: WorkbenchShellMetrics.sidebarAnimationDuration,
                    bounce: WorkbenchShellMetrics.sidebarAnimationBounce
                ),
                value: layout.isLeftSidebarOpen
            )
            .animation(
                .spring(
                    duration: WorkbenchShellMetrics.sidebarAnimationDuration,
                    bounce: WorkbenchShellMetrics.sidebarAnimationBounce
                ),
                value: layout.isRightSidebarOpen
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.container, edges: .top)
        .appWindowBackground()
    }
}
