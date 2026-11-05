//
//  SessionArtifactStore.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/SessionStore
//  Zero-Trust карантинное хранилище артефактов и прикреплённых файлов сессии (~/.mcp-coop/sessions/<sessionID>/artifacts/<kind>/) с правами 0o700 на папки и 0o600 на файлы (снятие бита +x), защитой от симлинков (lstat), блокировкой секретов (.env, .ssh, .pem, .git/config) и лимитом 10 МБ (AC-3, AC-4, AC-6, AC-7 / Clean Architecture / Sendable / Zero Magic)
//

import Darwin
import Foundation

/// Ошибки записи сгенерированных артефактов в карантин сессии (`AC-3`, `AC-4`).
nonisolated public enum SessionArtifactStoreError: Error, Sendable, Equatable {
    case emptySanitizedFileName
    case fileTooLarge(byteCount: Int, maxBytes: Int)
}

/// Константы форматирования контекста вложений для промпта LLM (`Zero Magic Strings`).
nonisolated public enum SessionArtifactPromptSyntaxTokens: Sendable {
    public static let contextSectionHeader = "\n\n---\n[Attached Session Context]"
    public static let textAttachmentHeaderPrefix = "[Attached File: "
    public static let imageAttachmentHeaderPrefix = "[Attached Image: "
    public static let binaryAttachmentHeaderPrefix = "[Attached Binary: "
    public static let headerClosingBracket = "]"
    public static let metadataBytesLabel = " bytes, sha256: "
    public static let metadataInlineVisionSuffix = ", attached inline as multimodal image]"
    public static let metadataPathLabel = ", path: "
    public static let codeFenceMarker = "```"

    public static let mimeTypePNG = "image/png"
    public static let mimeTypeJPEG = "image/jpeg"
    public static let mimeTypeWebP = "image/webp"
    public static let mimeTypeGIF = "image/gif"
    public static let extJPG = "jpg"
    public static let extJPEG = "jpeg"
    public static let extWebP = "webp"
    public static let extGIF = "gif"
}

