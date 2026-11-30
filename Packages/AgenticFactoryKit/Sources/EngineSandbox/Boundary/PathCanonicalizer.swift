// ABOUTME: EngineSandbox/Boundary/PathCanonicalizer.swift
// ROLE: Канонизация файловых путей, блокировка симлинк-побегов и защита критических путей ProtectedPathPolicy от модификации.
// BOUNDARIES: nonisolated; запрещены запуск подпроцессов, чтение/запись содержимого файлов и платформенные UI-фреймворки.
// CONTEXT: Базовый барьер файловой безопасности для WorkspaceSafeFileWalker, WorkspaceChangesScanner, WorkspaceChangesRevertService и инструментов EngineRuntime.

package import Domain
package import Foundation

/// Канонизатор путей и страж границ рабочей области (Zero-Trust Boundary).
/// Предотвращает обход каталогов (`../../`), побеги через символические ссылки (`Symlink Escape`)
/// и запись в защищённые пути (`.git/hooks`, `.git/config`, `.agents`, `.env*` — `CVE-2026-48124`).
package struct PathCanonicalizer: Sendable {
    package init() {}

    /// Разрешает символические ссылки, канонизирует путь и проверяет допустимость операции `intent` внутри `authority`.
    package func validatePath(
        _ candidateURL: URL,
        intent: WorkspaceAccessIntent,
        authority: WorkspaceAuthority
    ) throws(SandboxExecutionError) -> URL {
        try validateCapability(for: intent, authority: authority)

        let canonicalRoot = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let resolvedCandidate = try resolveCanonicalURL(candidateURL)

        guard SandboxTokens.isSubpath(resolvedCandidate.path, withinRoot: canonicalRoot.path) else {
            if isLexicallyInsideRoot(candidateURL: candidateURL, canonicalRoot: canonicalRoot) {
                throw .symlinkEscapeDetected(
                    symlinkPath: candidateURL.path,
                    resolvedTarget: resolvedCandidate.path
                )
            }
            throw .pathOutsideBoundary(
                path: candidateURL.path,
                rootPath: canonicalRoot.path
            )
        }

        if intent == .write {
            let relative = Self.relativePath(fromRootPath: canonicalRoot.path, toTargetPath: resolvedCandidate.path)
            if ProtectedPathPolicy.isWriteProtected(relativePath: relative) {
                throw .protectedPathMutationAttempt(relativePath: relative)
            }
        }

        return resolvedCandidate
    }

    /// Вычисляет относительный путь `targetPath` внутри канонического корня `rootPath` без ведущего слэша.
    package static func relativePath(fromRootPath rootPath: String, toTargetPath targetPath: String) -> String {
        guard targetPath != rootPath else {
            return ""
        }
        let prefix: String = if rootPath == SandboxTokens.pathSeparator {
            SandboxTokens.pathSeparator
        } else if rootPath.hasSuffix(SandboxTokens.pathSeparator) {
            rootPath
        } else {
            "\(rootPath)\(SandboxTokens.pathSeparator)"
        }
        guard targetPath.hasPrefix(prefix) else {
            return targetPath
        }
        return String(targetPath.dropFirst(prefix.count))
    }

    // MARK: - Приватные помощники канонизации и проверки прав

    private func validateCapability(
        for intent: WorkspaceAccessIntent,
        authority: WorkspaceAuthority
    ) throws(SandboxExecutionError) {
        switch intent {
        case .read:
            guard authority.capabilities.contains(.readWorkspace) else {
                throw .capabilityDenied(required: .readWorkspace)
            }
        case .write:
            guard authority.capabilities.contains(.writeWorkspace) else {
                throw .capabilityDenied(required: .writeWorkspace)
            }
        case .execute:
            let canExecute = authority.capabilities.contains(.executeSandboxedTool)
                || authority.capabilities.contains(.executeSandboxedHook)
            guard canExecute else {
                throw .capabilityDenied(required: .executeSandboxedTool)
            }
        }
    }

    /// Канонизирует существующий или создаваемый путь, разрешая симлинки всех существующих родительских директорий.
    private func resolveCanonicalURL(_ candidateURL: URL) throws(SandboxExecutionError) -> URL {
        let fileManager = FileManager.default
        var currentURL = candidateURL.standardizedFileURL
        var trailingComponents: [String] = []
        var visitedPaths: Set<String> = []
        var symlinkHops = 0

        while !fileManager.fileExists(atPath: currentURL.path) {
            let lastComponent = currentURL.lastPathComponent
            let parentURL = currentURL.deletingLastPathComponent()
            if parentURL.path == currentURL.path || lastComponent.isEmpty {
                break
            }
            if let destination = try? fileManager.destinationOfSymbolicLink(atPath: currentURL.path) {
                symlinkHops += 1
                guard symlinkHops <= SandboxTokens.maxSymlinkHops,
                      visitedPaths.insert(currentURL.path).inserted else {
                    throw .symlinkEscapeDetected(
                        symlinkPath: candidateURL.path,
                        resolvedTarget: currentURL.path
                    )
                }
                let resolvedParent = parentURL.resolvingSymlinksInPath().standardizedFileURL
                currentURL = URL(fileURLWithPath: destination, relativeTo: resolvedParent).standardizedFileURL
                continue
            }
            trailingComponents.append(lastComponent)
            currentURL = parentURL
        }

        var resolvedURL = currentURL.resolvingSymlinksInPath().standardizedFileURL
        for component in trailingComponents.reversed() {
            resolvedURL.appendPathComponent(component)
        }
        return resolvedURL.standardizedFileURL
    }

    /// Проверяет, находился ли путь синтаксически внутри корня рабочей области до раскрытия симлинков внутри неё.
    private func isLexicallyInsideRoot(candidateURL: URL, canonicalRoot: URL) -> Bool {
        let standardized = candidateURL.standardizedFileURL
        if SandboxTokens.isSubpath(standardized.path, withinRoot: canonicalRoot.path) {
            return true
        }
        var current = URL(fileURLWithPath: SandboxTokens.pathSeparator, isDirectory: true)
        for component in standardized.pathComponents where component != SandboxTokens.pathSeparator {
            current.appendPathComponent(component)
            current = current.resolvingSymlinksInPath().standardizedFileURL
            if current.path == canonicalRoot.path {
                return true
            }
        }
        return false
    }
}
