// ABOUTME: AppComposition/LiveProjectsAndSettingsPorts+Evals.swift
// ROLE: Фоновые @concurrent-адаптеры SettingsActionPort для проверки готовности LLM-моделей и управления Golden Dataset.
// BOUNDARIES: Запрещены публичные объявления (public), UI-компоненты SwiftUI и блокирующий I/O на @MainActor.
// CONTEXT: Связывает eval-операции SettingsActionPort с ModelReadinessProbeService и EvalGoldenCaseStore.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PresentationState

extension LiveProjectsAndSettingsPorts {
    private nonisolated enum EvalExportTokens {
        static let exportFileName = "golden-cases-export.jsonl"
    }

    static func attachEvalSettingsHandlers(
        to port: inout SettingsActionPort,
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) {
        let baseLoadSettings = port.loadSettings
        let goldenStore = services.evalGoldenCaseStore
        let homeURL = services.homeDirectoryURL

        port.loadSettings = {
            async let baseSnapshot = baseLoadSettings()
            async let evalPayload = loadEvalSettingsPayloadOffMainActor(store: goldenStore)
            var snapshot = try await baseSnapshot
            let resolvedEval = await evalPayload
            snapshot.autoCaptureEvalCases = resolvedEval.autoCapture
            snapshot.evalGoldenCases = resolvedEval.cases
            return snapshot
        }
        port.runModelReadinessProbe = makeRunModelReadinessProbeHandler(
            probeService: services.modelReadinessProbeService
        )
        port.loadEvalGoldenCases = {
            await loadEvalGoldenCasesOffMainActor(store: goldenStore)
        }
        port.deleteEvalGoldenCase = { id in
            try await deleteEvalGoldenCaseOffMainActor(store: goldenStore, id: id)
            coordinator.workbench?.diagnostics.unflagEvalCase(caseID: id)
        }
        port.clearEvalGoldenCases = {
            try await clearEvalGoldenCasesOffMainActor(store: goldenStore)
            coordinator.workbench?.diagnostics.clearFlaggedEvalCases()
        }
        port.exportEvalGoldenCasesJSONL = {
            try await exportEvalGoldenCasesOffMainActor(store: goldenStore, homeDirectoryURL: homeURL)
        }
        port.saveAutoCaptureEvalCases = { enabled in
            services.profileStore.autoCaptureEvalCases = enabled
            await saveAutoCaptureEvalCasesOffMainActor(store: goldenStore, enabled: enabled)
        }
        port.runQuickABRegressionCheck = makeRunQuickABRegressionCheckHandler(
            services: services,
            coordinator: coordinator
        )
        port.promoteCurrentEvalToBaseline = makePromoteCurrentEvalToBaselineHandler(
            services: services,
            coordinator: coordinator
        )
    }

    private struct ABGuardProjectSelection: Sendable {
        let selectedSessionID: UUID?
        let fallbackSessions: [AgentSessionManifest]
        let fallbackProject: ProjectResourceConfig?
    }

    private static func makeRunQuickABRegressionCheckHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor () async throws -> HarnessABGuardResult {
        let guardService = services.harnessRegressionGuardService
        let sessionStore = services.sessionEventStore
        return {
            coordinator.workbench?.orchestration.setABGuardRunning(true)
            defer { coordinator.workbench?.orchestration.setABGuardRunning(false) }

            let selection = activeProjectSelectionSnapshot(coordinator: coordinator)
            let result = try await runQuickABCheckOffMainActor(
                guardService: guardService,
                sessionStore: sessionStore,
                selection: selection
            )
            coordinator.workbench?.orchestration.applyABGuardResult(result)
            return result
        }
    }

    private static func makePromoteCurrentEvalToBaselineHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (_ report: EvalRunReport) async throws -> Void {
        let guardService = services.harnessRegressionGuardService
        let sessionStore = services.sessionEventStore
        return { report in
            coordinator.workbench?.orchestration.setABGuardRunning(true)
            defer { coordinator.workbench?.orchestration.setABGuardRunning(false) }

            let selection = activeProjectSelectionSnapshot(coordinator: coordinator)
            try await promoteEvalToBaselineOffMainActor(
                guardService: guardService,
                sessionStore: sessionStore,
                report: report,
                selection: selection
            )
        }
    }

    private static func activeProjectSelectionSnapshot(
        coordinator: WorkbenchCoordinatorBox
    ) -> ABGuardProjectSelection {
        let projects = coordinator.workbench?.projects
        let selectedSessionID = projects?.selectedSessionID
        let fallbackSessions = projects?.sessions ?? []
        let fallbackProject = projects?.selectedSession.flatMap { projects?.matchingProject(for: $0) }
        return ABGuardProjectSelection(
            selectedSessionID: selectedSessionID,
            fallbackSessions: fallbackSessions,
            fallbackProject: fallbackProject
        )
    }

