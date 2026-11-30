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
@testable import FeatureTerminal
import Foundation
import PresentationState
import SwiftUI
import Testing

@Suite("Workbench and Feature Widgets Smoke Tests")
@MainActor
struct WorkbenchAndFeatureWidgetsSmokeTests {
    @Test
    func `All 7 feature widgets and 6 modal widgets initialize cleanly against previewMock stores`() {
        let state = WorkbenchStateContainer.previewMock()
        let sessionID = UUID()

        renderPrimaryFeatureWidgets(state: state)
        renderOrchestrationAndUtilityWidgets(state: state)
        renderModalWidgets(state: state, sessionID: sessionID)

        #expect(state.promptComposer.localPermissionMode == .defaultValue)
    }

    private func renderPrimaryFeatureWidgets(state: WorkbenchStateContainer) {
        let composerWidget = PromptComposerWidget(
            onPermissionModeSelected: { mode in
                state.promptComposer.syncLocalPermissionMode(mode)
            }
        ) {
            WorkspaceCheckoutSelectorWidget()
        }
        renderInHost(ProjectsCatalogWidget(activeTab: .projects), state: state)
        renderInHost(ProjectsCatalogWidget(activeTab: .conversations), state: state)
        renderInHost(ChatTimelineWidget(), state: state)
        renderInHost(composerWidget, state: state)
        renderInHost(PromptComposerWidget(), state: state)
    }

    private func renderOrchestrationAndUtilityWidgets(state: WorkbenchStateContainer) {
        renderInHost(OrchestrationDeckWidget(activeTab: .pipeline), state: state)
        renderInHost(OrchestrationDeckWidget(activeTab: .harness), state: state)
        renderInHost(OrchestrationDeckWidget(activeTab: .context), state: state)
        renderInHost(OrchestrationDeckWidget(activeTab: .telemetry), state: state)
        renderInHost(PipelineStageWidget(), state: state)
        renderInHost(HarnessAndMCPWidget(), state: state)
        renderInHost(ContextGraphWidget(), state: state)
        renderInHost(TelemetryDashboardWidget(), state: state)
        renderInHost(WorkspaceTerminalWidget(), state: state)
        renderInHost(SourceControlChangesWidget(), state: state)
        renderInHost(WorkspaceCheckoutSelectorWidget(), state: state)
        renderInHost(DiagnosticsLogsWidget(), state: state)
        renderInHost(DiagnosticsArtifactsWidget(), state: state)
    }

    private func renderModalWidgets(state: WorkbenchStateContainer, sessionID: UUID) {
        renderInHost(SettingsModalWidget(), state: state)
        renderInHost(MultiFileDiffViewerModalWidget(sessionID: sessionID, initialFilePath: nil), state: state)
        renderInHost(ShadowDryRunReviewModalWidget(), state: state)
        renderInHost(BrowserTakeoverModalWidget(sessionID: sessionID), state: state)
    }

    @Test
    func `SettingsModalWidget renders all 6 SettingsSection variants in Light and Dark themes`() {
        let state = WorkbenchStateContainer.previewMock()
        let projectID = state.projects.projects.first?.id ?? UUID()
        let modelID = state.settings.models.first?.id
        let serverKey = state.orchestration.sortedMCPSnapshots.first?.serverID
        let sections: [SettingsSection] = [
            .general,
            .appearance,
            .models(editingModelID: modelID),
            .connectors(editingServerKey: serverKey),
            .project(id: projectID),
            .conversations
        ]

        for section in sections {
            renderInHost(SettingsModalWidget(initialSection: section), state: state, palette: .light)
            renderInHost(SettingsModalWidget(initialSection: section), state: state, palette: .warmGraphite)
        }
    }

