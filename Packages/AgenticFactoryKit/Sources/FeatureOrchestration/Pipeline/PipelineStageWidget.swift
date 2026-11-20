// ABOUTME: FeatureOrchestration/Pipeline/PipelineStageWidget.swift
// ROLE: Корневой трёхуровневый хост интерактивной карты-пульта Pipeline ([MA] + сетка субагентов + когнитивные модули).
// BOUNDARIES: Чистый SwiftUI-композитор дочерних представлений без прямой бизнес-логики и импортов Engine*.
// CONTEXT: Точка сборки вкладки Pipeline в модуле FeatureOrchestration пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

/// Фиксированный трёхуровневый пульт управления оркестратором, субагентами и когнитивными слотами.
package struct PipelineStageWidget: View {
    package init() {}

    package var body: some View {
        VStack(spacing: DSSpacing.sm) {
            PipelineMainOrchestratorCardView()
                .padding(.horizontal, DSSpacing.md)
                .padding(.top, DSSpacing.md)

            PipelineSubagentsGridView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            PipelineCognitiveModelsRowView()
                .padding(.horizontal, DSSpacing.md)
                .padding(.bottom, DSSpacing.md)
        }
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
