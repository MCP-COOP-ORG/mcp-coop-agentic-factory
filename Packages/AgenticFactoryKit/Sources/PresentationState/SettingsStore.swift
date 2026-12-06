// ABOUTME: PresentationState/SettingsStore.swift
// ROLE: Реактивный стор пользовательских настроек профиля, каталога LLM-моделей, IDE и статусов API-ключей.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*, прямой доступ к UserDefaults или Keychain.
// CONTEXT: Главный стор настроек верстака, связывающий параметры моделей, ключи и тему оформления с FeatureSettings.

package import Domain
package import Foundation
package import Observation

/// Консистентный срез всех пользовательских настроек, каталога моделей и доступных IDE.
package struct SettingsSnapshot: Equatable {
    package var themeMode: AppThemeMode
    package var languageCode: AppLanguageCode
    package var engineeringMode: AgentEngineeringMode
    package var contextGraphMode: AgentContextGraphMode
    package var apiRateLimitMode: AgentAPIRateLimitMode
    package var sandboxRoutingPolicy: SandboxRoutingPolicy
    package var ociImageStatus: OCIImageStatusSnapshot
    package var sandboxResourceQuota: SandboxResourceQuota
    package var projectSecurityPolicy: ProjectSecurityPolicy
    package var zeroSecretBindings: [ZeroSecretServiceBinding]
    package var autoCleanEmptyScratchSessions: Bool
    package var externalIDE: ExternalIDESelection?
    package var installedIDEs: [ExternalIDESelection]
    package var modelCatalog: LLMModelCatalogConfiguration
    package var configuredAPIKeyModelIDs: Set<UUID>
    package var autoCaptureEvalCases: Bool
    package var evalGoldenCases: [EvalGoldenCase]

    package init(
        themeMode: AppThemeMode = .system,
        languageCode: AppLanguageCode = .system,
        engineeringMode: AgentEngineeringMode = .graph,
        contextGraphMode: AgentContextGraphMode = .enabled,
        apiRateLimitMode: AgentAPIRateLimitMode = .unlimited,
        sandboxRoutingPolicy: SandboxRoutingPolicy = .defaultValue,
        ociImageStatus: OCIImageStatusSnapshot = .notInstalled,
        sandboxResourceQuota: SandboxResourceQuota = .defaultValue,
        projectSecurityPolicy: ProjectSecurityPolicy = .defaultValue,
        zeroSecretBindings: [ZeroSecretServiceBinding] = [],
        autoCleanEmptyScratchSessions: Bool = true,
        externalIDE: ExternalIDESelection? = nil,
        installedIDEs: [ExternalIDESelection] = [],
        modelCatalog: LLMModelCatalogConfiguration = LLMModelCatalogConfiguration(),
        configuredAPIKeyModelIDs: Set<UUID> = [],
        autoCaptureEvalCases: Bool = true,
        evalGoldenCases: [EvalGoldenCase] = []
    ) {
        self.themeMode = themeMode
        self.languageCode = languageCode
        self.engineeringMode = engineeringMode
        self.contextGraphMode = contextGraphMode
        self.apiRateLimitMode = apiRateLimitMode
        self.sandboxRoutingPolicy = sandboxRoutingPolicy
        self.ociImageStatus = ociImageStatus
        self.sandboxResourceQuota = sandboxResourceQuota.clamped()
        self.projectSecurityPolicy = projectSecurityPolicy
        self.zeroSecretBindings = zeroSecretBindings
        self.autoCleanEmptyScratchSessions = autoCleanEmptyScratchSessions
        self.externalIDE = externalIDE
        self.installedIDEs = installedIDEs
        self.modelCatalog = modelCatalog
        self.configuredAPIKeyModelIDs = configuredAPIKeyModelIDs
        self.autoCaptureEvalCases = autoCaptureEvalCases
        self.evalGoldenCases = evalGoldenCases
    }

    package static let empty = SettingsSnapshot()

    package static let previewSample = SettingsSnapshot(
        themeMode: .dark,
        languageCode: .english,
        engineeringMode: .graph,
        contextGraphMode: .enabled,
        apiRateLimitMode: .unlimited,
        sandboxRoutingPolicy: .autoHybrid,
        autoCleanEmptyScratchSessions: true,
        externalIDE: PresentationPreviewSeeds.sampleInstalledIDEs.first,
        installedIDEs: PresentationPreviewSeeds.sampleInstalledIDEs,
        modelCatalog: PresentationPreviewSeeds.sampleModelCatalog,
        configuredAPIKeyModelIDs: [
            PresentationPreviewSeeds.thinkingModelID,
            PresentationPreviewSeeds.executionModelID
        ]
    )
}

