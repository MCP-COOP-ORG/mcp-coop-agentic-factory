// ABOUTME: FeatureDiagnostics/Shared/DiagnosticsSidebarScaffold.swift
// ROLE: Единый каркас диагностических вкладок (строка фильтров, 2pt-разделитель, баннер ошибок, empty state и скролл-лента).
// BOUNDARIES: Чистый SwiftUI-контейнер; не содержит бизнес-логики или прямых обращений к DiagnosticsStore.
// CONTEXT: Разделяется между DiagnosticsLogsWidget и DiagnosticsArtifactsWidget.

import DesignSystem
import SwiftUI

struct DiagnosticsSidebarScaffold<Header: View, Content: View>: View {
    @Environment(\.theme) private var theme

    let rootAccessibilityID: String
    let errorBannerTitle: String
    let errorMessage: String?
    let errorBannerAccessibilityID: String?
    let onDismissError: () -> Void
    let isEmpty: Bool
    let emptySymbol: String
    let emptyTitle: String
    let emptySubtitle: String
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            header()
            DSDivider(thickness: DSStroke.strong)

            if let errorMessage {
                DSBanner(
                    tone: .danger,
                    leadingSymbol: AppSymbols.statusError,
                    title: errorBannerTitle,
                    message: errorMessage,
                    accessibilityID: errorBannerAccessibilityID,
                    onDismiss: onDismissError
                )
                .padding(.horizontal, DSSpacing.md)
                .padding(.top, DSSpacing.sm)
            }

            if isEmpty {
                DSEmptyState(
                    systemImage: emptySymbol,
                    title: emptyTitle,
                    subtitle: emptySubtitle
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.xs) {
                        content()
                    }
                    .padding(DSSpacing.md)
                }
            }
        }
        .background(theme.surfaceContent)
        .accessibilityIdentifier(rootAccessibilityID)
    }
}
