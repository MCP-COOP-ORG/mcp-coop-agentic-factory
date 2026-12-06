// ABOUTME: AppComposition/LiveProjectsAndSettingsPorts+Evals.swift
// ROLE: Фоновые @concurrent-адаптеры SettingsActionPort для проверки готовности LLM-моделей и управления Golden Dataset.
// BOUNDARIES: Запрещены публичные объявления (public), UI-компоненты SwiftUI и блокирующий I/O на @MainActor.
// CONTEXT: Связывает eval-операции SettingsActionPort с ModelReadinessProbeService и EvalGoldenCaseStore.

import Domain
import EngineRuntime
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
}
