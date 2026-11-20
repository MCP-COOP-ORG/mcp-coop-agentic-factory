// ABOUTME: FeaturesTests/WorkbenchAndFeatureWidgetsSmokeTests.swift
// ROLE: Дымовые тесты сборки всех 7 виджетов-фич (включая 3-уровневый PipelineStageWidget для 4 и 40 субагентов), модальных окон и WorkbenchRootView.
// BOUNDARIES: Проверяет инициализацию и композицию UI-слоя поверх previewMock и изолированного AppEnvironmentContainer.
// CONTEXT: Верифицирует безрегрессионный рендеринг виджетов в Light и Dark темах без запуска реального рантайма.

@testable import AppComposition
import AppKit
import DesignSystem
import Domain
import FeatureChat
import FeatureDiagnostics
import FeatureOrchestration
import FeatureProjects
import FeatureSettings
import FeatureSourceControl
import FeatureTerminal
import Foundation
import PresentationState
import SwiftUI
import Testing

@Suite("Workbench and Feature Widgets Smoke Tests")
@MainActor
struct WorkbenchAndFeatureWidgetsSmokeTests {
    @Test("All 7 feature widgets and 6 modal widgets initialize cleanly against previewMock stores")
    func allFeatureWidgetsAndModalsInitialize() {
        let state = WorkbenchStateContainer.previewMock()
        let sessionID = UUID()

        let projectsWidget = ProjectsCatalogWidget(activeTab: .projects)
        let conversationsWidget = ProjectsCatalogWidget(activeTab: .conversations)
        let chatWidget = ChatTimelineWidget()
        let composerWidget = PromptComposerWidget(
            onPermissionModeSelected: { mode in
                state.promptComposer.localPermissionMode = mode
            }
        ) {
            WorkspaceCheckoutSelectorWidget()
        }
        let plainComposerWidget = PromptComposerWidget()
        let orchestrationPipeline = OrchestrationDeckWidget(activeTab: .pipeline)
        let orchestrationHarness = OrchestrationDeckWidget(activeTab: .harness)
        let orchestrationContext = OrchestrationDeckWidget(activeTab: .context)
        let orchestrationTelemetry = OrchestrationDeckWidget(activeTab: .telemetry)
        let pipelineStage = PipelineStageWidget()
        let harnessAndMCP = HarnessAndMCPWidget()
        let contextGraph = ContextGraphWidget()
        let telemetryDashboard = TelemetryDashboardWidget()
        let terminalWidget = WorkspaceTerminalWidget()
        let changesWidget = SourceControlChangesWidget()
        let checkoutSelector = WorkspaceCheckoutSelectorWidget()
        let logsWidget = DiagnosticsLogsWidget()
        let artifactsWidget = DiagnosticsArtifactsWidget()

        let settingsModal = SettingsModalWidget()
        let projectSettingsModal = ProjectSettingsModalWidget(
            project: ProjectsCatalogSnapshot.previewSample.projects[0]
        )
        let modelEditorModal = ModelEditorModalWidget(existingModel: nil)
        let mcpEditorModal = MCPConnectorEditorModalWidget(existingServer: nil)
        let diffViewerModal = MultiFileDiffViewerModalWidget(sessionID: sessionID, initialFilePath: nil)
        let shadowDryRunModal = ShadowDryRunReviewModalWidget(sessionID: sessionID)
        let browserTakeoverModal = BrowserTakeoverModalWidget(sessionID: sessionID)

        renderInHost(projectsWidget, state: state)
        renderInHost(conversationsWidget, state: state)
        renderInHost(chatWidget, state: state)
        renderInHost(composerWidget, state: state)
        renderInHost(plainComposerWidget, state: state)
        renderInHost(orchestrationPipeline, state: state)
        renderInHost(orchestrationHarness, state: state)
        renderInHost(orchestrationContext, state: state)
        renderInHost(orchestrationTelemetry, state: state)
        renderInHost(pipelineStage, state: state)
        renderInHost(harnessAndMCP, state: state)
        renderInHost(contextGraph, state: state)
        renderInHost(telemetryDashboard, state: state)
        renderInHost(terminalWidget, state: state)
        renderInHost(changesWidget, state: state)
        renderInHost(checkoutSelector, state: state)
        renderInHost(logsWidget, state: state)
        renderInHost(artifactsWidget, state: state)
        renderInHost(settingsModal, state: state)
        renderInHost(projectSettingsModal, state: state)
        renderInHost(modelEditorModal, state: state)
        renderInHost(mcpEditorModal, state: state)
        renderInHost(diffViewerModal, state: state)
        renderInHost(shadowDryRunModal, state: state)
        renderInHost(browserTakeoverModal, state: state)

        #expect(state.promptComposer.localPermissionMode == .defaultValue)
    }