/// Порт платформенных и доменных операций для `SettingsStore` (`Struct Witness`).
package struct SettingsActionPort {
    package var loadSettings: @MainActor () async throws -> SettingsSnapshot
    package var saveThemeMode: @MainActor (AppThemeMode) async throws -> Void
    package var saveLanguageCode: @MainActor (AppLanguageCode) async throws -> Void
    package var saveEngineeringMode: @MainActor (AgentEngineeringMode) async throws -> Void
    package var saveContextGraphMode: @MainActor (AgentContextGraphMode) async throws -> Void
    package var saveAPIRateLimitMode: @MainActor (AgentAPIRateLimitMode) async throws -> Void
    package var saveSandboxRoutingPolicy: @MainActor (SandboxRoutingPolicy) async throws -> Void
    package var saveAutoCleanScratch: @MainActor (Bool) async throws -> Void
    package var saveExternalIDE: @MainActor (ExternalIDESelection?) async throws -> Void
    package var detectInstalledIDEs: @MainActor () async -> [ExternalIDESelection]
    package var pickCustomIDE: @MainActor () async -> ExternalIDESelection?
    package var saveModelCatalog: @MainActor (LLMModelCatalogConfiguration) async throws -> Void
    package var saveAPIKey: @MainActor (_ modelID: UUID, _ apiKey: String) async throws -> Void
    package var deleteAPIKey: @MainActor (_ modelID: UUID) async throws -> Void
    package var hasAPIKey: @MainActor (_ modelID: UUID) async -> Bool
    package var loadOCIImageStatus: @MainActor () async -> OCIImageStatusSnapshot
    package var pullOCIImage: @MainActor (_ onProgress: @escaping @MainActor @Sendable (Double) -> Void) async throws
        -> OCIImageStatusSnapshot
    package var removeOCIImage: @MainActor () async throws -> OCIImageStatusSnapshot
    package var saveSandboxResourceQuota: @MainActor (SandboxResourceQuota) async throws -> Void
    package var saveProjectSecurityPolicy: @MainActor (ProjectSecurityPolicy) async throws -> Void
    package var revokeEgressDomain: @MainActor (_ domain: String) async throws -> Void
    package var loadZeroSecretBindings: @MainActor () async -> [ZeroSecretServiceBinding]
    package var runModelReadinessProbe:
        @MainActor (
            _ request: ModelReadinessProbeRequest,
            _ onProgress: @escaping @MainActor @Sendable (ModelReadinessProbeProgress) -> Void
        ) async -> ModelReadinessPassport
    package var loadEvalGoldenCases: @MainActor () async -> [EvalGoldenCase]
    package var deleteEvalGoldenCase: @MainActor (_ id: UUID) async throws -> Void
    package var clearEvalGoldenCases: @MainActor () async throws -> Void
    package var exportEvalGoldenCasesJSONL: @MainActor () async throws -> URL
    package var saveAutoCaptureEvalCases: @MainActor (Bool) async throws -> Void

    package init(
        loadSettings: @escaping @MainActor () async throws -> SettingsSnapshot = { .empty },
        saveThemeMode: @escaping @MainActor (AppThemeMode) async throws -> Void = { _ in },
        saveLanguageCode: @escaping @MainActor (AppLanguageCode) async throws -> Void = { _ in },
        saveEngineeringMode: @escaping @MainActor (AgentEngineeringMode) async throws -> Void = { _ in },
        saveContextGraphMode: @escaping @MainActor (AgentContextGraphMode) async throws -> Void = { _ in },
        saveAPIRateLimitMode: @escaping @MainActor (AgentAPIRateLimitMode) async throws -> Void = { _ in },
        saveSandboxRoutingPolicy: @escaping @MainActor (SandboxRoutingPolicy) async throws -> Void = { _ in },
        saveAutoCleanScratch: @escaping @MainActor (Bool) async throws -> Void = { _ in },
        saveExternalIDE: @escaping @MainActor (ExternalIDESelection?) async throws -> Void = { _ in },
        detectInstalledIDEs: @escaping @MainActor () async -> [ExternalIDESelection] = { [] },
        pickCustomIDE: @escaping @MainActor () async -> ExternalIDESelection? = { nil },
        saveModelCatalog: @escaping @MainActor (LLMModelCatalogConfiguration) async throws -> Void = { _ in },
        saveAPIKey: @escaping @MainActor (_ modelID: UUID, _ apiKey: String) async throws -> Void = { _, _ in },
        deleteAPIKey: @escaping @MainActor (_ modelID: UUID) async throws -> Void = { _ in },
        hasAPIKey: @escaping @MainActor (_ modelID: UUID) async -> Bool = { _ in false },
        loadOCIImageStatus: @escaping @MainActor () async -> OCIImageStatusSnapshot = { .notInstalled },
        pullOCIImage: @escaping @MainActor (_ onProgress: @escaping @MainActor @Sendable (Double) -> Void) async throws
            -> OCIImageStatusSnapshot = { _ in .notInstalled },
        removeOCIImage: @escaping @MainActor () async throws -> OCIImageStatusSnapshot = { .notInstalled },
        saveSandboxResourceQuota: @escaping @MainActor (SandboxResourceQuota) async throws -> Void = { _ in },
        saveProjectSecurityPolicy: @escaping @MainActor (ProjectSecurityPolicy) async throws -> Void = { _ in },
        revokeEgressDomain: @escaping @MainActor (_ domain: String) async throws -> Void = { _ in },
        loadZeroSecretBindings: @escaping @MainActor () async -> [ZeroSecretServiceBinding] = { [] },
        runModelReadinessProbe: @escaping @MainActor (
            _ request: ModelReadinessProbeRequest,
            _ onProgress: @escaping @MainActor @Sendable (ModelReadinessProbeProgress) -> Void
        ) async -> ModelReadinessPassport = { request, onProgress in
            let steps = ModelReadinessProbeStepKind.steps(for: request.model.recommendedTag).map {
                ModelReadinessProbeStepResult(kind: $0, status: .passed)
            }
            let passport = ModelReadinessPassport.aggregate(role: request.model.recommendedTag, steps: steps)
            onProgress(
                ModelReadinessProbeProgress(
                    role: request.model.recommendedTag,
                    steps: steps,
                    isCompleted: true,
                    passport: passport
                )
            )
            return passport
        },
        loadEvalGoldenCases: @escaping @MainActor () async -> [EvalGoldenCase] = { [] },
        deleteEvalGoldenCase: @escaping @MainActor (_ id: UUID) async throws -> Void = { _ in },
        clearEvalGoldenCases: @escaping @MainActor () async throws -> Void = {},
        exportEvalGoldenCasesJSONL: @escaping @MainActor () async throws -> URL = {
            FileManager.default.temporaryDirectory.appendingPathComponent("golden-cases.jsonl")
        },
        saveAutoCaptureEvalCases: @escaping @MainActor (Bool) async throws -> Void = { _ in }
    ) {
        self.loadSettings = loadSettings
        self.saveThemeMode = saveThemeMode
        self.saveLanguageCode = saveLanguageCode
        self.saveEngineeringMode = saveEngineeringMode
        self.saveContextGraphMode = saveContextGraphMode
        self.saveAPIRateLimitMode = saveAPIRateLimitMode
        self.saveSandboxRoutingPolicy = saveSandboxRoutingPolicy
        self.saveAutoCleanScratch = saveAutoCleanScratch
        self.saveExternalIDE = saveExternalIDE
        self.detectInstalledIDEs = detectInstalledIDEs
        self.pickCustomIDE = pickCustomIDE
        self.saveModelCatalog = saveModelCatalog
        self.saveAPIKey = saveAPIKey
        self.deleteAPIKey = deleteAPIKey
        self.hasAPIKey = hasAPIKey
        self.loadOCIImageStatus = loadOCIImageStatus
        self.pullOCIImage = pullOCIImage
        self.removeOCIImage = removeOCIImage
        self.saveSandboxResourceQuota = saveSandboxResourceQuota
        self.saveProjectSecurityPolicy = saveProjectSecurityPolicy
        self.revokeEgressDomain = revokeEgressDomain
        self.loadZeroSecretBindings = loadZeroSecretBindings
        self.runModelReadinessProbe = runModelReadinessProbe
        self.loadEvalGoldenCases = loadEvalGoldenCases
        self.deleteEvalGoldenCase = deleteEvalGoldenCase
        self.clearEvalGoldenCases = clearEvalGoldenCases
        self.exportEvalGoldenCasesJSONL = exportEvalGoldenCasesJSONL
        self.saveAutoCaptureEvalCases = saveAutoCaptureEvalCases
    }

    package static let noop = SettingsActionPort()

    package static let previewMock = SettingsActionPort(
        loadSettings: { .previewSample },
        detectInstalledIDEs: { PresentationPreviewSeeds.sampleInstalledIDEs },
        pickCustomIDE: { PresentationPreviewSeeds.sampleInstalledIDEs.last },
        hasAPIKey: { modelID in
            SettingsSnapshot.previewSample.configuredAPIKeyModelIDs.contains(modelID)
        }
    )
}