    static func makeRunModelReadinessProbeHandler(
        probeService: ModelReadinessProbeService
    ) -> @MainActor (
        _ request: ModelReadinessProbeRequest,
        _ onProgress: @escaping @MainActor @Sendable (ModelReadinessProbeProgress) -> Void
    ) async -> ModelReadinessPassport {
        { request, onProgress in
            await runModelReadinessProbeOffMainActor(
                probeService: probeService,
                request: request,
                onProgress: { progress in
                    await MainActor.run {
                        onProgress(progress)
                    }
                }
            )
        }
    }

    @concurrent
    nonisolated static func runModelReadinessProbeOffMainActor(
        probeService: ModelReadinessProbeService,
        request: ModelReadinessProbeRequest,
        onProgress: @escaping @Sendable (ModelReadinessProbeProgress) async -> Void
    ) async -> ModelReadinessPassport {
        await probeService.runProbe(request, onProgress: onProgress)
    }

    @concurrent
    nonisolated static func loadEvalSettingsPayloadOffMainActor(
        store: EvalGoldenCaseStore
    ) async -> (autoCapture: Bool, cases: [EvalGoldenCase]) {
        let autoCapture = await store.isAutoCaptureEnabled()
        let cases = await store.loadAll()
        return (autoCapture, cases)
    }

    @concurrent
    nonisolated static func loadEvalGoldenCasesOffMainActor(
        store: EvalGoldenCaseStore
    ) async -> [EvalGoldenCase] {
        await store.loadAll()
    }

    @concurrent
    nonisolated static func deleteEvalGoldenCaseOffMainActor(
        store: EvalGoldenCaseStore,
        id: UUID
    ) async throws {
        try await store.delete(id: id)
    }

    @concurrent
    nonisolated static func clearEvalGoldenCasesOffMainActor(
        store: EvalGoldenCaseStore
    ) async throws {
        try await store.clearAll()
    }

    @concurrent
    nonisolated static func exportEvalGoldenCasesOffMainActor(
        store: EvalGoldenCaseStore,
        homeDirectoryURL: URL
    ) async throws -> URL {
        let destinationURL = EvalGoldenCaseStore.defaultStorageURL(homeDirectoryURL: homeDirectoryURL)
            .deletingLastPathComponent()
            .appendingPathComponent(EvalExportTokens.exportFileName, isDirectory: false)
        return try await store.exportJSONL(to: destinationURL)
    }

    @concurrent
    nonisolated static func saveAutoCaptureEvalCasesOffMainActor(
        store: EvalGoldenCaseStore,
        enabled: Bool
    ) async {
        await store.setAutoCaptureEnabled(enabled)
    }

    @concurrent
    private nonisolated static func runQuickABCheckOffMainActor(
        guardService: HarnessRegressionGuardService,
        sessionStore: JSONLSessionEventStore,
        selection: ABGuardProjectSelection
    ) async throws -> HarnessABGuardResult {
        let projectRootURL = await resolveProjectRootOffMainActor(
            sessionStore: sessionStore,
            selection: selection
        )
        return try await guardService.runQuickCheck(projectRootURL: projectRootURL)
    }

    @concurrent
    private nonisolated static func promoteEvalToBaselineOffMainActor(
        guardService: HarnessRegressionGuardService,
        sessionStore: JSONLSessionEventStore,
        report: EvalRunReport,
        selection: ABGuardProjectSelection
    ) async throws {
        let projectRootURL = await resolveProjectRootOffMainActor(
            sessionStore: sessionStore,
            selection: selection
        )
        try await guardService.promoteToBaseline(report, for: projectRootURL)
    }

    private nonisolated static func resolveProjectRootOffMainActor(
        sessionStore: JSONLSessionEventStore,
        selection: ABGuardProjectSelection
    ) async -> URL? {
        if let selectedSessionID = selection.selectedSessionID {
            if let cached = selection.fallbackSessions.first(where: { $0.sessionID == selectedSessionID }) {
                return cached.authority.projectRootDirectoryURL
            }
            if let loaded = try? await sessionStore.loadManifest(sessionID: selectedSessionID) {
                return loaded.authority.projectRootDirectoryURL
            }
        }
        return selection.fallbackProject.map { URL(fileURLWithPath: $0.rootDirectoryPath, isDirectory: true) }
    }
}