    @Test("WorkbenchRootView mounts cleanly with an isolated AppEnvironmentContainer")
    func workbenchRootViewMountsWithIsolatedContainer() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-features-smoke-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let suiteName = "af.features.smoke.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let container = AppEnvironmentContainer(
            profileRootURL: tempRoot,
            userDefaults: defaults,
            environmentOverride: [CompositionEnvironmentTokens.disableKeychain: "1"]
        )

        let rootView = WorkbenchRootView(container: container)
        renderInHost(rootView, state: WorkbenchStateContainer.previewMock())

        #expect(!container.isBootstrapped)
        #expect(AppAccessibilityIDs.Shell.workbenchRoot == "af.shell.workbenchRoot")
    }

    @Test("Reactive store projections for FeatureProjects, FeatureOrchestration, and FeatureDiagnostics remain consistent")
    func reactiveStoreProjectionsForWidgets() {
        let state = WorkbenchStateContainer.previewMock()

        let sortedProjects = state.projects.sortedProjects(matching: "")
        #expect(!sortedProjects.isEmpty)

        let sortedMCP = state.orchestration.sortedMCPSnapshots
        let titles = sortedMCP.map(\.serverTitle)
        let expectedTitles = titles.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        #expect(titles == expectedTitles)

        state.diagnostics.selectedLevelFilter = .error
        #expect(state.diagnostics.filteredLogs.allSatisfy { $0.level == .error })
    }

    @Test("PipelineStageWidget renders cleanly with 4 and 40 subagents in Light and Dark themes")
    func pipelineStageWidgetScalesInLightAndDarkThemes() {
        let stateFour = WorkbenchStateContainer.previewMock()
        #expect(stateFour.orchestration.orderedSubagentEntries.count == 4)
        renderInHost(PipelineStageWidget(), state: stateFour, palette: .light)
        renderInHost(PipelineStageWidget(), state: stateFour, palette: .warmGraphite)

        var fortyStates: [AgentActorTag: SubagentLifecycleState] = [:]
        var fortyRoleSpecs: [AgentActorTag: SystemHarnessAgentRoleSpec] = [:]
        for index in 1...40 {
            let tag = AgentActorTag.subAgent(index: index)
            fortyStates[tag] = (index % 5 == 0) ? .working : .sleeping
            fortyRoleSpecs[tag] = SystemHarnessAgentRoleSpec.defaultFallbackSpec(for: tag)
        }
        let fortySnapshot = OrchestrationSnapshot(
            subagentLifecycleStates: fortyStates,
            roleSpecsByTag: fortyRoleSpecs
        )
        let stateForty = WorkbenchStateContainer.previewMock()
        stateForty.orchestration.applyOrchestrationSnapshot(fortySnapshot)
        #expect(stateForty.orchestration.orderedSubagentEntries.count == 40)

        renderInHost(PipelineStageWidget(), state: stateForty, palette: .light)
        renderInHost(PipelineStageWidget(), state: stateForty, palette: .warmGraphite)
    }

    @Test("ContextGraphWidget рендерит empty state и заполненный граф во всех 3 линзах и темах")
    func contextGraphWidgetEmptyAndPopulatedRendering() {
        let emptyState = WorkbenchStateContainer()
        emptyState.orchestration.applyOrchestrationSnapshot(.empty)
        renderInHost(ContextGraphWidget(), state: emptyState, palette: .light)
        renderInHost(ContextGraphWidget(), state: emptyState, palette: .warmGraphite)

        let populatedState = WorkbenchStateContainer.previewMock()
        for lens in ContextGraphLensMode.allCases {
            populatedState.orchestration.setContextGraphLens(lens)
            renderInHost(ContextGraphWidget(), state: populatedState, palette: .light)
            renderInHost(ContextGraphWidget(), state: populatedState, palette: .warmGraphite)
        }
    }

    private func renderInHost(
        _ view: some View,
        state: WorkbenchStateContainer,
        palette: ThemePalette = .warmGraphite
    ) {
        let hostedView = view
            .environment(state.modalRouter)
            .environment(state.settings)
            .environment(state.projects)
            .environment(state.chatSession)
            .environment(state.promptComposer)
            .environment(state.orchestration)
            .environment(state.sourceControl)
            .environment(state.diagnostics)
            .environment(LanguageManager(defaultLanguage: .english))
            .appAppearanceEnvironment(palette: palette, locale: Locale(identifier: "en"))

        let hostingView = NSHostingView(rootView: hostedView)
        hostingView.frame = NSRect(x: 0, y: 0, width: 1200, height: 760)
        hostingView.layoutSubtreeIfNeeded()
    }
}
