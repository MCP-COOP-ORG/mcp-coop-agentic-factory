// ABOUTME: FeatureDiagnostics/Shared/DiagnosticsSidebarScaffold.swift
// ROLE: Единый каркас диагностических вкладок (компактная шапка, баннер, скролл-лента) и общая секция меню акторов DiagnosticsActorFilterMenuSection.
// BOUNDARIES: Чистый SwiftUI-контейнер; без внешних отступов поверх TabbedCardContainer и без прямых обращений к DiagnosticsStore.
// CONTEXT: Разделяется между DiagnosticsLogsWidget и DiagnosticsArtifactsWidget в правом сайдбаре.

import DesignSystem
import Domain
import SwiftUI

/// Общая секция выбора актора для выпадающих меню вкладок `FeatureDiagnostics` (`DRY` для Logs и Artifacts).
struct DiagnosticsActorFilterMenuSection: View {
    @Binding var selectedActor: AgentActorTag?
    let availableActors: [AgentActorTag]
    let languageManager: LanguageManager
    var itemAccessibilityID: ((AgentActorTag) -> String)?

    var body: some View {
        DSMenuOptionButton(
            title: AppStrings.Diagnostics.allTitle(manager: languageManager),
            isSelected: selectedActor == nil
        ) {
            selectedActor = nil
        }

        if !availableActors.isEmpty {
            Divider()

            ForEach(availableActors) { actor in
                DSMenuOptionButton(
                    title: "\(AppStrings.actorBadge(actor)) \(AppStrings.actorRoleTitle(actor, manager: languageManager))",
                    isSelected: selectedActor == actor,
                    accessibilityID: itemAccessibilityID?(actor)
                ) {
                    selectedActor = actor
                }
            }
        }
    }
}

struct DiagnosticsSidebarScaffold<Header: View, Content: View>: View {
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
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            header()

            if let errorMessage {
                DSBanner(
                    tone: .danger,
                    leadingSymbol: AppSymbols.statusError,
                    title: errorBannerTitle,
                    message: errorMessage,
                    accessibilityID: errorBannerAccessibilityID,
                    onDismiss: onDismissError
                )
            }

            if isEmpty {
                DSEmptyState(
                    systemImage: emptySymbol,
                    title: emptyTitle,
                    subtitle: emptySubtitle
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.xs) {
                        content()
                    }
                    .padding(.trailing, DSSpacing.xxs)
                }
                .scrollBounceBehavior(.basedOnSize)
                .clipShape(Rectangle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(rootAccessibilityID)
    }
}
