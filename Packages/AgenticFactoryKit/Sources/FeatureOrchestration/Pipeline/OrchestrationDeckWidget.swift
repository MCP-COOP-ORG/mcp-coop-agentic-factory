// ABOUTME: FeatureOrchestration/Pipeline/OrchestrationDeckWidget.swift
// ROLE: Маршрутизатор вкладок оркестрации центральной панели (.pipeline, .harness, .context, .telemetry) с выводом баннеров ошибок.
// BOUNDARIES: Чистый SwiftUI-маршрутизатор без переключения чатов субагентов и без импортов Engine*.
// CONTEXT: Связывает OrchestrationStore с автономными виджетами FeatureOrchestration, сохраняя прозрачный фон для Pipeline.

package import DesignSystem
package import Domain
package import SwiftUI
import PresentationState

/// Типизированное действие быстрого перехода из `Pipeline` в `Harness` с выбором указанного агента.
package struct OpenAgentHarnessAction {
    private let handler: (AgentActorTag) -> Void

    package init(handler: @escaping (AgentActorTag) -> Void) {
        self.handler = handler
    }

    package func callAsFunction(_ actorTag: AgentActorTag) {
        handler(actorTag)
    }
}

package extension EnvironmentValues {
    /// Действие быстрого перехода из `Pipeline` в `Harness` с выбором указанного агента.
    @Entry var openAgentHarness: OpenAgentHarnessAction?
}

/// Routes the active orchestration tab to its independent widget and surfaces store-level errors.
package struct OrchestrationDeckWidget: View {
    private let activeTab: WorkbenchCenterMainTab

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    package init(activeTab: WorkbenchCenterMainTab) {
        self.activeTab = activeTab
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        VStack(spacing: 0) {
            if let errorMessage = orchestrationStore.lastErrorMessage {
                DSBanner(
                    tone: .danger,
                    leadingSymbol: AppSymbols.statusError,
                    title: AppStrings.Orchestration.errorTitle(manager: languageManager),
                    message: errorMessage,
                    accessibilityID: AppAccessibilityIDs.Orchestration.errorBanner,
                    onDismiss: {
                        orchestrationStore.dismissError()
                    }
                )
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.md)
            }

            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.deckRoot)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .chat:
            EmptyView()
        case .pipeline:
            PipelineStageWidget()
        case .harness:
            HarnessAndMCPWidget()
        case .context:
            ContextGraphWidget()
        case .telemetry:
            TelemetryDashboardWidget()
        }
    }
}

#Preview("Orchestration Tabs") {
    let orchestrationStore = OrchestrationStore.previewMock()
    let settingsStore = SettingsStore.previewMock()
    let modalRouter = ModalRouter.previewMock()

    TabView {
        Tab("Pipeline", systemImage: WorkbenchCenterMainTab.pipeline.systemImage) {
            OrchestrationDeckWidget(activeTab: .pipeline)
        }
        Tab("Harness", systemImage: WorkbenchCenterMainTab.harness.systemImage) {
            OrchestrationDeckWidget(activeTab: .harness)
        }
        Tab("Context", systemImage: WorkbenchCenterMainTab.context.systemImage) {
            OrchestrationDeckWidget(activeTab: .context)
        }
        Tab("Telemetry", systemImage: WorkbenchCenterMainTab.telemetry.systemImage) {
            OrchestrationDeckWidget(activeTab: .telemetry)
        }
    }
    .frame(width: 780, height: 560)
    .environment(orchestrationStore)
    .environment(settingsStore)
    .environment(modalRouter)
    .environment(LanguageManager.shared)
    .appAppearanceEnvironment(palette: .light, locale: .current)
}
