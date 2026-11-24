// ABOUTME: Domain/Contracts/PlatformAndProfileContracts.swift
// ROLE: Протокольные контракты хранилища профиля пользователя, системной интеграции macOS и сканера графа контекста.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI, обращения к AppStrings и привязка AppProfileStoring к @MainActor.
// CONTEXT: Модуль Domain (Contracts) пакета AgenticFactoryKit.

package import Foundation

// MARK: - Хранилище профиля настроек приложения

/// Потокобезопасный контракт хранилища пользовательского профиля без привязки к `@MainActor` (позволяет фоновым хукам
/// проверять `isHookDigestTrusted(_:)` напрямую).
package protocol AppProfileStoring: AnyObject, Sendable {
    var themeMode: AppThemeMode { get set }
    var languageCode: AppLanguageCode { get set }
    var engineeringMode: AgentEngineeringMode { get set }
    var contextGraphMode: AgentContextGraphMode { get set }
    var apiRateLimitMode: AgentAPIRateLimitMode { get set }
    var sandboxRoutingPolicy: SandboxRoutingPolicy { get set }
    var sandboxResourceQuota: SandboxResourceQuota { get set }
    var projectSecurityPolicy: ProjectSecurityPolicy { get set }
    var lastActiveSessionID: UUID? { get set }
    var autoCleanEmptyScratchSessions: Bool { get set }
    var externalIDE: ExternalIDESelection? { get set }
}

package extension AppProfileStoring {
    var themeType: AppThemeMode {
        get { themeMode }
        set { themeMode = newValue }
    }

    var language: AppLanguageCode {
        get { languageCode }
        set { languageCode = newValue }
    }

    var externalIDE: ExternalIDESelection? {
        get { nil }
        set { _ = newValue }
    }

    var engineeringMode: AgentEngineeringMode {
        get { .graph }
        set { _ = newValue }
    }

    var contextGraphMode: AgentContextGraphMode {
        get { .enabled }
        set { _ = newValue }
    }

    var apiRateLimitMode: AgentAPIRateLimitMode {
        get { .unlimited }
        set { _ = newValue }
    }

    var sandboxRoutingPolicy: SandboxRoutingPolicy {
        get { .autoHybrid }
        set { _ = newValue }
    }

    var sandboxResourceQuota: SandboxResourceQuota {
        get { .defaultValue }
        set { _ = newValue }
    }

    var projectSecurityPolicy: ProjectSecurityPolicy {
        get { .defaultValue }
        set { _ = newValue }
    }
}

// MARK: - Контракт системной интеграции рабочей области macOS

/// Изолирует вызовы системных диалогов, Finder, буфера обмена и запуска внешних IDE от презентационного слоя и ядра.
@MainActor
package protocol WorkspaceSystemIntegrating: Sendable {
    /// Открывает диалог выбора директории проекта с опциональными локализованными заголовками.
    func pickProjectDirectory(title: String?, prompt: String?) -> URL?

    /// Открывает диалог прикрепления контекстных файлов или изображений без автоматического раскрытия симлинков.
    func pickContextFiles(mode: PromptContextAttachmentMode, title: String?, prompt: String?) -> [URL]

    /// Активирует `Finder` и выделяет целевой файл или папку.
    func revealInFinder(url: URL)

    /// Помещает текстовую строку в системный буфер обмена.
    func copyToPasteboard(_ text: String)

    /// Обнаруживает установленные в системе известные внешние среды разработки (`KnownExternalIDE`).
    func detectInstalledIDEs() -> [ExternalIDESelection]

    /// Открывает диалог выбора `.app`-бандла произвольной внешней IDE.
    func pickExternalIDEApplication(title: String?, prompt: String?) -> ExternalIDESelection?

    /// Запускает внешнюю IDE для открытия указанного файла или директории.
    @discardableResult
    func openInExternalIDE(targetURL: URL, ide: ExternalIDESelection) -> Bool

    /// Открывает узел графа контекста через Deep Link `obsidian://` с фолбэком на показ в `Finder`.
    func openInObsidianOrFinder(canonicalFilePath: String)

    /// Открывает канонический файл харнесса в редакторе или Finder.
    func openHarnessFile(canonicalFilePath: String)
}

package extension WorkspaceSystemIntegrating {
    func pickProjectDirectory() -> URL? {
        pickProjectDirectory(title: nil, prompt: nil)
    }

    func pickContextFiles(mode: PromptContextAttachmentMode) -> [URL] {
        pickContextFiles(mode: mode, title: nil, prompt: nil)
    }

    func pickContextFiles(mode: PromptContextAttachmentMode, title: String?, prompt: String?) -> [URL] {
        []
    }

    func detectInstalledIDEs() -> [ExternalIDESelection] {
        []
    }

    func pickExternalIDEApplication() -> ExternalIDESelection? {
        pickExternalIDEApplication(title: nil, prompt: nil)
    }

    func pickExternalIDEApplication(title: String?, prompt: String?) -> ExternalIDESelection? {
        nil
    }

    @discardableResult
    func openInExternalIDE(targetURL: URL, ide: ExternalIDESelection) -> Bool {
        false
    }

    func openInObsidianOrFinder(canonicalFilePath: String) {}

    func openHarnessFile(canonicalFilePath: String) {}
}

// MARK: - Контракт сканера графа контекста рабочей области

/// Контракт сборки и валидации in-memory графа контекста `.context/`.
package protocol WorkspaceContextGraphScanning: Sendable {
    func scanContextGraph(workspaceAuthority: WorkspaceAuthority?) -> ContextGraphSnapshot
    func scanContextGraph(projectRootURL: URL) -> ContextGraphSnapshot
}

package extension WorkspaceContextGraphScanning {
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
