// ABOUTME: EngineSandbox/Boundary/ScratchWorkspaceProvider.swift
// ROLE: Подготовка изолированных эфемерных Scratch-директорий (0o700), промоушен в папку проекта и уборка пустых сессий.
// BOUNDARIES: nonisolated; запрещены сетевые операции, запуск процессов и импорты UI-фреймворков.
// CONTEXT: Управляет жизненным циклом временных рабочих областей для AppComposition и EngineRuntime при работе без открытого проекта.

package import Domain
package import Foundation

/// Сервис подготовки изолированных `Scratch`-директорий с POSIX-правами `0o700`
/// внутри `~/.mcp-coop/sandbox/scratch` и миграции наработанных артефактов в постоянную папку проекта.
package struct ScratchWorkspaceProvider: Sendable {
    /// Базовая директория хранения всех `Scratch`-сессий (`~/.mcp-coop/sandbox/scratch`).
    package let baseSupportDirectoryURL: URL
    private let shouldBootstrapDefaultProfileHierarchy: Bool

    package init(baseSupportDirectoryURL: URL? = nil) {
        self.baseSupportDirectoryURL = baseSupportDirectoryURL ?? SandboxTokens.scratchRootURL()
        self.shouldBootstrapDefaultProfileHierarchy = (baseSupportDirectoryURL == nil)
    }

    /// Создаёт изолированную директорию `<baseSupportDirectoryURL>/<sessionID>` с правами `0o700`
    /// и вложенный каталог `.sandbox-home` (`0o700`), возвращая паспорт `WorkspaceAuthority`.
    package func provisionScratchWorkspace(
        sessionID: UUID = UUID()
    ) throws(SandboxExecutionError) -> WorkspaceAuthority {
        let fileManager = FileManager.default
        let sessionDirectoryURL = baseSupportDirectoryURL
            .appendingPathComponent(sessionID.uuidString, isDirectory: true)
        let sandboxHomeURL = sessionDirectoryURL
            .appendingPathComponent(SandboxTokens.sandboxHomeSubfolderName, isDirectory: true)

        do {
            if shouldBootstrapDefaultProfileHierarchy {
                try SandboxTokens.bootstrapUserProfileHierarchy(using: fileManager)
            }
            try SandboxTokens.ensureOwnerOnlyDirectory(at: baseSupportDirectoryURL, using: fileManager)
            try SandboxTokens.ensureOwnerOnlyDirectory(at: sessionDirectoryURL, using: fileManager)
            try SandboxTokens.ensureOwnerOnlyDirectory(at: sandboxHomeURL, using: fileManager)
        } catch {
            throw .scratchDirectoryCreationFailed(reason: error.localizedDescription)
        }

        return WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: sessionDirectoryURL
        )
    }

    /// Переносит нескрытые файлы из `Scratch`-папки в выбранную папку проекта `targetProjectURL`
    /// и возвращает обновлённый `WorkspaceAuthority` с полномочиями проектной рабочей области.
    package func promoteScratchToProject(
        authority: WorkspaceAuthority,
        targetProjectURL: URL,
        bookmarkData: Data? = nil
    ) throws(SandboxExecutionError) -> WorkspaceAuthority {
        let fileManager = FileManager.default
        let sourceRootURL = authority.rootDirectoryURL

        do {
            try fileManager.createDirectory(
                at: targetProjectURL,
                withIntermediateDirectories: true
            )
            let canonicalTargetURL = targetProjectURL.resolvingSymlinksInPath().standardizedFileURL

            if sourceRootURL.path != canonicalTargetURL.path,
               fileManager.fileExists(atPath: sourceRootURL.path) {
                let items = try fileManager.contentsOfDirectory(
                    at: sourceRootURL,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
                for itemURL in items {
                    let destinationURL = canonicalTargetURL
                        .appendingPathComponent(itemURL.lastPathComponent)
                    if !fileManager.fileExists(atPath: destinationURL.path) {
                        try fileManager.copyItem(at: itemURL, to: destinationURL)
                    }
                }
            }
        } catch {
            throw .scratchDirectoryCreationFailed(reason: error.localizedDescription)
        }

        return WorkspaceAuthority(
            sessionID: authority.sessionID,
            mode: .projectFolder(bookmarkData: bookmarkData, displayPath: targetProjectURL.path),
            rootDirectoryURL: targetProjectURL,
            capabilities: .defaultProjectCapabilities,
            isWorkspaceTrusted: false
        )
    }

    /// Удаляет директорию `Scratch`-сессии, только если сессия находится в режиме `.scratch`
    /// и внутри неё нет ни одного пользовательского файла (кроме служебной пустой папки `.sandbox-home`).
    @discardableResult
    package func cleanupEmptyScratchDirectoryIfNeeded(
        for authority: WorkspaceAuthority
    ) -> Bool {
        guard authority.mode.isScratch else {
            return false
        }
        let fileManager = FileManager.default
        let rootURL = authority.rootDirectoryURL
        guard fileManager.fileExists(atPath: rootURL.path) else {
            return false
        }

        do {
            let visibleItems = try fileManager.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            guard visibleItems.isEmpty else {
                return false
            }

            let allItems = try fileManager.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: nil,
                options: []
            )
            for itemURL in allItems where itemURL.lastPathComponent != SandboxTokens.sandboxHomeSubfolderName {
                return false
            }

            let sandboxHomeURL = rootURL.appendingPathComponent(
                SandboxTokens.sandboxHomeSubfolderName,
                isDirectory: true
            )
            if fileManager.fileExists(atPath: sandboxHomeURL.path) {
                let homeItems = try fileManager.contentsOfDirectory(
                    at: sandboxHomeURL,
                    includingPropertiesForKeys: nil,
                    options: []
                )
                guard homeItems.isEmpty else {
                    return false
                }
            }

            try fileManager.removeItem(at: rootURL)
            return true
        } catch {
            return false
        }
    }
}
