//
//  WorkspaceShadowRunFlowTests.swift
//  agentic-factoryTests
//  Features/Workspace
//  Модульные SDD-тесты персистентности политики маршрутизации песочницы в AppProfileStore / SettingsViewModel и интерактивного цикла ревью теневого прогона в WorkspaceViewModel / WorkspaceRuntimeCoordinator (con-runtime-microvm-shadow AC-7, AC-8)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Settings Sandbox Routing & Workspace Shadow Review Flow SDD Tests (AC-7, AC-8)", .serialized)
@MainActor
struct WorkspaceShadowRunFlowTests {
    @Test("AC-7: Persists sandboxRoutingPolicy in AppProfileStore, resets to .autoHybrid, and synchronizes SettingsViewModel")
    func persistsSandboxRoutingPolicyInProfileStoreAndSettingsViewModel() throws {
        let suiteName = "com.mcpcoop.tests.profile.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AppProfileStore(userDefaults: defaults)
        #expect(store.sandboxRoutingPolicy == .autoHybrid)

        store.sandboxRoutingPolicy = .preferMicroVM
        let reloadedStore = AppProfileStore(userDefaults: defaults)
        #expect(reloadedStore.sandboxRoutingPolicy == .preferMicroVM)

        let settingsVM = SettingsViewModel(
            initialSection: .general,
            sandboxRoutingPolicy: reloadedStore.sandboxRoutingPolicy,
            microVMRuntimeStatus: .ready(totalBytes: 128 * 1024 * 1024)
        )
        #expect(settingsVM.sandboxRoutingPolicy == .preferMicroVM)
        #expect(settingsVM.microVMRuntimeStatus == .ready(totalBytes: 128 * 1024 * 1024))

        reloadedStore.resetToDefaults()
        #expect(reloadedStore.sandboxRoutingPolicy == .autoHybrid)
    }

    @Test("AC-8: WorkspaceViewModel surfaces pendingShadowExecutionDelta and triggers Inspect Diff, Discard, and Apply callbacks")
    func workspaceViewModelHandlesShadowReviewLifecycle() {
        let viewModel = WorkspaceViewModel()
        #expect(viewModel.pendingShadowExecutionDelta == nil)

        var inspectDiffCount = 0
        var discardCount = 0
        var applyCount = 0
        viewModel.onInspectShadowDiffRequested = { inspectDiffCount += 1 }
        viewModel.onDiscardShadowRunRequested = { discardCount += 1 }
        viewModel.onConfirmApplyShadowRunRequested = { applyCount += 1 }

        let sampleDelta = ShadowExecutionDelta(
            sessionID: UUID(),
            commandLine: "rm obsolete.swift && touch generated.swift",
            executedTier: .microVMContainer,
            shadowRootPath: "/tmp/mcpcoop-shadow-sample",
            createdRelativePaths: ["generated.swift"],
            modifiedRelativePaths: [],
            deletedRelativePaths: ["obsolete.swift"]
        )
        #expect(sampleDelta.requiresManualReview)

        viewModel.applyPendingShadowDelta(sampleDelta)
        #expect(viewModel.pendingShadowExecutionDelta == sampleDelta)

        // Inspect Diff не должен закрывать баннер ревью
        viewModel.inspectPendingShadowDiff()
        #expect(inspectDiffCount == 1)
        #expect(viewModel.pendingShadowExecutionDelta == sampleDelta)

        // Discard сбрасывает баннер и вызывает обработчик очистки теневой директории
        viewModel.discardShadowRun()
        #expect(discardCount == 1)
        #expect(viewModel.pendingShadowExecutionDelta == nil)

        // Повторная постановка и подтверждение Apply Changes
        viewModel.applyPendingShadowDelta(sampleDelta)
        viewModel.confirmApplyShadowRun()
        #expect(applyCount == 1)
        #expect(viewModel.pendingShadowExecutionDelta == nil)
    }
}
