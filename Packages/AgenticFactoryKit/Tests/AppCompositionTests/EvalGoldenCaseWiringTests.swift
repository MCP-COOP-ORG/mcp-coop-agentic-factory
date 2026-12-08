// ABOUTME: AppCompositionTests/EvalGoldenCaseWiringTests.swift
// ROLE: Интеграционные тесты склейки Golden Dataset в SettingsActionPort и DiagnosticsActionPort.flagLogAsEvalCase.
// BOUNDARIES: Изолированные временные каталоги профиля и UserDefaults; без реального Keychain и сетевых запросов.
// CONTEXT: Тестовый таргет AppCompositionTests пакета AgenticFactoryKit.

@testable import AppComposition
import Domain
import Foundation
import PresentationState
import Testing

@Suite("Eval Golden Dataset AppComposition Wiring")
struct EvalGoldenCaseWiringTests {
    @Test
    @MainActor
    func `SettingsActionPort and DiagnosticsActionPort persist, redact, export, delete, and clear Golden Cases`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ac-eval-wiring-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let suiteName = "mcp.coop.eval.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let services = RuntimeServiceGraph(
            profileRootURL: tempRoot,
            userDefaults: defaults,
            environmentOverride: [CompositionEnvironmentTokens.disableKeychain: "1"]
        )
        let coordinator = WorkbenchCoordinatorBox()
        let settingsPort = LiveProjectsAndSettingsPorts.makeSettingsPort(services: services, coordinator: coordinator)
        let diagnosticsPort = LiveOrchestrationAndInspectorPorts.makeDiagnosticsPort(
            services: services,
            coordinator: coordinator
        )

        let logRecord = AgentRuntimeLogRecord(
            level: .error,
            actorTag: .defaultRoot,
            message: "Tool failed with sk-secretkey99999999",
            turnID: UUID(),
            category: .toolExecution,
            diagnosticCode: .toolFailed(toolName: "edit_file", target: "README.md"),
            details: "Authorization: Bearer super_secret_token_123456"
        )
        let savedCase = try await diagnosticsPort.flagLogAsEvalCase(logRecord, "Regression in tool arguments")

        #expect(savedCase.origin == .manual)
        #expect(savedCase.metadata.modelIdentifier == nil)
        #expect(!savedCase.promptSummary.contains("sk-secretkey99999999"))
        #expect(!savedCase.diagnosticSummary.contains("super_secret_token_123456"))

        let loadedCases = await settingsPort.loadEvalGoldenCases()
        #expect(loadedCases.count == 1)
        #expect(loadedCases.first?.id == savedCase.id)

        try await settingsPort.saveAutoCaptureEvalCases(false)
        let snapshot = try await settingsPort.loadSettings()
        #expect(snapshot.autoCaptureEvalCases == false)
        #expect(snapshot.evalGoldenCases.count == 1)

        let exportedURL = try await settingsPort.exportEvalGoldenCasesJSONL()
        #expect(FileManager.default.fileExists(atPath: exportedURL.path))

        try await settingsPort.deleteEvalGoldenCase(savedCase.id)
        #expect(await settingsPort.loadEvalGoldenCases().isEmpty)

        _ = try await diagnosticsPort.flagLogAsEvalCase(logRecord, "Second case")
        try await settingsPort.clearEvalGoldenCases()
        #expect(await settingsPort.loadEvalGoldenCases().isEmpty)
    }

    @Test
    @MainActor
    func `autoCaptureEvalCases persists in AppProfileStore across RuntimeServiceGraph restarts`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ac-eval-persist-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let suiteName = "mcp.coop.eval.persist.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let firstServices = RuntimeServiceGraph(
            profileRootURL: tempRoot,
            userDefaults: defaults,
            environmentOverride: [CompositionEnvironmentTokens.disableKeychain: "1"]
        )
        let coordinator = WorkbenchCoordinatorBox()
        let firstPort = LiveProjectsAndSettingsPorts.makeSettingsPort(services: firstServices, coordinator: coordinator)
        try await firstPort.saveAutoCaptureEvalCases(false)

        let reloadedServices = RuntimeServiceGraph(
            profileRootURL: tempRoot,
            userDefaults: defaults,
            environmentOverride: [CompositionEnvironmentTokens.disableKeychain: "1"]
        )
        #expect(reloadedServices.profileStore.autoCaptureEvalCases == false)
        #expect(await reloadedServices.evalGoldenCaseStore.isAutoCaptureEnabled() == false)
    }
}
