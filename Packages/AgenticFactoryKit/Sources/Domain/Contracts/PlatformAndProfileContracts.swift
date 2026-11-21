// ABOUTME: Domain/Contracts/PlatformAndProfileContracts.swift
// ROLE: Протокольные контракты хранилища профиля пользователя, системной интеграции macOS и сканера графа контекста.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI, обращения к AppStrings и привязка AppProfileStoring к @MainActor.
// CONTEXT: Модуль Domain (Contracts) пакета AgenticFactoryKit.

package import Foundation

// MARK: - Хранилище профиля настроек приложения

/// Потокобезопасный контракт хранилища пользовательского профиля без привязки к `@MainActor` (позволяет фоновым хукам
/// проверять `isHookDigestTrusted(_:)` напрямую).
package protocol AppProfileStoring: AnyObject, Sendable {
    // periphery:ignore
    var themeMode: AppThemeMode { get set }
    var languageCode: AppLanguageCode { get set }
    // periphery:ignore
    var engineeringMode: AgentEngineeringMode { get set }
    // periphery:ignore
    var contextGraphMode: AgentContextGraphMode { get set }
    // periphery:ignore
    var apiRateLimitMode: AgentAPIRateLimitMode { get set }
    // periphery:ignore
    var sandboxRoutingPolicy: SandboxRoutingPolicy { get set }
    // periphery:ignore
    var trustedHookDigests: Set<String> { get set }
    // periphery:ignore
    var lastActiveSessionID: UUID? { get set }
    // periphery:ignore
    var autoCleanEmptyScratchSessions: Bool { get set }
    // periphery:ignore
    var externalIDE: ExternalIDESelection? { get set }

    // periphery:ignore
    func isHookDigestTrusted(_ sha256Hex: String) -> Bool
    // periphery:ignore
    func trustHookDigest(_ sha256Hex: String)
    // periphery:ignore
    func resetToDefaults()
}

package extension AppProfileStoring {
    // periphery:ignore
    var themeType: AppThemeMode {
        get { themeMode }
        set { themeMode = newValue }
    }

    // periphery:ignore
    var language: AppLanguageCode {
        get { languageCode }
        set { languageCode = newValue }
    }

    // periphery:ignore
    var externalIDE: ExternalIDESelection? {
        get { nil }
        set { _ = newValue }
    }

    // periphery:ignore
    var engineeringMode: AgentEngineeringMode {
        get { .graph }
        set { _ = newValue }
    }

    // periphery:ignore
    var contextGraphMode: AgentContextGraphMode {
        get { .enabled }
        set { _ = newValue }
    }

    // periphery:ignore
    var apiRateLimitMode: AgentAPIRateLimitMode {
        get { .unlimited }
        set { _ = newValue }
    }

    // periphery:ignore
    var sandboxRoutingPolicy: SandboxRoutingPolicy {
        get { .autoHybrid }
        set { _ = newValue }
    }
}

// MARK: - Контракт системной интеграции рабочей области macOS

/// Изолирует вызовы системных диалогов, Finder, буфера обмена и запуска внешних IDE от презентационного слоя и ядра.
@MainActor
package protocol WorkspaceSystemIntegrating: Sendable {
    /// Открывает диалог выбора директории проекта с опциональными локализованными заголовками.
    // periphery:ignore
    func pickProjectDirectory(title: String?, prompt: String?) -> URL?

    /// Открывает диалог прикрепления контекстных файлов или изображений без автоматического раскрытия симлинков.
    // periphery:ignore
    func pickContextFiles(mode: PromptContextAttachmentMode, title: String?, prompt: String?) -> [URL]

    /// Активирует `Finder` и выделяет целевой файл или папку.
    // periphery:ignore
    func revealInFinder(url: URL)

    /// Помещает текстовую строку в системный буфер обмена.
    // periphery:ignore
    func copyToPasteboard(_ text: String)

    /// Обнаруживает установленные в системе известные внешние среды разработки (`KnownExternalIDE`).
    // periphery:ignore
    func detectInstalledIDEs() -> [ExternalIDESelection]

    /// Открывает диалог выбора `.app`-бандла произвольной внешней IDE.
    // periphery:ignore
    func pickExternalIDEApplication(title: String?, prompt: String?) -> ExternalIDESelection?

    /// Запускает внешнюю IDE для открытия указанного файла или директории.
    // periphery:ignore
    @discardableResult
    func openInExternalIDE(targetURL: URL, ide: ExternalIDESelection) -> Bool

    /// Открывает узел графа контекста через Deep Link `obsidian://` с фолбэком на показ в `Finder`.
    // periphery:ignore
    func openInObsidianOrFinder(canonicalFilePath: String)
}

package extension WorkspaceSystemIntegrating {
    // periphery:ignore
    func pickProjectDirectory() -> URL? {
        pickProjectDirectory(title: nil, prompt: nil)
    }

    // periphery:ignore
    func pickContextFiles(mode: PromptContextAttachmentMode) -> [URL] {
        pickContextFiles(mode: mode, title: nil, prompt: nil)
    }

    // periphery:ignore
    func pickContextFiles(mode: PromptContextAttachmentMode, title: String?, prompt: String?) -> [URL] {
        []
    }

    // periphery:ignore
    func detectInstalledIDEs() -> [ExternalIDESelection] {
        []
    }

    // periphery:ignore
    func pickExternalIDEApplication() -> ExternalIDESelection? {
        pickExternalIDEApplication(title: nil, prompt: nil)
    }

    // periphery:ignore
    func pickExternalIDEApplication(title: String?, prompt: String?) -> ExternalIDESelection? {
        nil
    }

    // periphery:ignore
    @discardableResult
    func openInExternalIDE(targetURL: URL, ide: ExternalIDESelection) -> Bool {
        false
    }

    // periphery:ignore
    func openInObsidianOrFinder(canonicalFilePath: String) {}
}

// MARK: - Контракт сканера графа контекста рабочей области

/// Контракт сборки и валидации in-memory графа контекста `.context/`.
package protocol WorkspaceContextGraphScanning: Sendable {
    // periphery:ignore
    func scanContextGraph(workspaceAuthority: WorkspaceAuthority?) -> ContextGraphSnapshot
    // periphery:ignore
    func scanContextGraph(projectRootURL: URL) -> ContextGraphSnapshot
}

package extension WorkspaceContextGraphScanning {
    // periphery:ignore
    func scanContextGraph(workspaceAuthority: WorkspaceAuthority?) -> ContextGraphSnapshot {
        guard let authority = workspaceAuthority, !authority.mode.isScratch else {
            return .empty
        }
        return scanContextGraph(projectRootURL: authority.projectRootDirectoryURL)
    }
}

package extension ContextGraphTokens {
    /// Формирует канонический Deep Link `obsidian://open?path=...` для абсолютного пути файла узла контекста.
    static func obsidianOpenURL(forCanonicalFilePath path: String) -> URL? {
        guard !path.isEmpty,
              let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        return URL(string: "\(obsidianOpenURLPrefix)\(encoded)")
    }
}
