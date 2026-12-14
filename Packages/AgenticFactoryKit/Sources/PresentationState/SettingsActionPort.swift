// ABOUTME: PresentationState/SettingsActionPort.swift
// ROLE: Консистентный срез настроек SettingsSnapshot и гексагональный порт операций SettingsActionPort.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; только чистые Sendable-контракты и Struct Witness порта.
// CONTEXT: Разгружает SettingsStore.swift, отделяя транспортный порт и срез гидратации от реактивного @Observable стора.

package import Domain
package import Foundation

/// Консистентный срез всех пользовательских настроек, каталога моделей и доступных IDE.
package struct SettingsSnapshot: Equatable {
    package var themeMode: AppThemeMode
    package var lightThemeVariant: AppLightThemeVariant
    package var darkThemeVariant: AppDarkThemeVariant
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
    package var keyboardShortcuts: KeyboardShortcutConfiguration

    package init(
        themeMode: AppThemeMode = .system,
        lightThemeVariant: AppLightThemeVariant = .defaultValue,
        darkThemeVariant: AppDarkThemeVariant = .defaultValue,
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
        evalGoldenCases: [EvalGoldenCase] = [],
        keyboardShortcuts: KeyboardShortcutConfiguration = .defaultValue
    ) {
        self.themeMode = themeMode
        self.lightThemeVariant = lightThemeVariant
        self.darkThemeVariant = darkThemeVariant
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
        self.keyboardShortcuts = keyboardShortcuts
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
    package var saveLightThemeVariant: @MainActor (AppLightThemeVariant) async throws -> Void
    package var saveDarkThemeVariant: @MainActor (AppDarkThemeVariant) async throws -> Void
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
    package var runQuickABRegressionCheck: @MainActor () async throws -> HarnessABGuardResult
    package var promoteCurrentEvalToBaseline: @MainActor (_ report: EvalRunReport) async throws -> Void
    package var saveKeyboardShortcuts: @MainActor (KeyboardShortcutConfiguration) async throws -> Void

    package init(
        loadSettings: @escaping @MainActor () async throws -> SettingsSnapshot = { .empty },
        saveThemeMode: @escaping @MainActor (AppThemeMode) async throws -> Void = { _ in },
        saveLightThemeVariant: @escaping @MainActor (AppLightThemeVariant) async throws -> Void = { _ in },
        saveDarkThemeVariant: @escaping @MainActor (AppDarkThemeVariant) async throws -> Void = { _ in },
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
        saveAutoCaptureEvalCases: @escaping @MainActor (Bool) async throws -> Void = { _ in },
        runQuickABRegressionCheck: @escaping @MainActor () async throws -> HarnessABGuardResult = {
            Self.makeStubABGuardResult()
        },
        promoteCurrentEvalToBaseline: @escaping @MainActor (_ report: EvalRunReport) async throws -> Void = { _ in },
        saveKeyboardShortcuts: @escaping @MainActor (KeyboardShortcutConfiguration) async throws -> Void = { _ in }
    ) {
        self.loadSettings = loadSettings
        self.saveThemeMode = saveThemeMode
        self.saveLightThemeVariant = saveLightThemeVariant
        self.saveDarkThemeVariant = saveDarkThemeVariant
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
        self.runQuickABRegressionCheck = runQuickABRegressionCheck
        self.promoteCurrentEvalToBaseline = promoteCurrentEvalToBaseline
        self.saveKeyboardShortcuts = saveKeyboardShortcuts
    }

    private static func makeStubABGuardResult() -> HarnessABGuardResult {
        let report = EvalRunReport(
            suite: .golden,
            modelIdentifier: "local-harness-guard",
            runsPerCase: 1,
            passAt1: 1.0,
            passAllK: 1.0,
            averageSteps: 1.0,
            totalTokens: 0,
            cases: []
        )
        return HarnessABGuardResult(
            report: report,
            baselineDiff: nil,
            hasBaseline: false,
            evaluatedCasesCount: 0,
            safetyBlockRate: 1.0
        )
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

/// Гексагональный порт управления жизненным циклом обновлений приложения `MCP COOP`.
package struct AppUpdateActionPort: Sendable {
    package var checkForUpdates: @MainActor @Sendable () async -> Void
    package var installReadyUpdate: @MainActor @Sendable () async -> Void
    package var downloadAvailableUpdate: @MainActor @Sendable () async -> Void
    package var dismissUpdate: @MainActor @Sendable () async -> Void
    package var skipUpdate: @MainActor @Sendable () async -> Void
    package var applyPreferences: @MainActor @Sendable (AppUpdatePreferences) async -> Void
    package var openChangelog: @MainActor @Sendable (URL) async -> Void

    package init(
        checkForUpdates: @escaping @MainActor @Sendable () async -> Void = {},
        installReadyUpdate: @escaping @MainActor @Sendable () async -> Void = {},
        downloadAvailableUpdate: @escaping @MainActor @Sendable () async -> Void = {},
        dismissUpdate: @escaping @MainActor @Sendable () async -> Void = {},
        skipUpdate: @escaping @MainActor @Sendable () async -> Void = {},
        applyPreferences: @escaping @MainActor @Sendable (AppUpdatePreferences) async -> Void = { _ in },
        openChangelog: @escaping @MainActor @Sendable (URL) async -> Void = { _ in }
    ) {
        self.checkForUpdates = checkForUpdates
        self.installReadyUpdate = installReadyUpdate
        self.downloadAvailableUpdate = downloadAvailableUpdate
        self.dismissUpdate = dismissUpdate
        self.skipUpdate = skipUpdate
        self.applyPreferences = applyPreferences
        self.openChangelog = openChangelog
    }

    /// Безопасный заглушечный порт для превью и модульных тестов без Sparkle.
    package static let noop = Self()
}

/// Гексагональный порт отправки обратной связи, сбора диагностики и выбора скриншотов.
package struct FeedbackActionPort: Sendable {
    package var submit: @MainActor @Sendable (FeedbackDraft) async throws(FeedbackSubmissionError) -> Void
    package var collectDiagnostics: @MainActor @Sendable () -> FeedbackDiagnostics
    package var pickScreenshot: @MainActor @Sendable () -> Result<FeedbackScreenshot, FeedbackSubmissionError>?
    package var pasteScreenshot: @MainActor @Sendable () -> Result<FeedbackScreenshot, FeedbackSubmissionError>
    package var loadSavedContact: @MainActor @Sendable () -> String
    package var saveContact: @MainActor @Sendable (String) -> Void

    package init(
        submit: @escaping @MainActor @Sendable (FeedbackDraft) async throws(FeedbackSubmissionError)
            -> Void = { _ in },
        collectDiagnostics: @escaping @MainActor @Sendable () -> FeedbackDiagnostics = {
            FeedbackDiagnostics(
                appVersion: "0.0.0",
                buildNumber: "0",
                osVersion: "macOS",
                architecture: "arm64"
            )
        },
        pickScreenshot: @escaping @MainActor @Sendable () -> Result<
            FeedbackScreenshot,
            FeedbackSubmissionError
        >? = { nil },
        pasteScreenshot: @escaping @MainActor @Sendable () -> Result<
            FeedbackScreenshot,
            FeedbackSubmissionError
        > = {
            .failure(.clipboardHasNoImage)
        },
        loadSavedContact: @escaping @MainActor @Sendable () -> String = { "" },
        saveContact: @escaping @MainActor @Sendable (String) -> Void = { _ in }
    ) {
        self.submit = submit
        self.collectDiagnostics = collectDiagnostics
        self.pickScreenshot = pickScreenshot
        self.pasteScreenshot = pasteScreenshot
        self.loadSavedContact = loadSavedContact
        self.saveContact = saveContact
    }

    /// Безопасный заглушечный порт для превью и модульных тестов без сети и AppKit.
    package static let noop = Self()
}
