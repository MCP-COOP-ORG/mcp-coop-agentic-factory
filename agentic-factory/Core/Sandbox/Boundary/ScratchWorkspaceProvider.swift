//
//  ScratchWorkspaceProvider.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Провайдер изолированных эфемерных рабочих областей (Scratch 0o700) для разговоров вне папок проекта и их безопасного повышения до папки проекта (AC-1 / Zero-Trust Scratch Mode / Sendable)
//

import Foundation

/// Сервис подготовки изолированных `Scratch`-директорий с POSIX-правами `0o700`
/// внутри `~/.mcp-coop/sandbox/scratch` и миграции наработанных артефактов в постоянную папку проекта (`AC-1`).
nonisolated public struct ScratchWorkspaceProvider: ScratchWorkspaceProviding, Sendable {
    /// Базовая директория хранения всех `Scratch`-сессий (`~/.mcp-coop/sandbox/scratch`).
    public let baseSupportDirectoryURL: URL
    private let shouldBootstrapDefaultProfileHierarchy: Bool

    public init(baseSupportDirectoryURL: URL? = nil) {
        self.baseSupportDirectoryURL = baseSupportDirectoryURL ?? SandboxTokens.scratchRootURL()
        self.shouldBootstrapDefaultProfileHierarchy = (baseSupportDirectoryURL == nil)
    }

    /// Создаёт изолированную директорию `<baseSupportDirectoryURL>/<sessionID>` с правами `0o700`
    /// и вложенный каталог `.sandbox-home` (`0o700`), возвращая паспорт `WorkspaceAuthority` (`AC-1`).
    public func provisionScratchWorkspace(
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
    /// и возвращает обновлённый `WorkspaceAuthority` с полномочиями проектной рабочей области (`AC-1`).
    public func promoteScratchToProject(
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

    /// Удаляет директорию `Scratch`-сессии `<baseSupportDirectoryURL>/<sessionID>`, только если сессия находится в режиме `.scratch`
    /// и внутри неё нет ни одного пользовательского файла (кроме служебной пустой папки `.sandbox-home`).
    /// Возвращает `true`, если пустая папка была удалена.
    @discardableResult
    public func cleanupEmptyScratchDirectoryIfNeeded(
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

            let sandboxHomeURL = rootURL.appendingPathComponent(SandboxTokens.sandboxHomeSubfolderName, isDirectory: true)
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