    @Test
    func `WorkbenchRootView mounts cleanly with an isolated AppEnvironmentContainer`() throws {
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

    @Test
    func `Reactive store projections for FeatureProjects, FeatureOrchestration, and FeatureDiagnostics remain consistent`() {
        let state = WorkbenchStateContainer.previewMock()

        let sortedProjects = state.projects.sortedProjects(matching: "")
        #expect(!sortedProjects.isEmpty)

        let sortedMCP = state.orchestration.sortedMCPSnapshots
        let titles = sortedMCP.map(\.serverTitle)
        let expectedTitles = titles.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        #expect(titles == expectedTitles)

        state.diagnostics.setLogFilter(.error)
        #expect(state.diagnostics.filteredLogFeedItems.allSatisfy { $0.filterKind == .error })
    }

    @Test
    func `PipelineStageWidget renders cleanly with 4 and 40 subagents in Light and Dark themes`() {
        let stateFour = WorkbenchStateContainer.previewMock()
        #expect(stateFour.orchestration.orderedSubagentEntries.count == 4)
        renderInHost(PipelineStageWidget(), state: stateFour, palette: .light)
        renderInHost(PipelineStageWidget(), state: stateFour, palette: .warmGraphite)

        var fortyStates: [AgentActorTag: SubagentLifecycleState] = [:]
        var fortyRoleSpecs: [AgentActorTag: SystemHarnessAgentRoleSpec] = [:]
        for index in 1 ... 40 {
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

    @Test
    func `ContextGraphWidget рендерит empty state и заполненный граф во всех 3 линзах и темах`() {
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

    @Test
    func `SettingsModalWidget renders empty models catalog and telemetry metadata accordion cleanly in Light and Dark themes`() {
        let emptyModelsState = WorkbenchStateContainer.previewMock()
        emptyModelsState.settings.applySnapshot(SettingsSnapshot(modelCatalog: LLMModelCatalogConfiguration()))
        renderInHost(SettingsModalWidget(initialSection: .models()), state: emptyModelsState, palette: .light)
        renderInHost(SettingsModalWidget(initialSection: .models()), state: emptyModelsState, palette: .warmGraphite)

        let quotaModel = LLMModelDescriptor(
            title: "Claude Opus Quota",
            provider: LLMProviderPreset.anthropic.rawValue,
            modelIdentifier: "claude-opus-4-5",
            recommendedTag: .thinking,
            isDefault: true,
            telemetryMetadata: LLMModelTelemetryMetadata(
                contextWindowTokens: 200_000,
                rateLimitRequestsPerMinute: 100,
                rateLimitTokensPerMinute: 120_000,
                rateLimitRequestsPerDay: 1000,
                pricingPerMillionTokens: LLMModelTokenPricing(
                    uncachedInputUSD: 3.0,
                    cacheReadInputUSD: 0.3,
                    cacheCreationInputUSD: 3.75,
                    outputUSD: 15.0
                )
            )
        )
        let stateWithMetadata = WorkbenchStateContainer.previewMock()
        stateWithMetadata.settings.applySnapshot(
            SettingsSnapshot(modelCatalog: LLMModelCatalogConfiguration(models: [quotaModel]))
        )
        renderInHost(
            SettingsModalWidget(initialSection: .models(editingModelID: quotaModel.id)),
            state: stateWithMetadata,
            palette: .light
        )
        renderInHost(
            SettingsModalWidget(initialSection: .models(editingModelID: quotaModel.id)),
            state: stateWithMetadata,
            palette: .warmGraphite
        )
    }

    private func renderInHost(
        _ view: some View,
        state: WorkbenchStateContainer,
        palette: ThemePalette = .warmGraphite
    ) {
        renderFeatureViewInHost(view, state: state, palette: palette)
    }

    @Test
    func `TerminalSessionPool evicts LRU idle sessions and backs off rapid shell exits`() {
        let pool = TerminalSessionPool(autoStartProcesses: false, maxLiveSessions: 2)
        let sessionA = UUID()
        let sessionB = UUID()
        let sessionC = UUID()

        let ctrlA = pool.controller(for: sessionA, workingDirectoryPath: "/tmp")
        _ = pool.controller(for: sessionB, workingDirectoryPath: "/tmp")
        _ = pool.controller(for: sessionA, workingDirectoryPath: "/tmp")
        _ = pool.controller(for: sessionC, workingDirectoryPath: "/tmp")

        #expect(pool.existingController(for: sessionA) != nil)
        #expect(pool.existingController(for: sessionB) == nil)
        #expect(pool.existingController(for: sessionC) != nil)

        var delays: [Int?] = []
        for _ in 0 ..< 6 {
            delays.append(ctrlA.recordExitAndComputeBackoffDelayMilliseconds(elapsedSeconds: 1))
        }
        #expect(delays == [200, 400, 800, 1600, 3200, nil])
        #expect(ctrlA.isRestartSuppressed)

        pool.evictAll()
        #expect(pool.activeSessionIDs.isEmpty)
    }
}

private enum FeatureHostFrameTokens {
    static let width: CGFloat = 1200
    static let height: CGFloat = 760
}

@MainActor
func renderFeatureViewInHost(
    _ view: some View,
    state: WorkbenchStateContainer,
    palette: ThemePalette = .warmGraphite
) {
    let hostedView = view
        .environment(state.modalRouter)
        .environment(state.context)
        .environment(state.dispatcher)
        .environment(state.settings)
        .environment(state.projects)
        .environment(state.chatSession)
        .environment(state.promptComposer)
        .environment(state.orchestration)
        .environment(state.sourceControl)
        .environment(state.diagnostics)
        .environment(state.browserSession)
        .environment(LanguageManager(defaultLanguage: .english))
        .appAppearanceEnvironment(palette: palette, locale: Locale(identifier: "en"))

    let hostingView = NSHostingView(rootView: hostedView)
    hostingView.frame = NSRect(x: 0, y: 0, width: FeatureHostFrameTokens.width, height: FeatureHostFrameTokens.height)
    hostingView.layoutSubtreeIfNeeded()
}
