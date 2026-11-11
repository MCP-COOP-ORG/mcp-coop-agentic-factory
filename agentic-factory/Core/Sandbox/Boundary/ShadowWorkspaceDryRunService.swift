//
//  ShadowWorkspaceDryRunService.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Акторный сервис спекулятивного теневого прогона команд в эфемерном APFS Copy-on-Write клоне (`Darwin.clonefile`), расчёта `SHA-256` файловой дельты, защиты `ProtectedPathPolicy` и атомарного `Apply` / `Discard` / `Diff Preview` (AC-6, AC-8 / Swift 6 Sendable)
//

import Darwin
import Foundation

// MARK: - Протокол теневого прогона APFS CoW (AC-6 / DIP)

/// Контракт спекулятивного выполнения мутирующих команд в изолированном теневом клоне рабочей области (`AC-6`, `AC-8`).
nonisolated public protocol ShadowWorkspaceDryRunning: Sendable {
    func executeDryRun(
        command: SandboxCommandSpec,
        commandLine: String,
        authority: WorkspaceAuthority,
        sandboxExecutor: any SandboxExecuting,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?,
        forceManualReview: Bool
    ) async throws(SandboxExecutionError) -> ShadowDryRunOutcome

    func commitDeltaToWorkspace(
        _ delta: ShadowExecutionDelta,
        liveWorkspaceRootURL: URL
    ) async throws(SandboxExecutionError)

    func discardShadowWorkspace(_ delta: ShadowExecutionDelta) async

    func makeDiffPreview(
        for delta: ShadowExecutionDelta,
        liveWorkspaceRootURL: URL
    ) async -> (changedFiles: [AgentChangedFileItem], documentsByPath: [String: AgentFileDiffDocument])
}

nonisolated public extension ShadowWorkspaceDryRunning {
    func executeDryRun(
        command: SandboxCommandSpec,
        commandLine: String,
        authority: WorkspaceAuthority,
        sandboxExecutor: any SandboxExecuting
    ) async throws(SandboxExecutionError) -> ShadowDryRunOutcome {
        try await executeDryRun(
            command: command,
            commandLine: commandLine,
            authority: authority,
            sandboxExecutor: sandboxExecutor,
            egressProxyEndpoint: nil,
            forceManualReview: false
        )
    }
}

// MARK: - Актор ShadowWorkspaceDryRunService (AC-6)