/// Реактивный стор настроек профиля, каталога LLM-моделей, ключей доступа и интеграции с IDE.
@Observable
package final class SettingsStore {
    package private(set) var themeMode: AppThemeMode
    package private(set) var languageCode: AppLanguageCode
    package private(set) var engineeringMode: AgentEngineeringMode
    package private(set) var contextGraphMode: AgentContextGraphMode
    package private(set) var apiRateLimitMode: AgentAPIRateLimitMode
    package private(set) var sandboxRoutingPolicy: SandboxRoutingPolicy
    package internal(set) var ociImageStatus: OCIImageStatusSnapshot
    package internal(set) var isOCIOperationInFlight: Bool = false
    package internal(set) var sandboxResourceQuota: SandboxResourceQuota
    package internal(set) var projectSecurityPolicy: ProjectSecurityPolicy
    package internal(set) var zeroSecretBindings: [ZeroSecretServiceBinding]
    package private(set) var autoCleanEmptyScratchSessions: Bool
    package private(set) var externalIDE: ExternalIDESelection?
    package private(set) var installedIDEs: [ExternalIDESelection]
    package private(set) var modelCatalog: LLMModelCatalogConfiguration
    package private(set) var configuredAPIKeyModelIDs: Set<UUID>
    package private(set) var isLoading: Bool = false
    package internal(set) var lastErrorMessage: String?
    package internal(set) var autoCaptureEvalCases: Bool
    package internal(set) var evalGoldenCases: [EvalGoldenCase]
    package internal(set) var lastExportedEvalCasesURL: URL?

    @ObservationIgnored let port: SettingsActionPort
    @ObservationIgnored let formatError: PresentationErrorFormatter

    package var models: [LLMModelDescriptor] {
        modelCatalog.models
    }

    package init(
        initialSnapshot: SettingsSnapshot = .empty,
        port: SettingsActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.themeMode = initialSnapshot.themeMode
        self.languageCode = initialSnapshot.languageCode
        self.engineeringMode = initialSnapshot.engineeringMode
        self.contextGraphMode = initialSnapshot.contextGraphMode
        self.apiRateLimitMode = initialSnapshot.apiRateLimitMode
        self.sandboxRoutingPolicy = initialSnapshot.sandboxRoutingPolicy
        self.ociImageStatus = initialSnapshot.ociImageStatus
        self.sandboxResourceQuota = initialSnapshot.sandboxResourceQuota.clamped()
        self.projectSecurityPolicy = initialSnapshot.projectSecurityPolicy
        self.zeroSecretBindings = initialSnapshot.zeroSecretBindings
        self.autoCleanEmptyScratchSessions = initialSnapshot.autoCleanEmptyScratchSessions
        self.externalIDE = initialSnapshot.externalIDE
        self.installedIDEs = initialSnapshot.installedIDEs
        self.modelCatalog = initialSnapshot.modelCatalog
        self.configuredAPIKeyModelIDs = initialSnapshot.configuredAPIKeyModelIDs
        self.autoCaptureEvalCases = initialSnapshot.autoCaptureEvalCases
        self.evalGoldenCases = initialSnapshot.evalGoldenCases
        self.port = port
        self.formatError = formatError
    }

    // MARK: - Загрузка и синхронизация среза

    package func load() async {
        isLoading = true
        lastErrorMessage = nil
        defer { isLoading = false }

        do {
            let snapshot = try await port.loadSettings()
            applySnapshot(snapshot)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func applySnapshot(_ snapshot: SettingsSnapshot) {
        themeMode = snapshot.themeMode
        languageCode = snapshot.languageCode
        engineeringMode = snapshot.engineeringMode
        contextGraphMode = snapshot.contextGraphMode
        apiRateLimitMode = snapshot.apiRateLimitMode
        sandboxRoutingPolicy = snapshot.sandboxRoutingPolicy
        ociImageStatus = snapshot.ociImageStatus
        sandboxResourceQuota = snapshot.sandboxResourceQuota.clamped()
        projectSecurityPolicy = snapshot.projectSecurityPolicy
        zeroSecretBindings = snapshot.zeroSecretBindings
        autoCleanEmptyScratchSessions = snapshot.autoCleanEmptyScratchSessions
        externalIDE = snapshot.externalIDE
        installedIDEs = snapshot.installedIDEs
        modelCatalog = snapshot.modelCatalog
        configuredAPIKeyModelIDs = snapshot.configuredAPIKeyModelIDs
        autoCaptureEvalCases = snapshot.autoCaptureEvalCases
        evalGoldenCases = snapshot.evalGoldenCases
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    // MARK: - Мутации предпочтений профиля

    package func setThemeMode(_ mode: AppThemeMode) async {
        guard themeMode != mode else { return }
        let previous = themeMode
        themeMode = mode
        await persistOrRollback(restore: { self.themeMode = previous }) {
            try await self.port.saveThemeMode(mode)
        }
    }

    package func setLanguageCode(_ code: AppLanguageCode) async {
        guard languageCode != code else { return }
        let previous = languageCode
        languageCode = code
        await persistOrRollback(restore: { self.languageCode = previous }) {
            try await self.port.saveLanguageCode(code)
        }
    }

    package func setEngineeringMode(_ mode: AgentEngineeringMode) async {
        guard engineeringMode != mode else { return }
        let previous = engineeringMode
        engineeringMode = mode
        await persistOrRollback(restore: { self.engineeringMode = previous }) {
            try await self.port.saveEngineeringMode(mode)
        }
    }

    package func setContextGraphMode(_ mode: AgentContextGraphMode) async {
        guard contextGraphMode != mode else { return }
        let previous = contextGraphMode
        contextGraphMode = mode
        await persistOrRollback(restore: { self.contextGraphMode = previous }) {
            try await self.port.saveContextGraphMode(mode)
        }
    }

    package func setAPIRateLimitMode(_ mode: AgentAPIRateLimitMode) async {
        guard apiRateLimitMode != mode else { return }
        let previous = apiRateLimitMode
        apiRateLimitMode = mode
        await persistOrRollback(restore: { self.apiRateLimitMode = previous }) {
            try await self.port.saveAPIRateLimitMode(mode)
        }
    }

    package func setSandboxRoutingPolicy(_ policy: SandboxRoutingPolicy) async {
        guard policy != .preferMicroVM || ociImageStatus.isReady, sandboxRoutingPolicy != policy else { return }
        let previous = sandboxRoutingPolicy
        sandboxRoutingPolicy = policy
        await persistOrRollback(restore: { self.sandboxRoutingPolicy = previous }) {
            try await self.port.saveSandboxRoutingPolicy(policy)
        }
    }

    package func setAutoCleanScratch(_ isEnabled: Bool) async {
        guard autoCleanEmptyScratchSessions != isEnabled else { return }
        let previous = autoCleanEmptyScratchSessions
        autoCleanEmptyScratchSessions = isEnabled
        await persistOrRollback(restore: { self.autoCleanEmptyScratchSessions = previous }) {
            try await self.port.saveAutoCleanScratch(isEnabled)
        }
    }

    // MARK: - Внешние IDE

    package func setExternalIDE(_ selection: ExternalIDESelection?) async {
        guard externalIDE != selection else { return }
        let previous = externalIDE
        externalIDE = selection
        await persistOrRollback(restore: { self.externalIDE = previous }) {
            try await self.port.saveExternalIDE(selection)
        }
    }

    package func refreshInstalledIDEs() async {
        installedIDEs = await port.detectInstalledIDEs()
    }

    package func pickAndSelectCustomIDE() async {
        guard let picked = await port.pickCustomIDE() else { return }
        if !installedIDEs.contains(picked) {
            installedIDEs.append(picked)
        }
        await setExternalIDE(picked)
    }

    // MARK: - Каталог LLM-моделей и API-ключи

    package func updateModelCatalog(_ updatedCatalog: LLMModelCatalogConfiguration) async {
        let previous = modelCatalog
        modelCatalog = updatedCatalog
        await persistOrRollback(restore: { self.modelCatalog = previous }) {
            try await self.port.saveModelCatalog(updatedCatalog)
        }
    }

    package func upsertModel(_ descriptor: LLMModelDescriptor, apiKey: String? = nil) async {
        var resolvedDescriptor = descriptor
        let trimmedKey = apiKey?.trimmedNonEmpty
        var nextCatalog = modelCatalog
        if resolvedDescriptor.isDefault {
            for index in nextCatalog.models.indices {
                nextCatalog.models[index].isDefault = (nextCatalog.models[index].id == resolvedDescriptor.id)
            }
        }
        if let existingIndex = nextCatalog.models.firstIndex(where: { $0.id == resolvedDescriptor.id }) {
            let existing = nextCatalog.models[existingIndex]
            let requiresProbe = ModelReadinessProjection.requiresReadinessProbe(
                existing: existing,
                draftProvider: resolvedDescriptor.provider,
                draftModelID: resolvedDescriptor.modelIdentifier,
                draftRole: resolvedDescriptor.recommendedTag,
                hasNewAPIKey: trimmedKey != nil
            )
            if resolvedDescriptor.readinessPassport == nil, !requiresProbe {
                resolvedDescriptor.readinessPassport = ModelReadinessProjection.validPassport(for: existing)
            }
            nextCatalog.models[existingIndex] = resolvedDescriptor
        } else {
            nextCatalog.models.append(resolvedDescriptor)
        }
        await updateModelCatalog(nextCatalog)

        if let trimmedKey {
            await saveAPIKey(trimmedKey, forModelID: resolvedDescriptor.id)
        }
    }

    package func deleteModel(id: UUID) async {
        var nextCatalog = modelCatalog
        nextCatalog.models.removeAll { $0.id == id }
        await updateModelCatalog(nextCatalog)
        if configuredAPIKeyModelIDs.contains(id) {
            await deleteAPIKey(forModelID: id)
        }
    }

    package func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) async {
        guard let trimmed = apiKey.trimmedNonEmpty else { return }
        lastErrorMessage = nil
        do {
            try await port.saveAPIKey(modelID, trimmed)
            configuredAPIKeyModelIDs.insert(modelID)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func deleteAPIKey(forModelID modelID: UUID) async {
        lastErrorMessage = nil
        do {
            try await port.deleteAPIKey(modelID)
            configuredAPIKeyModelIDs.remove(modelID)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func refreshAPIKeyStatus(forModelID modelID: UUID) async -> Bool {
        let exists = await port.hasAPIKey(modelID)
        if exists {
            configuredAPIKeyModelIDs.insert(modelID)
        } else {
            configuredAPIKeyModelIDs.remove(modelID)
        }
        return exists
    }

    func persistOrRollback(
        restore: () -> Void,
        operation: () async throws -> Void
    ) async {
        lastErrorMessage = nil
        do {
            try await operation()
        } catch {
            restore()
            lastErrorMessage = formatError(error)
        }
    }

    package static func previewMock() -> SettingsStore {
        SettingsStore(initialSnapshot: .previewSample, port: .previewMock)
    }
}
