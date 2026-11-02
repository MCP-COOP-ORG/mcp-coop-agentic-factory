//
//  WorkspaceTopColumnScaffoldView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Единый переиспользуемый безрамочный каркас колонки верхней области Workspace с центрированным подзаголовком и вертикальным скроллом (SOLID / DRY / KISS)
//

import SwiftUI

/// Универсальный безрамочный каркас колонки верхней секции `WorkspaceTopAreaView`.
/// Обеспечивает 100% идентичный визуальный стиль и геометрию вертикального скролла как для левой панели `Agents`, так и для всех правых колонок `Pipeline / Harness / Context`:
/// - центрированный компактный подзаголовок `AppColumnHeaderView` (`.compactSection`, `alignment: .center`);
/// - вертикальный `ScrollView` с адаптивным затуханием краёв `appScrollEdgeFade` при переполнении контента.
struct WorkspaceTopColumnScaffoldView<Content: View>: View {
    @Environment(\.theme) private var theme
    @State private var scrollFadeState = ScrollEdgeFadeState()

    private let headerTitle: String?
    private let headerSystemImage: String?
    private let headerCount: Int?
    private let headerAccessibilityID: String?
    private let scrollViewAccessibilityID: String
    private let content: Content

    init(
        headerTitle: String? = nil,
        headerSystemImage: String? = nil,
        headerCount: Int? = nil,
        headerAccessibilityID: String? = nil,
        scrollViewAccessibilityID: String,
        @ViewBuilder content: () -> Content
    ) {
        self.headerTitle = headerTitle
        self.headerSystemImage = headerSystemImage
        self.headerCount = headerCount
        self.headerAccessibilityID = headerAccessibilityID
        self.scrollViewAccessibilityID = scrollViewAccessibilityID
        self.content = content()
    }

    var body: some View {
        let dimensions = theme.dimensions
        let workspaceMetrics = dimensions.workspace
        VStack(alignment: .leading, spacing: .zero) {
            if let headerTitle, let headerAccessibilityID {
                AppColumnHeaderView(
                    title: headerTitle,
                    systemImage: headerSystemImage,
                    style: .compactSection,
                    alignment: .center,
                    count: headerCount,
                    titleAccessibilityID: headerAccessibilityID
                )
                .frame(height: workspaceMetrics.topColumnHeaderContentHeight)
                .padding(.horizontal, workspaceMetrics.topColumnHeaderHorizontalPadding)
                .padding(.top, workspaceMetrics.topColumnHeaderTopPadding)
                .padding(.bottom, workspaceMetrics.topColumnHeaderBottomPadding)
            }

            ScrollView(.vertical) {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, workspaceMetrics.topColumnContentHorizontalPadding)
                    .padding(
                        .trailing,
                        workspaceMetrics.topColumnContentHorizontalPadding
                            + workspaceMetrics.topColumnScrollIndicatorWidth
                    )
                    .padding(.bottom, workspaceMetrics.topColumnContentBottomPadding)
            }
            .scrollIndicators(.automatic)
            .accessibilityIdentifier(scrollViewAccessibilityID)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .appScrollEdgeFadeTracking(
                state: $scrollFadeState,
                fadeHeight: workspaceMetrics.topColumnScrollFadeHeight,
                threshold: dimensions.common.layoutSubpixelThreshold
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