/// Выполняет команды в эфемерном клоне `~/.mcp-coop/sandbox/shadow/<UUID>` (`0o700`), сверяет `SHA-256` снимки до и после,
/// блокирует любые мутации `ProtectedPathPolicy` и поддерживает атомарный перенос дельты в живой воркспейс (`AC-6`).
public actor ShadowWorkspaceDryRunService: ShadowWorkspaceDryRunning {
    public static let shared = ShadowWorkspaceDryRunService()

    private static let clonefileNoFlags: UInt32 = 0
    private static let dsStoreFileName = ".DS_Store"
    private static let skippedGitInternalPrefixes: [String] = [".git/objects/", ".git/logs/"]

    nonisolated public let shadowWorkspacesRootURL: URL
    private let canonicalizer: PathCanonicalizer

    public init(
        shadowWorkspacesRootURL: URL = SandboxTokens.shadowWorkspacesRootURL(),
        canonicalizer: PathCanonicalizer = PathCanonicalizer()
    ) {
        self.shadowWorkspacesRootURL = shadowWorkspacesRootURL
        self.canonicalizer = canonicalizer
    }

    nonisolated public func executeDryRun(
        command: SandboxCommandSpec,
        commandLine: String,
        authority: WorkspaceAuthority,
        sandboxExecutor: any SandboxExecuting,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?,
        forceManualReview: Bool
    ) async throws(SandboxExecutionError) -> ShadowDryRunOutcome {
        try await isolatedExecuteDryRun(
            command: command,
            commandLine: commandLine,
            authority: authority,
            sandboxExecutor: sandboxExecutor,
            egressProxyEndpoint: egressProxyEndpoint,
            forceManualReview: forceManualReview
        )
    }

    nonisolated public func commitDeltaToWorkspace(
        _ delta: ShadowExecutionDelta,
        liveWorkspaceRootURL: URL
    ) async throws(SandboxExecutionError) {
        try await isolatedCommitDelta(delta, liveWorkspaceRootURL: liveWorkspaceRootURL)
    }

    nonisolated public func discardShadowWorkspace(_ delta: ShadowExecutionDelta) async {
        await isolatedDiscardShadowWorkspace(delta)
    }

    nonisolated public func makeDiffPreview(
        for delta: ShadowExecutionDelta,
        liveWorkspaceRootURL: URL
    ) async -> (changedFiles: [AgentChangedFileItem], documentsByPath: [String: AgentFileDiffDocument]) {
        await isolatedMakeDiffPreview(for: delta, liveWorkspaceRootURL: liveWorkspaceRootURL)
    }

    // MARK: - Изолированная логика теневого прогона и сверки SHA-256

    private func isolatedExecuteDryRun(
        command: SandboxCommandSpec,
        commandLine: String,
        authority: WorkspaceAuthority,
        sandboxExecutor: any SandboxExecuting,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?,
        forceManualReview: Bool
    ) async throws(SandboxExecutionError) -> ShadowDryRunOutcome {
        let liveRootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let workDirURL = command.workingDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        guard SandboxTokens.isSubpath(workDirURL.path, withinRoot: liveRootURL.path) else {
            throw .pathOutsideBoundary(path: command.workingDirectoryPath, rootPath: liveRootURL.path)
        }

        let shadowID = UUID()
        let rawShadowURL = shadowWorkspacesRootURL.appendingPathComponent(shadowID.uuidString, isDirectory: true)
        try createShadowClone(from: liveRootURL, to: rawShadowURL)
        let shadowRootURL = rawShadowURL.resolvingSymlinksInPath().standardizedFileURL

        do {
            let beforeDigests = try Self.captureFileDigests(in: shadowRootURL)
            let relativeWorkDir = Self.makeRelativePath(from: liveRootURL.path, to: workDirURL.path)
            let shadowWorkDirURL = relativeWorkDir.isEmpty
                ? shadowRootURL
                : shadowRootURL.appendingPathComponent(relativeWorkDir, isDirectory: true)
            let shadowCommand = SandboxCommandSpec(
                executablePath: command.executablePath,
                arguments: command.arguments,
                workingDirectoryURL: shadowWorkDirURL,
                additionalEnvironment: command.additionalEnvironment,
                stdinPayload: command.stdinPayload,
                timeoutMilliseconds: command.timeoutMilliseconds,
                tier: command.tier
            )
            let shadowAuthority = authority.replacingRootDirectory(shadowRootURL, preserveCheckoutContext: false)
            let executionResult = try await sandboxExecutor.execute(
                command: shadowCommand,
                authority: shadowAuthority,
                egressProxyEndpoint: egressProxyEndpoint
            )

            let afterDigests = try Self.captureFileDigests(in: shadowRootURL)
            let (created, modified, deleted) = Self.diffDigests(before: beforeDigests, after: afterDigests)

            for changedPath in (created + modified + deleted) {
                if ProtectedPathPolicy.isWriteProtected(relativePath: changedPath) {
                    try? FileManager.default.removeItem(at: shadowRootURL)
                    throw PathBoundaryError.protectedPathMutationAttempt(relativePath: changedPath)
                }
            }

            let delta = ShadowExecutionDelta(
                id: shadowID,
                sessionID: authority.sessionID,
                commandLine: commandLine,
                executedTier: command.tier,
                shadowRootPath: shadowRootURL.path,
                createdRelativePaths: created,
                modifiedRelativePaths: modified,
                deletedRelativePaths: deleted,
                forceManualReview: forceManualReview
            )
            if delta.isEmpty {
                try? FileManager.default.removeItem(at: shadowRootURL)
            }
            return ShadowDryRunOutcome(executionResult: executionResult, delta: delta)
        } catch let sandboxError as SandboxExecutionError {
            try? FileManager.default.removeItem(at: shadowRootURL)
            throw sandboxError
        } catch {
            try? FileManager.default.removeItem(at: shadowRootURL)
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }
    }

    private func isolatedCommitDelta(
        _ delta: ShadowExecutionDelta,
        liveWorkspaceRootURL: URL
    ) throws(SandboxExecutionError) {
        let fm = FileManager.default
        let canonicalLiveRoot = liveWorkspaceRootURL.resolvingSymlinksInPath().standardizedFileURL
        let shadowRootURL = delta.shadowRootURL.resolvingSymlinksInPath().standardizedFileURL
        let validationAuthority = WorkspaceAuthority(
            sessionID: delta.sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: canonicalLiveRoot.path),
            rootDirectoryURL: canonicalLiveRoot,
            capabilities: .defaultProjectCapabilities
        )

        let writes = delta.createdRelativePaths + delta.modifiedRelativePaths
        if !writes.isEmpty && !fm.fileExists(atPath: shadowRootURL.path) {
            throw .snapshotCreationFailed(reason: "Shadow workspace directory no longer exists at '\(shadowRootURL.path)'.")
        }

        // Предварительная полная валидация всех путей через PathCanonicalizer до внесения изменений в живую папку
        var validatedWritePairs: [(source: URL, destination: URL)] = []
        for relPath in writes {
            guard !relPath.isEmpty else { continue }
            let liveTargetURL = canonicalLiveRoot.appendingPathComponent(relPath, isDirectory: false)
            let validatedLiveURL = try canonicalizer.validatePath(liveTargetURL, intent: .write, authority: validationAuthority)
            let shadowSourceURL = shadowRootURL.appendingPathComponent(relPath, isDirectory: false)
            let canonicalSourceURL = shadowSourceURL.resolvingSymlinksInPath().standardizedFileURL
            guard SandboxTokens.isSubpath(canonicalSourceURL.path, withinRoot: shadowRootURL.path) else {
                throw .symlinkEscapeDetected(symlinkPath: shadowSourceURL.path, resolvedTarget: canonicalSourceURL.path)
            }
            validatedWritePairs.append((canonicalSourceURL, validatedLiveURL))
        }

        var validatedDeleteURLs: [URL] = []
        for relPath in delta.deletedRelativePaths {
            guard !relPath.isEmpty else { continue }
            let liveTargetURL = canonicalLiveRoot.appendingPathComponent(relPath, isDirectory: false)
            let validatedLiveURL = try canonicalizer.validatePath(liveTargetURL, intent: .write, authority: validationAuthority)
            validatedDeleteURLs.append(validatedLiveURL)
        }

        do {
            for (sourceURL, destinationURL) in validatedWritePairs {
                try fm.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                let data = try Data(contentsOf: sourceURL)
                try data.write(to: destinationURL, options: .atomic)
                if let perms = (try? fm.attributesOfItem(atPath: sourceURL.path))?[.posixPermissions] as? NSNumber {
                    try? fm.setAttributes([.posixPermissions: perms.intValue], ofItemAtPath: destinationURL.path)
                }
            }
            for deleteURL in validatedDeleteURLs where fm.fileExists(atPath: deleteURL.path) {
                try fm.removeItem(at: deleteURL)
                Self.pruneEmptyParentDirectories(from: deleteURL.deletingLastPathComponent(), stoppingAt: canonicalLiveRoot)
            }
            try? fm.removeItem(at: shadowRootURL)
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }
    }

    private func isolatedDiscardShadowWorkspace(_ delta: ShadowExecutionDelta) {
        let shadowURL = delta.shadowRootURL
        if FileManager.default.fileExists(atPath: shadowURL.path) {
            try? FileManager.default.removeItem(at: shadowURL)
        }
    }

    private func isolatedMakeDiffPreview(
        for delta: ShadowExecutionDelta,
        liveWorkspaceRootURL: URL
    ) -> (changedFiles: [AgentChangedFileItem], documentsByPath: [String: AgentFileDiffDocument]) {
        let liveRootURL = liveWorkspaceRootURL.resolvingSymlinksInPath().standardizedFileURL
        let shadowRootURL = delta.shadowRootURL.resolvingSymlinksInPath().standardizedFileURL
        var items: [AgentChangedFileItem] = []
        var documentsByPath: [String: AgentFileDiffDocument] = [:]

        let entries: [(String, AgentChangeKind)] = delta.createdRelativePaths.map { ($0, .added) }
            + delta.modifiedRelativePaths.map { ($0, .modified) }
            + delta.deletedRelativePaths.map { ($0, .deleted) }

        for (relPath, kind) in entries {
            let oldSpec: SandboxTokens.TextFileInspectionResult = (kind == .added)
                ? .empty
                : SandboxTokens.inspectTextFile(at: liveRootURL.appendingPathComponent(relPath))
            let newSpec: SandboxTokens.TextFileInspectionResult = (kind == .deleted)
                ? .empty
                : SandboxTokens.inspectTextFile(at: shadowRootURL.appendingPathComponent(relPath))
            let isBinary = oldSpec.isBinary || newSpec.isBinary

            let counts: (added: Int, deleted: Int)
            if isBinary {
                counts = (0, 0)
            } else if kind == .added {
                counts = (newSpec.lines.count, 0)
            } else if kind == .deleted {
                counts = (0, oldSpec.lines.count)
            } else {
                counts = AgentFileDiffDocument.computeLineDiffCounts(oldLines: oldSpec.lines, newLines: newSpec.lines)
            }

            let nsRel = relPath as NSString
            let dirPath = relPath.contains(SandboxTokens.pathSeparator) ? nsRel.deletingLastPathComponent : ""
            let fileItem = AgentChangedFileItem(
                directoryPath: dirPath,
                fileName: nsRel.lastPathComponent,
                kind: kind,
                addedLines: counts.added,
                deletedLines: counts.deleted,
                timestamp: delta.createdAt,
                actorTag: .mainAgent,
                workspaceRootPath: liveRootURL.path
            )
            let diffDoc = AgentFileDiffDocument.build(
                for: fileItem,
                oldLines: oldSpec.lines,
                newLines: newSpec.lines,
                isBinary: isBinary
            )
            items.append(fileItem)
            documentsByPath[fileItem.relativePath] = diffDoc
        }

        let sortedItems = AgentChangedFileItem.sortDeterministically(items)
        return (sortedItems, documentsByPath)
    }

    // MARK: - Вспомогательные функции клонирования и сканирования

    private func createShadowClone(from sourceRootURL: URL, to destinationURL: URL) throws(SandboxExecutionError) {
        let fm = FileManager.default
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: shadowWorkspacesRootURL, using: fm)
            if fm.fileExists(atPath: destinationURL.path) { try fm.removeItem(at: destinationURL) }
            if Darwin.clonefile(sourceRootURL.path, destinationURL.path, Self.clonefileNoFlags) != 0 {
                try fm.copyItem(at: sourceRootURL, to: destinationURL)
            }
            try fm.setAttributes([.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions], ofItemAtPath: destinationURL.path)
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }
    }

    private static func captureFileDigests(in rootURL: URL) throws(SandboxExecutionError) -> [String: String] {
        let fm = FileManager.default
        let rootPath = rootURL.path
        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsPackageDescendants]
        ) else { return [:] }

        var digests: [String: String] = [:]
        while let itemURL = enumerator.nextObject() as? URL {
            let name = itemURL.lastPathComponent
            if name == dsStoreFileName { continue }
            let rawRel = makeRelativePath(from: rootPath, to: itemURL.standardizedFileURL.path)
            if skippedGitInternalPrefixes.contains(where: { rawRel.hasPrefix($0) || "\(rawRel)/" == $0 }) {
                enumerator.skipDescendants()
                continue
            }
            guard let values = try? itemURL.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]) else {
                continue
            }
            if values.isSymbolicLink == true {
                let resolvedTarget = itemURL.resolvingSymlinksInPath().standardizedFileURL
                if !SandboxTokens.isSubpath(resolvedTarget.path, withinRoot: rootPath) {
                    throw .symlinkEscapeDetected(symlinkPath: itemURL.path, resolvedTarget: resolvedTarget.path)
                }
                continue
            }
            guard values.isRegularFile == true, !rawRel.isEmpty else { continue }
            if let data = try? Data(contentsOf: itemURL, options: .mappedIfSafe) {
                digests[rawRel] = SandboxTokens.sha256Hex(for: data)
            }
        }
        return digests
    }

    private static func diffDigests(
        before: [String: String],
        after: [String: String]
    ) -> (created: [String], modified: [String], deleted: [String]) {
        var created: [String] = [], modified: [String] = [], deleted: [String] = []
        for (path, newHash) in after {
            if let oldHash = before[path] {
                if oldHash != newHash { modified.append(path) }
            } else {
                created.append(path)
            }
        }
        for path in before.keys where after[path] == nil {
            deleted.append(path)
        }
        return (created.sorted(), modified.sorted(), deleted.sorted())
    }

    private static func makeRelativePath(from rootPath: String, to targetPath: String) -> String {
        guard targetPath != rootPath else { return "" }
        let prefix = rootPath == SandboxTokens.pathSeparator ? SandboxTokens.pathSeparator : "\(rootPath)/"
        return targetPath.hasPrefix(prefix) ? String(targetPath.dropFirst(prefix.count)) : targetPath
    }

    private static func pruneEmptyParentDirectories(from startURL: URL, stoppingAt rootURL: URL) {
        let fm = FileManager.default
        var current = startURL.standardizedFileURL
        let rootPath = rootURL.standardizedFileURL.path
        while current.path != rootPath && SandboxTokens.isSubpath(current.path, withinRoot: rootPath) {
            guard let items = try? fm.contentsOfDirectory(atPath: current.path), items.isEmpty else { break }
            try? fm.removeItem(at: current)
            current = current.deletingLastPathComponent().standardizedFileURL
        }
    }
}
