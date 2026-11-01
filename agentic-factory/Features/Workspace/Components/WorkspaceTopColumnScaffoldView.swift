//
//  WorkspaceTopColumnScaffoldView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Единый переиспользуемый каркас колонки верхней области Workspace с центрированным подзаголовком и вертикальным скроллом
//

import SwiftUI

/// Универсальный каркас колонки верхней секции `WorkspaceTopAreaView`.
/// Устраняет дублирование между левой панелью `Agents` (`.borderless`) и правыми колонками `Pipeline / Harness / Context` (`.surfaceCard`):
/// - центрированный компактный подзаголовок `AppColumnHeaderView` (`.compactSection`, `alignment: .center`);
/// - вертикальный `ScrollView` с адаптивным затуханием краёв `appScrollEdgeFade` при переполнении контента.
struct WorkspaceTopColumnScaffoldView<Content: View>: View {
    /// Визуальное обрамление колонки.
    enum ChromeStyle: Sendable {
        /// Без карточного обрамления и рамки (используется для левой колонки `Agents`).
        case borderless
        /// С карточным фоном `surfaceSidebar` и тонкой рамкой `borderSubtle` (используется для колонок `Pipeline`, `Harness`, `Context`).
        case surfaceCard
    }

    @Environment(\.theme) private var theme
    @State private var scrollFadeState = ScrollEdgeFadeState()

    private let headerTitle: String?
    private let headerSystemImage: String?
    private let headerAccessibilityID: String?
    private let scrollViewAccessibilityID: String
    private let chromeStyle: ChromeStyle
    private let content: Content

    init(
        headerTitle: String? = nil,
        headerSystemImage: String? = nil,
        headerAccessibilityID: String? = nil,
        scrollViewAccessibilityID: String,
        chromeStyle: ChromeStyle,
        @ViewBuilder content: () -> Content
    ) {
        self.headerTitle = headerTitle
        self.headerSystemImage = headerSystemImage
        self.headerAccessibilityID = headerAccessibilityID
        self.scrollViewAccessibilityID = scrollViewAccessibilityID
        self.chromeStyle = chromeStyle
        self.content = content()
    }

    var body: some View {
        switch chromeStyle {
        case .borderless:
            columnInnerStack

        case .surfaceCard:
            AppSurfaceCardView(surfaceColor: theme.surfaceSidebar, expandsVertically: true) {
                columnInnerStack
            }
        }
    }

    private var columnInnerStack: some View {
        let workspaceMetrics = theme.dimensions.workspace
        return VStack(alignment: .leading, spacing: 0) {
            if let headerTitle, let headerAccessibilityID {
                AppColumnHeaderView(
                    title: headerTitle,
                    systemImage: headerSystemImage,
                    style: .compactSection,
                    alignment: .center,
                    titleAccessibilityID: headerAccessibilityID
                )
                .padding(.horizontal, workspaceMetrics.topColumnHeaderHorizontalPadding)
                .padding(.top, workspaceMetrics.topColumnHeaderTopPadding)
                .padding(.bottom, workspaceMetrics.topColumnHeaderBottomPadding)
            }

            ScrollView(.vertical) {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, workspaceMetrics.topColumnContentHorizontalPadding)
                    .padding(.bottom, workspaceMetrics.topColumnContentBottomPadding)
            }
            .scrollIndicators(.automatic)
            .accessibilityIdentifier(scrollViewAccessibilityID)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onScrollGeometryChange(
                for: ScrollEdgeFadeState.self,
                of: { geometry in
                    ScrollEdgeFadeState.calculate(from: geometry)
                },
                action: { _, newState in
                    scrollFadeState = newState
                }
            )
            .appScrollEdgeFade(
                state: scrollFadeState,
                fadeHeight: workspaceMetrics.topColumnScrollFadeHeight
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
