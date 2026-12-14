// ABOUTME: DesignSystem/Shell/WorkbenchShell.swift
// ROLE: Корневой 4-слотовый каркас верстака (шапка, левый сайдбар, центральная зона, нижний док, правый инспектор).
// BOUNDARIES: Чистый композиционный View без прямого обращения к Engine*; принимает вью-слоты через замыкания.
// CONTEXT: Предоставляет адаптивную сетку рабочего пространства, координирующую боковые панели, центральный экран и тулбар.

package import SwiftUI

private enum WorkbenchShellMetrics {
    static let zeroSpacing: CGFloat = 0
    static let sidebarAnimationDuration: Double = 0.24
    static let sidebarAnimationBounce: Double = 0
}

/// Четырёхслотовый каркас главного верстака `MCP COOP` с верхней панелью `WorkbenchHeaderBar`, адаптивными сайдбарами и
/// нижним слотом диалога.
package struct WorkbenchShell<
    HeaderCenter: View,
    HeaderTrailingAccessory: View,
    LeadingSidebar: View,
    CenterMain: View,
    CenterBottom: View,
    TrailingSidebar: View
>: View {
    private let layout: WorkbenchLayoutState
    private let onSearch: () -> Void
    private let onSettings: () -> Void
    private let headerCenter: HeaderCenter
    private let headerTrailingAccessory: HeaderTrailingAccessory
    private let leadingSidebar: LeadingSidebar
    private let centerMain: CenterMain
    private let centerBottom: CenterBottom
    private let trailingSidebar: TrailingSidebar

    package init(
        layout: WorkbenchLayoutState,
        onSearch: @escaping () -> Void = {},
        onSettings: @escaping () -> Void = {},
        @ViewBuilder headerCenter: () -> HeaderCenter,
        @ViewBuilder headerTrailingAccessory: () -> HeaderTrailingAccessory,
        @ViewBuilder leadingSidebar: () -> LeadingSidebar,
        @ViewBuilder centerMain: () -> CenterMain,
        @ViewBuilder centerBottom: () -> CenterBottom,
        @ViewBuilder trailingSidebar: () -> TrailingSidebar
    ) {
        self.layout = layout
        self.onSearch = onSearch
        self.onSettings = onSettings
        self.headerCenter = headerCenter()
        self.headerTrailingAccessory = headerTrailingAccessory()
        self.leadingSidebar = leadingSidebar()
        self.centerMain = centerMain()
        self.centerBottom = centerBottom()
        self.trailingSidebar = trailingSidebar()
    }

    package var body: some View {
        VStack(spacing: WorkbenchShellMetrics.zeroSpacing) {
            WorkbenchHeaderBar(
                layout: layout,
                onSearch: onSearch,
                onSettings: onSettings,
                centerContent: { headerCenter },
                trailingAccessory: { headerTrailingAccessory }
            )

            HStack(spacing: WorkbenchShellMetrics.zeroSpacing) {
                leadingSidebarSlot
                centerColumnSlot
                trailingSidebarSlot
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
        .preventWindowAutoFocus()
        .appWindowBackground()
    }

    private var leadingSidebarSlot: some View {
        Group {
            if layout.isSidebarsSwapped {
                trailingSidebar
            } else {
                leadingSidebar
            }
        }
        .padding([.top, .bottom, .leading], WorkbenchLayoutMetrics.slotPadding)
        .frame(width: WorkbenchLayoutMetrics.sidebarWidth)
        .frame(maxHeight: .infinity)
        .frame(width: layout.effectiveLeftSidebarWidth, alignment: .trailing)
        .clipped()
        .allowsHitTesting(layout.isLeftSidebarOpen)
    }

    private var centerColumnSlot: some View {
        VStack(spacing: WorkbenchShellMetrics.zeroSpacing) {
            centerMain
                .padding([.top, .leading, .trailing], WorkbenchLayoutMetrics.slotPadding)
                .padding(.bottom, WorkbenchLayoutMetrics.centerVerticalOverlapPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            centerBottom
                .padding([.bottom, .leading, .trailing], WorkbenchLayoutMetrics.slotPadding)
                .padding(.top, WorkbenchLayoutMetrics.centerVerticalOverlapPadding)
                .frame(maxWidth: .infinity)
                .frame(height: WorkbenchLayoutMetrics.bottomAreaHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var trailingSidebarSlot: some View {
        Group {
            if layout.isSidebarsSwapped {
                leadingSidebar
            } else {
                trailingSidebar
            }
        }
        .padding([.top, .bottom, .trailing], WorkbenchLayoutMetrics.slotPadding)
        .frame(width: WorkbenchLayoutMetrics.sidebarWidth)
        .frame(maxHeight: .infinity)
        .frame(width: layout.effectiveRightSidebarWidth, alignment: .leading)
        .clipped()
        .allowsHitTesting(layout.isRightSidebarOpen)
    }
}

package extension WorkbenchShell where HeaderTrailingAccessory == EmptyView {
    init(
        layout: WorkbenchLayoutState,
        onSearch: @escaping () -> Void = {},
        onSettings: @escaping () -> Void = {},
        @ViewBuilder headerCenter: () -> HeaderCenter,
        @ViewBuilder leadingSidebar: () -> LeadingSidebar,
        @ViewBuilder centerMain: () -> CenterMain,
        @ViewBuilder centerBottom: () -> CenterBottom,
        @ViewBuilder trailingSidebar: () -> TrailingSidebar
    ) {
        self.init(
            layout: layout,
            onSearch: onSearch,
            onSettings: onSettings,
            headerCenter: headerCenter,
            headerTrailingAccessory: { EmptyView() },
            leadingSidebar: leadingSidebar,
            centerMain: centerMain,
            centerBottom: centerBottom,
            trailingSidebar: trailingSidebar
        )
    }
}
