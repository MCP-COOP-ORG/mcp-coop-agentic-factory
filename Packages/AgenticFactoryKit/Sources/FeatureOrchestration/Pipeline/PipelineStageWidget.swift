// ABOUTME: FeatureOrchestration/Pipeline/PipelineStageWidget.swift
// ROLE: Корневой 5-ленточный хост интерактивной карты-пульта Pipeline (Management + 3 департамента субагентов + Models).
// BOUNDARIES: Чистый SwiftUI-композитор дочерних представлений без прямой бизнес-логики и импортов Engine*.
// CONTEXT: Точка сборки вкладки Pipeline в модуле FeatureOrchestration пакета AgenticFactoryKit.

package import SwiftUI
import DesignSystem
import PresentationState

/// Фиксированный 5-ленточный пульт управления оркестратором, субагентами и когнитивными слотами.
package struct PipelineStageWidget: View {
    package init() {}

    package var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                PipelineMainOrchestratorCardView()
                PipelineSubagentsGridView()
                PipelineCognitiveModelsRowView()
            }
            .padding(DSSpacing.md)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.deckRoot)
    }
}

#Preview("Pipeline Mission Control — Light & Dark") {
    let lightContainer = WorkbenchStateContainer.previewMock()
    let darkContainer = WorkbenchStateContainer.previewMock()

    HStack(spacing: DSSpacing.lg) {
        PipelineStageWidget()
            .environment(lightContainer.orchestration)
            .environment(lightContainer.settings)
            .environment(lightContainer.modalRouter)
            .appAppearanceEnvironment(palette: .light, locale: Locale(identifier: "en"))
            .frame(width: 620, height: 540)

        PipelineStageWidget()
            .environment(darkContainer.orchestration)
            .environment(darkContainer.settings)
            .environment(darkContainer.modalRouter)
            .appAppearanceEnvironment(palette: .warmGraphite, locale: Locale(identifier: "en"))
            .frame(width: 620, height: 540)
    }
    .padding(DSSpacing.lg)
}
