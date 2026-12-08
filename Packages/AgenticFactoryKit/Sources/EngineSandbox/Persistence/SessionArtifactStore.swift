// ABOUTME: EngineSandbox/Persistence/SessionArtifactStore.swift
// ROLE: Zero-Trust карантинное хранилище артефактов сессии с правами 0o700/0o600, lstat-защитой от симлинков, фильтром секретов и лимитом 10 МБ.
// BOUNDARIES: nonisolated, SE-0458; запрещены парсинг ответов LLM и сборка промпт-вложений (вынесены в +PromptAttachments) и UI-зависимости.
// CONTEXT: Реализует SessionArtifactStoring для вложений пользователя, QuarantinedWebDownloadHandler и сгенерированных отчётов EngineRuntime.

package import Domain
package import Foundation
import CommonFoundation
import Darwin

/// Ошибки записи сгенерированных артефактов в карантин сессии.
enum SessionArtifactStoreError: Error, Sendable, Equatable {
    case emptySanitizedFileName
    case fileTooLarge(byteCount: Int, maxBytes: Int)
}

/// Zero-Trust реализация `SessionArtifactStoring`, изолирующая файлы в
/// `~/.mcp-coop/sessions/<sessionID>/artifacts/<kind>/`.
package struct SessionArtifactStore: SessionArtifactStoring, Sendable {
    package let sessionsRootURL: URL
    package let maxAttachmentBytes: Int
    package let maxInlinePromptBytes: Int

    private static let minimumAllowedLimitBytes = 1
    private static let macOSSystemPrivateRootPrefix = "/private"
    private static let macOSSystemRootSymlinkPrefixes: [String] = ["/var/", "/tmp/", "/etc/"]

    package init(
        sessionsRootURL: URL = SandboxTokens.sessionsRootURL(),
        maxAttachmentBytes: Int = SandboxTokens.maxArtifactAttachmentBytes,
        maxInlinePromptBytes: Int = SandboxTokens.maxInlineAttachmentPromptBytes
    ) {
        self.sessionsRootURL = sessionsRootURL
        self.maxAttachmentBytes = max(Self.minimumAllowedLimitBytes, maxAttachmentBytes)
        self.maxInlinePromptBytes = max(Self.minimumAllowedLimitBytes, maxInlinePromptBytes)
    }

    /// Изолированный временный фолбэк для тестов и автономного создания без доступа к `~/.mcp-coop/sessions/`.
    package static func ephemeralFallback() -> Self {
        Self(
            sessionsRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("mcp-coop-ephemeral-sessions", isDirectory: true)
        )
    }

    // MARK: - Прикрепление внешних файлов и запись сгенерированных артефактов

    package func ingestExternalFiles(
        _ fileURLs: [URL],
        sessionID: UUID,
        actorTag: AgentActorTag = .defaultRoot
    ) -> SessionArtifactIngestResult {
        var accepted: [AgentArtifactItem] = []
        var warnings: [AgentArtifactSecurityWarning] = []

        for candidateURL in fileURLs {
            switch validateAndIngestSingleExternalFile(
                candidateURL,
                sessionID: sessionID,
                actorTag: actorTag,
                forUserAttachment: true
            ) {
            case let .success(item):
                accepted.append(item)
            case let .failure(warning):
                warnings.append(warning)
            }
        }

        return SessionArtifactIngestResult(
            acceptedArtifacts: AgentArtifactItem.sortDeterministically(accepted),
            securityWarnings: warnings
        )
    }

    package func storeGeneratedArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        data: Data,
        sessionID: UUID,
        actorTag: AgentActorTag = .defaultRoot
    ) throws -> AgentArtifactItem {
        let sanitizedName = InspectorFileSyntaxTokens.sanitizeArtifactFileName(fileName)
        guard !sanitizedName.isEmpty else {
            throw SessionArtifactStoreError.emptySanitizedFileName
        }
        guard data.count <= maxAttachmentBytes else {
            throw SessionArtifactStoreError.fileTooLarge(
                byteCount: data.count,
                maxBytes: maxAttachmentBytes
            )
        }

        let categoryDirURL = categoryDirectoryURL(for: kind, sessionID: sessionID)
        try SandboxTokens.ensureOwnerOnlyDirectory(at: categoryDirURL)

        let targetFileURL = categoryDirURL.appendingPathComponent(sanitizedName, isDirectory: false)
        try data.write(to: targetFileURL, options: .atomic)
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: targetFileURL)

        let digest = SHA256Digest.hex(for: data)
        return AgentArtifactItem(
            fileName: sanitizedName,
            kind: kind,
            timestamp: Date(),
            actorTag: actorTag,
            artifactFilePath: targetFileURL.path,
            byteCount: data.count,
            sha256Hex: digest
        )
    }

    @discardableResult
    package func removeArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        sessionID: UUID
    ) -> Bool {
        let sanitizedName = InspectorFileSyntaxTokens.sanitizeArtifactFileName(fileName)
        guard !sanitizedName.isEmpty else {
            return false
        }
        let targetURL = categoryDirectoryURL(for: kind, sessionID: sessionID)
            .appendingPathComponent(sanitizedName, isDirectory: false)
        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            return false
        }
        do {
            try FileManager.default.removeItem(at: targetURL)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Сканирование карантина сессии и канонических файлов рабочей области

    package func scanSessionArtifacts(
        sessionID: UUID,
        workspaceAuthority: WorkspaceAuthority?,
        actorTag: AgentActorTag = .defaultRoot
    ) -> SessionArtifactIngestResult {
        var discoveredByKey: [String: AgentArtifactItem] = [:]
        var warnings: [AgentArtifactSecurityWarning] = []
        let fileManager = FileManager.default

        let artifactsRootURL = sessionArtifactsRootURL(sessionID: sessionID)
        scanQuarantinedArtifactsDirectory(
            artifactsRootURL: artifactsRootURL,
            sessionID: sessionID,
            actorTag: actorTag,
            fileManager: fileManager,
            discoveredByKey: &discoveredByKey,
            warnings: &warnings
        )

        if let authority = workspaceAuthority {
            scanCanonicalWorkspaceArtifacts(
                authority: authority,
                sessionID: sessionID,
                actorTag: actorTag,
                fileManager: fileManager,
                discoveredByKey: &discoveredByKey,
                warnings: &warnings
            )
        }

        return SessionArtifactIngestResult(
            acceptedArtifacts: AgentArtifactItem.sortDeterministically(Array(discoveredByKey.values)),
            securityWarnings: warnings
        )
    }

    // MARK: - Пути к папкам карантина

    package func sessionArtifactsRootURL(sessionID: UUID) -> URL {
        SandboxTokens.sessionArtifactsDirectoryURL(
            sessionID: sessionID,
            sessionsRootURL: sessionsRootURL
        )
    }

    package func categoryDirectoryURL(for kind: AgentArtifactKind, sessionID: UUID) -> URL {
        sessionArtifactsRootURL(sessionID: sessionID)
            .appendingPathComponent(kind.rawValue, isDirectory: true)
    }

    // MARK: - Внутренний Zero-Trust фильтр валидации lstat, симлинков и секретов

    private typealias SingleIngestOutcome = Result<AgentArtifactItem, AgentArtifactSecurityWarning>

    private func validateAndIngestSingleExternalFile(
        _ candidateURL: URL,
        sessionID: UUID,
        actorTag: AgentActorTag,
        forUserAttachment: Bool
    ) -> SingleIngestOutcome {
        let rawPath = candidateURL.path

        if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: candidateURL) {
            return .failure(.protectedOrSecretFileBlocked(path: rawPath))
        }

        if isSymbolicLink(at: candidateURL) || hasUserSymlinkInAncestorChain(candidateURL) {
            return .failure(.symlinkRejected(path: rawPath))
        }

        let resolvedURL = candidateURL.resolvingSymlinksInPath().standardizedFileURL
        if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: resolvedURL) {
            return .failure(.protectedOrSecretFileBlocked(path: rawPath))
        }

        let byteCount: Int
        switch validateRegularFileStat(at: resolvedURL.path, reportedPath: rawPath) {
        case let .success((_, validatedBytes)):
            byteCount = validatedBytes
        case let .failure(warning):
            return .failure(warning)
        }

        let sanitizedName = InspectorFileSyntaxTokens.sanitizeArtifactFileName(candidateURL.lastPathComponent)
        guard !sanitizedName.isEmpty else {
            return .failure(.invalidFileType(path: rawPath))
        }

        let kind = AgentArtifactKind.classifyFileName(
            sanitizedName,
            forUserAttachment: forUserAttachment
        )

        guard let data = try? Data(contentsOf: resolvedURL),
              data.count <= maxAttachmentBytes,
              data.count == byteCount || byteCount >= 0 else {
            return .failure(.invalidFileType(path: rawPath))
        }

        do {
            let stored = try storeGeneratedArtifact(
                fileName: sanitizedName,
                kind: kind,
                data: data,
                sessionID: sessionID,
                actorTag: actorTag
            )
            return .success(stored)
        } catch {
            return .failure(.invalidFileType(path: rawPath))
        }
    }

    private func inspectQuarantinedArtifactFile(
        _ fileURL: URL,
        kind: AgentArtifactKind,
        actorTag: AgentActorTag
    ) -> SingleIngestOutcome {
        let rawPath = fileURL.path
        if isSymbolicLink(at: fileURL) {
            try? FileManager.default.removeItem(at: fileURL)
            return .failure(.symlinkRejected(path: rawPath))
        }
        if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: fileURL) {
            try? FileManager.default.removeItem(at: fileURL)
            return .failure(.protectedOrSecretFileBlocked(path: rawPath))
        }

        let statBuf: Darwin.stat
        let byteCount: Int
        switch validateRegularFileStat(at: rawPath, reportedPath: rawPath) {
        case let .success((validatedStat, validatedBytes)):
            statBuf = validatedStat
            byteCount = validatedBytes
        case let .failure(warning):
            return .failure(warning)
        }

        do {
            try SandboxTokens.ensureOwnerOnlyFilePermissions(at: fileURL)
        } catch {
            return .failure(.invalidFileType(path: rawPath))
        }
        let data = (try? Data(contentsOf: fileURL)) ?? Data()
        let digest = SHA256Digest.hex(for: data)
        let timestamp = Date(timeIntervalSince1970: TimeInterval(statBuf.st_mtimespec.tv_sec))

        return .success(
            AgentArtifactItem(
                fileName: fileURL.lastPathComponent,
                kind: kind,
                timestamp: timestamp,
                actorTag: actorTag,
                artifactFilePath: fileURL.path,
                byteCount: byteCount,
                sha256Hex: digest
            )
        )
    }

    private func scanQuarantinedArtifactsDirectory(
        artifactsRootURL: URL,
        sessionID: UUID,
        actorTag: AgentActorTag,
        fileManager: FileManager,
        discoveredByKey: inout [String: AgentArtifactItem],
        warnings: inout [AgentArtifactSecurityWarning]
    ) {
        guard fileManager.fileExists(atPath: artifactsRootURL.path) else { return }
        try? SandboxTokens.ensureOwnerOnlyDirectory(at: artifactsRootURL, using: fileManager)
        for kind in AgentArtifactKind.allCases {
            let kindDirURL = categoryDirectoryURL(for: kind, sessionID: sessionID)
            guard fileManager.fileExists(atPath: kindDirURL.path) else { continue }
            try? SandboxTokens.ensureOwnerOnlyDirectory(at: kindDirURL, using: fileManager)
            let entries = (try? fileManager.contentsOfDirectory(
                at: kindDirURL,
                includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )) ?? []

            for entryURL in entries {
                switch inspectQuarantinedArtifactFile(entryURL, kind: kind, actorTag: actorTag) {
                case let .success(item):
                    discoveredByKey[item.runtimeIdentityKey] = item
                case let .failure(warning):
                    warnings.append(warning)
                }
            }
        }
    }

    private func scanCanonicalWorkspaceArtifacts(
        authority: WorkspaceAuthority,
        sessionID: UUID,
        actorTag: AgentActorTag,
        fileManager: FileManager,
        discoveredByKey: inout [String: AgentArtifactItem],
        warnings: inout [AgentArtifactSecurityWarning]
    ) {
        let workspaceRootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let rootEntries = (try? fileManager.contentsOfDirectory(
            at: workspaceRootURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []

        for candidateURL in rootEntries {
            let classifiedKind = AgentArtifactKind.classifyFileName(
                candidateURL.lastPathComponent,
                forUserAttachment: false
            )
            guard classifiedKind == .plan || classifiedKind == .walkthrough else { continue }
            let temporaryKey = AgentArtifactItem.runtimeIdentityKey(
                kind: classifiedKind,
                fileName: candidateURL.lastPathComponent
            )
            guard discoveredByKey[temporaryKey] == nil else { continue }
            switch validateAndIngestSingleExternalFile(
                candidateURL,
                sessionID: sessionID,
                actorTag: actorTag,
                forUserAttachment: false
            ) {
            case let .success(item):
                discoveredByKey[item.runtimeIdentityKey] = item
            case let .failure(warning):
                warnings.append(warning)
            }
        }
    }

    private func validateRegularFileStat(
        at targetPath: String,
        reportedPath: String
    ) -> Result<(stat: Darwin.stat, byteCount: Int), AgentArtifactSecurityWarning> {
        var statBuf = Darwin.stat()
        // Передача локального буфера stat по адресу валидна на время синхронного вызова Darwin.lstat.
        guard unsafe Darwin.lstat(targetPath, &statBuf) == 0 else {
            return .failure(.invalidFileType(path: reportedPath))
        }
        let fileMode = statBuf.st_mode & S_IFMT
        if fileMode == S_IFLNK {
            return .failure(.symlinkRejected(path: reportedPath))
        }
        guard fileMode == S_IFREG else {
            return .failure(.invalidFileType(path: reportedPath))
        }
        let byteCount = Int(max(0, statBuf.st_size))
        guard byteCount <= maxAttachmentBytes else {
            return .failure(.fileTooLarge(path: reportedPath, byteCount: byteCount, maxBytes: maxAttachmentBytes))
        }
        return .success((statBuf, byteCount))
    }

    func isSymbolicLink(at url: URL) -> Bool {
        var statBuf = Darwin.stat()
        // Передача локального буфера stat по адресу валидна на время синхронного вызова Darwin.lstat.
        if unsafe Darwin.lstat(url.path, &statBuf) == 0, (statBuf.st_mode & S_IFMT) == S_IFLNK {
            return true
        }
        if let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isAliasFileKey]),
           values.isSymbolicLink == true || values.isAliasFile == true {
            return true
        }
        return false
    }

    private func hasUserSymlinkInAncestorChain(_ url: URL) -> Bool {
        let normalizedPath = normalizeSystemRootSymlinkPrefix(url.standardizedFileURL.path)
        let resolvedParentURL = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        let expectedURL = resolvedParentURL.appendingPathComponent(url.lastPathComponent, isDirectory: false)
        return normalizedPath != normalizeSystemRootSymlinkPrefix(expectedURL.standardizedFileURL.path)
    }

    private func normalizeSystemRootSymlinkPrefix(_ path: String) -> String {
        for prefix in Self.macOSSystemRootSymlinkPrefixes where path.hasPrefix(prefix) {
            return Self.macOSSystemPrivateRootPrefix + path
        }
        return path
    }
}