/// Боевая реализация `SessionArtifactStoring` (`AC-3`, `AC-4`, `AC-6`, `AC-7`).
/// Изолирует все входные (`Images`, `Attached Files` из `+ Add Context`) и выходные (`Plans`, `Walkthroughs`, `Images`) артефакты
/// внутри `~/.mcp-coop/sessions/<sessionID>/artifacts/<kind>/` с правами `0o700` (папки) и `0o600` (файлы без `+x`).
nonisolated public struct SessionArtifactStore: SessionArtifactStoring, Sendable {
    public let sessionsRootURL: URL
    public let maxAttachmentBytes: Int
    public let maxInlinePromptBytes: Int

    private static let minimumAllowedLimitBytes = 1
    private static let macOSSystemPrivateRootPrefix = "/private"
    private static let macOSSystemRootSymlinkPrefixes: [String] = [
        "/var/",
        "/tmp/",
        "/etc/"
    ]

    public init(
        sessionsRootURL: URL = SandboxTokens.sessionsRootURL(),
        maxAttachmentBytes: Int = SandboxTokens.maxArtifactAttachmentBytes,
        maxInlinePromptBytes: Int = SandboxTokens.maxInlineAttachmentPromptBytes
    ) {
        self.sessionsRootURL = sessionsRootURL
        self.maxAttachmentBytes = max(Self.minimumAllowedLimitBytes, maxAttachmentBytes)
        self.maxInlinePromptBytes = max(Self.minimumAllowedLimitBytes, maxInlinePromptBytes)
    }

    // MARK: - Прикрепление пользовательских файлов через + Add Context (AC-3, AC-4, AC-6)

    public func ingestExternalFiles(
        _ fileURLs: [URL],
        sessionID: UUID,
        actorTag: AgentActorTag = .mainAgent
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

    // MARK: - Запись сгенерированных агентом артефактов (AC-3, AC-7)

    public func storeGeneratedArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        data: Data,
        sessionID: UUID,
        actorTag: AgentActorTag = .mainAgent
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

        let digest = SandboxTokens.sha256Hex(for: data)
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

    // MARK: - Авто-извлечение Plans / Walkthroughs из текста ответа агента (AC-7)

    public func extractAndStoreResponseArtifacts(
        from responseText: String,
        sessionID: UUID,
        actorTag: AgentActorTag = .mainAgent
    ) -> [AgentArtifactItem] {
        let trimmed = responseText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return []
        }

        let lowercased = trimmed.lowercased()
        var produced: [AgentArtifactItem] = []

        let hasPlanHeading = AgentArtifactClassificationTokens.markdownPlanHeadings.contains {
            lowercased.contains($0)
        }
        if hasPlanHeading,
           let item = try? storeGeneratedArtifact(
               fileName: AgentArtifactClassificationTokens.synthesizedPlanDefaultFileName,
               kind: .plan,
               data: Data(trimmed.utf8),
               sessionID: sessionID,
               actorTag: actorTag
           ) {
            produced.append(item)
        }

        let hasWalkthroughHeading = AgentArtifactClassificationTokens.markdownWalkthroughHeadings.contains {
            lowercased.contains($0)
        }
        if hasWalkthroughHeading,
           let item = try? storeGeneratedArtifact(
               fileName: AgentArtifactClassificationTokens.synthesizedWalkthroughDefaultFileName,
               kind: .walkthrough,
               data: Data(trimmed.utf8),
               sessionID: sessionID,
               actorTag: actorTag
           ) {
            produced.append(item)
        }

        return produced
    }

    // MARK: - Удаление чернового артефакта по кнопке × в композере (AC-6)

    @discardableResult
    public func removeArtifact(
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

    // MARK: - Сканирование карантина сессии и канонических артефактов рабочей области (AC-7, AC-8)

    public func scanSessionArtifacts(
        sessionID: UUID,
        workspaceAuthority: WorkspaceAuthority?,
        actorTag: AgentActorTag = .mainAgent
    ) -> SessionArtifactIngestResult {
        var discoveredByKey: [String: AgentArtifactItem] = [:]
        var warnings: [AgentArtifactSecurityWarning] = []
        let fileManager = FileManager.default

        // 1. Сканируем карантин ~/.mcp-coop/sessions/<sessionID>/artifacts/<kind>/
        let artifactsRootURL = sessionArtifactsRootURL(sessionID: sessionID)
        if fileManager.fileExists(atPath: artifactsRootURL.path) {
            try? SandboxTokens.ensureOwnerOnlyDirectory(at: artifactsRootURL, using: fileManager)
            for kind in AgentArtifactKind.allCases {
                let kindDirURL = categoryDirectoryURL(for: kind, sessionID: sessionID)
                guard fileManager.fileExists(atPath: kindDirURL.path) else {
                    continue
                }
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

        // 2. Сканируем канонические файлы планов и отчётов в корне рабочей области сессии (AC-7)
        if let authority = workspaceAuthority {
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
                guard classifiedKind == .plan || classifiedKind == .walkthrough else {
                    continue
                }
                let temporaryKey = AgentArtifactItem.runtimeIdentityKey(
                    kind: classifiedKind,
                    fileName: candidateURL.lastPathComponent
                )
                guard discoveredByKey[temporaryKey] == nil else {
                    continue
                }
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

        return SessionArtifactIngestResult(
            acceptedArtifacts: AgentArtifactItem.sortDeterministically(Array(discoveredByKey.values)),
            securityWarnings: warnings
        )
    }

    // MARK: - Безопасная сборка текстового контекста вложений для LLM-промпта (AC-6)

    public func buildPromptContextSupplement(for attachments: [AgentArtifactItem]) -> String {
        guard !attachments.isEmpty else {
            return ""
        }

        var blocks: [String] = []
        for item in attachments {
            guard let artifactPath = item.artifactFilePath, !artifactPath.isEmpty else {
                continue
            }
            let fileURL = URL(fileURLWithPath: artifactPath, isDirectory: false)
            guard !isSymbolicLink(at: fileURL),
                  !ProtectedPathPolicy.isSecretOrProtectedAttachment(url: fileURL) else {
                continue
            }

            if item.kind == .image {
                let shaText = item.sha256Hex ?? ""
                blocks.append(
                    "\(SessionArtifactPromptSyntaxTokens.imageAttachmentHeaderPrefix)\(item.fileName) (\(item.byteCount)\(SessionArtifactPromptSyntaxTokens.metadataBytesLabel)\(shaText)\(SessionArtifactPromptSyntaxTokens.metadataInlineVisionSuffix)"
                )
                continue
            }

            guard let rawData = try? Data(contentsOf: fileURL), !rawData.isEmpty else {
                continue
            }
            let samplePrefix = rawData.prefix(SandboxTokens.binaryCheckSampleBytes)
            let isBinary = samplePrefix.contains(SandboxTokens.nulByte)

            if !isBinary,
               let decodedUTF8 = String(data: rawData.prefix(maxInlinePromptBytes), encoding: .utf8) {
                blocks.append(
                    "\(SessionArtifactPromptSyntaxTokens.textAttachmentHeaderPrefix)\(item.fileName)\(SessionArtifactPromptSyntaxTokens.headerClosingBracket)\n\(SessionArtifactPromptSyntaxTokens.codeFenceMarker)\n\(decodedUTF8)\n\(SessionArtifactPromptSyntaxTokens.codeFenceMarker)"
                )
            } else {
                let shaText = item.sha256Hex ?? SandboxTokens.sha256Hex(for: rawData)
                blocks.append(
                    "\(SessionArtifactPromptSyntaxTokens.binaryAttachmentHeaderPrefix)\(item.fileName) (\(rawData.count)\(SessionArtifactPromptSyntaxTokens.metadataBytesLabel)\(shaText)\(SessionArtifactPromptSyntaxTokens.metadataPathLabel)\(artifactPath))\(SessionArtifactPromptSyntaxTokens.headerClosingBracket)"
                )
            }
        }

        guard !blocks.isEmpty else {
            return ""
        }
        return "\(SessionArtifactPromptSyntaxTokens.contextSectionHeader)\n" + blocks.joined(separator: "\n\n")
    }

    public func loadImageAttachments(for attachments: [AgentArtifactItem]) -> [LLMChatImageAttachment] {
        guard !attachments.isEmpty else {
            return []
        }

        var encodedImages: [LLMChatImageAttachment] = []
        for item in attachments where item.kind == .image {
            guard let artifactPath = item.artifactFilePath, !artifactPath.isEmpty else {
                continue
            }
            let fileURL = URL(fileURLWithPath: artifactPath, isDirectory: false)
            guard !isSymbolicLink(at: fileURL),
                  !ProtectedPathPolicy.isSecretOrProtectedAttachment(url: fileURL),
                  let rawData = try? Data(contentsOf: fileURL),
                  !rawData.isEmpty,
                  rawData.count <= maxAttachmentBytes else {
                continue
            }

            let ext = fileURL.pathExtension.lowercased()
            let mimeType = Self.resolveImageMIMEType(forExtension: ext)
            encodedImages.append(
                LLMChatImageAttachment(
                    fileName: item.fileName,
                    mimeType: mimeType,
                    base64Data: rawData.base64EncodedString()
                )
            )
        }
        return encodedImages
    }

    private static func resolveImageMIMEType(forExtension ext: String) -> String {
        switch ext {
        case SessionArtifactPromptSyntaxTokens.extJPG, SessionArtifactPromptSyntaxTokens.extJPEG:
            return SessionArtifactPromptSyntaxTokens.mimeTypeJPEG
        case SessionArtifactPromptSyntaxTokens.extWebP:
            return SessionArtifactPromptSyntaxTokens.mimeTypeWebP
        case SessionArtifactPromptSyntaxTokens.extGIF:
            return SessionArtifactPromptSyntaxTokens.mimeTypeGIF
        default:
            return SessionArtifactPromptSyntaxTokens.mimeTypePNG
        }
    }

    // MARK: - Пути к папкам карантина сессии

    public func sessionArtifactsRootURL(sessionID: UUID) -> URL {
        SandboxTokens.sessionArtifactsDirectoryURL(
            sessionID: sessionID,
            sessionsRootURL: sessionsRootURL
        )
    }

    public func categoryDirectoryURL(for kind: AgentArtifactKind, sessionID: UUID) -> URL {
        sessionArtifactsRootURL(sessionID: sessionID)
            .appendingPathComponent(kind.rawValue, isDirectory: true)
    }

    // MARK: - Приватный Zero-Trust фильтр валидации и копирования в карантин (AC-3, AC-4)

    private typealias SingleIngestOutcome = Result<AgentArtifactItem, AgentArtifactSecurityWarning>

    private func validateAndIngestSingleExternalFile(
        _ candidateURL: URL,
        sessionID: UUID,
        actorTag: AgentActorTag,
        forUserAttachment: Bool
    ) -> SingleIngestOutcome {
        let rawPath = candidateURL.path

        // 1. Блокируем секреты и защищённые пути как по исходному URL, так и по имени до обращения к диску
        if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: candidateURL) {
            return .failure(.protectedOrSecretFileBlocked(path: rawPath))
        }

        // 2. Проверяем lstat на сам файл и родительскую цепочку (запрет любых пользовательских симлинков — AC-4)
        if isSymbolicLink(at: candidateURL) || hasUserSymlinkInAncestorChain(candidateURL) {
            return .failure(.symlinkRejected(path: rawPath))
        }

        let resolvedURL = candidateURL.resolvingSymlinksInPath().standardizedFileURL
        if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: resolvedURL) {
            return .failure(.protectedOrSecretFileBlocked(path: rawPath))
        }

        // 3. Проверяем через lstat, что это обычный регулярный файл (S_IFREG) и размер не превышает 10 МБ
        let byteCount: Int
        switch validateRegularFileStat(at: resolvedURL.path, reportedPath: rawPath) {
        case let .success((_, validatedBytes)):
            byteCount = validatedBytes
        case let .failure(warning):
            return .failure(warning)
        }

        // 4. Санитизируем имя файла и классифицируем категорию
        let sanitizedName = InspectorFileSyntaxTokens.sanitizeArtifactFileName(candidateURL.lastPathComponent)
        guard !sanitizedName.isEmpty else {
            return .failure(.invalidFileType(path: rawPath))
        }

        let kind = AgentArtifactKind.classifyFileName(
            sanitizedName,
            forUserAttachment: forUserAttachment
        )

        // 5. Читаем байты и копируем в карантин сессии ~/.mcp-coop/sessions/<sessionID>/artifacts/<kind>/ с правами 0o700 / 0o600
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

        try? SandboxTokens.ensureOwnerOnlyFilePermissions(at: fileURL)
        let data = (try? Data(contentsOf: fileURL)) ?? Data()
        let digest = SandboxTokens.sha256Hex(for: data)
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

    /// Единая проверка `Darwin.lstat` для регулярного файла (`S_IFREG`) и лимита `maxAttachmentBytes` (`100% DRY`).
    private func validateRegularFileStat(
        at targetPath: String,
        reportedPath: String
    ) -> Result<(stat: Darwin.stat, byteCount: Int), AgentArtifactSecurityWarning> {
        var statBuf = Darwin.stat()
        guard Darwin.lstat(targetPath, &statBuf) == 0 else {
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
            return .failure(
                .fileTooLarge(
                    path: reportedPath,
                    byteCount: byteCount,
                    maxBytes: maxAttachmentBytes
                )
            )
        }
        return .success((statBuf, byteCount))
    }

    private func isSymbolicLink(at url: URL) -> Bool {
        var statBuf = Darwin.stat()
        if Darwin.lstat(url.path, &statBuf) == 0 {
            if (statBuf.st_mode & S_IFMT) == S_IFLNK {
                return true
            }
        }
        if let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isAliasFileKey]),
           values.isSymbolicLink == true || values.isAliasFile == true {
            return true
        }
        return false
    }

    /// Проверяет, нет ли в родительском пути пользовательских символических ссылок (игнорируя только системные корневые `/var -> /private/var`, `/tmp -> /private/tmp`, `/etc -> /private/etc` на macOS).
    private func hasUserSymlinkInAncestorChain(_ url: URL) -> Bool {
        let normalizedPath = normalizeSystemRootSymlinkPrefix(url.standardizedFileURL.path)
        let resolvedParentURL = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        let expectedPath = normalizeSystemRootSymlinkPrefix(
            resolvedParentURL
                .appendingPathComponent(url.lastPathComponent, isDirectory: false)
                .standardizedFileURL
                .path
        )
        return normalizedPath != expectedPath
    }

    private func normalizeSystemRootSymlinkPrefix(_ path: String) -> String {
        for prefix in Self.macOSSystemRootSymlinkPrefixes where path.hasPrefix(prefix) {
            return Self.macOSSystemPrivateRootPrefix + path
        }
        return path
    }
}
