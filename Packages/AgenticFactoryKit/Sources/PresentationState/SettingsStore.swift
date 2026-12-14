// ABOUTME: PresentationState/SettingsStore.swift
// ROLE: Реактивный стор пользовательских настроек профиля, каталога LLM-моделей, IDE и статусов API-ключей.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*, прямой доступ к UserDefaults или Keychain.
// CONTEXT: Главный стор настроек верстака, связывающий параметры моделей, ключи и тему оформления с FeatureSettings.

package import Domain
package import Foundation
package import Observation

/// Реактивный стор настроек профиля, каталога LLM-моделей, ключей доступа и интеграции с IDE.
@Observable
package final class SettingsStore {
    package private(set) var themeMode: AppThemeMode
    package private(set) var lightThemeVariant: AppLightThemeVariant
    package private(set) var darkThemeVariant: AppDarkThemeVariant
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
    package internal(set) var latestABGuardResult: HarnessABGuardResult?
    package internal(set) var isRunningABGuard: Bool = false
    package internal(set) var baselinePromotedAt: Date?
    package internal(set) var keyboardShortcuts: KeyboardShortcutConfiguration
    package internal(set) var appUpdateStatus: AppUpdateStatus
    package internal(set) var appUpdatePreferences: AppUpdatePreferences
    package let currentAppVersion: AppUpdateCurrentVersion

    @ObservationIgnored let port: SettingsActionPort
    @ObservationIgnored let updatePort: AppUpdateActionPort
    @ObservationIgnored package let feedbackPort: FeedbackActionPort
    @ObservationIgnored let formatError: PresentationErrorFormatter

    package var models: [LLMModelDescriptor] {
        modelCatalog.models
    }

    package init(
        initialSnapshot: SettingsSnapshot = .empty,
        port: SettingsActionPort = .noop,
        updatePort: AppUpdateActionPort = .noop,
        feedbackPort: FeedbackActionPort = .noop,
        initialUpdatePreferences: AppUpdatePreferences = .defaultValue,
        currentAppVersion: AppUpdateCurrentVersion = .current(),
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.themeMode = initialSnapshot.themeMode
        self.lightThemeVariant = initialSnapshot.lightThemeVariant
        self.darkThemeVariant = initialSnapshot.darkThemeVariant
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
        self.keyboardShortcuts = initialSnapshot.keyboardShortcuts
        self.appUpdateStatus = .idle
        self.appUpdatePreferences = initialUpdatePreferences
        self.currentAppVersion = currentAppVersion
        self.port = port
        self.updatePort = updatePort
        self.feedbackPort = feedbackPort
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
        lightThemeVariant = snapshot.lightThemeVariant
        darkThemeVariant = snapshot.darkThemeVariant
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
        keyboardShortcuts = snapshot.keyboardShortcuts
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

    package func setLightThemeVariant(_ variant: AppLightThemeVariant) async {
        guard lightThemeVariant != variant else { return }
        let previous = lightThemeVariant
        lightThemeVariant = variant
        await persistOrRollback(restore: { self.lightThemeVariant = previous }) {
            try await self.port.saveLightThemeVariant(variant)
        }
    }

    package func setDarkThemeVariant(_ variant: AppDarkThemeVariant) async {
        guard darkThemeVariant != variant else { return }
        let previous = darkThemeVariant
        darkThemeVariant = variant
        await persistOrRollback(restore: { self.darkThemeVariant = previous }) {
            try await self.port.saveDarkThemeVariant(variant)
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

    package func upsertModel(
        _ descriptor: LLMModelDescriptor,
        apiKey: String? = nil,
        preserveValidReadinessPassport: Bool = true
    ) async {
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
            if preserveValidReadinessPassport, resolvedDescriptor.readinessPassport == nil, !requiresProbe {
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
            if var model = modelCatalog.models.first(where: { $0.id == modelID }),
               model.readinessPassport != nil {
                model.readinessPassport = nil
                model.updatedAt = Date()
                await upsertModel(model, preserveValidReadinessPassport: false)
            }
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

    // MARK: - Автообновления приложения

    /// Применяет новый статус движка обновлений из потока `SparkleUpdateEngine`.
    package func applyAppUpdateStatus(_ status: AppUpdateStatus) {
        appUpdateStatus = status
    }

    /// Инициирует ручную проверку обновлений из меню `MCP COOP` или карточки в Настройках.
    package func checkForAppUpdates() async {
        guard !appUpdateStatus.isBusy else { return }
        appUpdateStatus = .checking
        await updatePort.checkForUpdates()
    }

    /// Запускает установку и перезапуск приложения для уже загруженного в фоне обновления.
    package func installReadyAppUpdate() async {
        guard case let .readyToInstall(release) = appUpdateStatus else { return }
        appUpdateStatus = .installing(release)
        await updatePort.installReadyUpdate()
    }

    /// Запускает загрузку найденного обновления, когда фоновая автозагрузка выключена.
    package func downloadAvailableAppUpdate() async {
        guard case let .available(release) = appUpdateStatus else { return }
        appUpdateStatus = .downloading(release, progress: nil)
        await updatePort.downloadAvailableUpdate()
    }

    /// Откладывает установку текущего обновления до следующей сессии без пропуска версии.
    package func dismissAppUpdate() async {
        await updatePort.dismissUpdate()
        if appUpdateStatus.showsToolbarPill {
            appUpdateStatus = .idle
        }
    }

    /// Пропускает текущую предложенную версию в Sparkle.
    package func skipAppUpdate() async {
        await updatePort.skipUpdate()
        if appUpdateStatus.showsToolbarPill {
            appUpdateStatus = .idle
        }
    }

    /// Обновляет предпочтения автообновлений (автопроверка, фоновая загрузка, канал Beta/Stable).
    package func setAppUpdatePreferences(_ preferences: AppUpdatePreferences) async {
        guard appUpdatePreferences != preferences else { return }
        appUpdatePreferences = preferences
        await updatePort.applyPreferences(preferences)
    }

    /// Открывает локализованную страницу истории изменений на сайте `mcpcoop.org`.
    package func openAppChangelog(preferredLanguages: [String] = Locale.preferredLanguages) async {
        let targetURL = appUpdateStatus.activeRelease?.changelogURL
            ?? AppUpdateConstants.changelogURL(for: languageCode, preferredLanguages: preferredLanguages)
        guard let targetURL else { return }
        await updatePort.openChangelog(targetURL)
    }
}
