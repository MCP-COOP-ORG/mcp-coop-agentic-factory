// ABOUTME: EngineSandbox/Boundary/ShadowWorkspaceDryRunService.swift
// ROLE: Актор спекулятивного теневого прогона команд в APFS CoW-клоне, сверки SHA-256 дельты, предпросмотра диффа и атомарного промоушена/отката.
// BOUNDARIES: nonisolated, SE-0458; запрещены мутация живого воркспейса во время dry-run, дублирование SHA-256 и платформенные UI-фреймворки.
// CONTEXT: Реализует ShadowWorkspaceDryRunning поверх Darwin.clonefile и SandboxExecuting для безопасного предпросмотра рискованных команд в EngineRuntime.

package import Domain
package import Foundation
import Darwin

/// Константы спекулятивного теневого прогона APFS Copy-on-Write.
enum ShadowDryRunTokens: Sendable {
    static let clonefileNoFlags: UInt32 = 0
    static let dsStoreFileName = ".DS_Store"
    static let skippedGitInternalPrefixes: [String] = [".git/objects/", ".git/logs/"]
    static let skippedHeavyDirectoryNames: Set<String> = [
        ".build", "DerivedData", "node_modules", ".swiftpm", "xcuserdata",
        ".venv", "venv", "__pycache__", "target", "dist"
    ]
    static let missingShadowRootMessagePrefix = "Shadow workspace directory no longer exists at '"
    static let missingShadowRootMessageSuffix = "'."
}

/// Контракт спекулятивного выполнения мутирующих команд в изолированном теневом клоне рабочей области.
package protocol ShadowWorkspaceDryRunning: Sendable {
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
}

package extension ShadowWorkspaceDryRunning {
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

/// Выполняет команды в эфемерном клоне `~/.mcp-coop/sandbox/shadow/<UUID>` (`0o700`), сверяет `SHA-256` снимки до и
/// после,
/// блокирует мутации `ProtectedPathPolicy` и поддерживает атомарный перенос дельты в живой воркспейс.
package actor ShadowWorkspaceDryRunService: ShadowWorkspaceDryRunning {
    package static let shared = ShadowWorkspaceDryRunService()

    package nonisolated let shadowWorkspacesRootURL: URL
    private let canonicalizer: PathCanonicalizer

    package init(
        shadowWorkspacesRootURL: URL = SandboxTokens.shadowWorkspacesRootURL(),
        canonicalizer: PathCanonicalizer = PathCanonicalizer()
    ) {
        self.shadowWorkspacesRootURL = shadowWorkspacesRootURL
        self.canonicalizer = canonicalizer
    }

    package func executeDryRun(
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
            let context = ShadowRunContext(
                shadowID: shadowID,
                command: command,
                commandLine: commandLine,
                liveRootURL: liveRootURL,
                workDirURL: workDirURL,
                shadowRootURL: shadowRootURL,
                authority: authority,
                forceManualReview: forceManualReview
            )
            let executionResult = try await runCommandInShadowRoot(
                context: context,
                sandboxExecutor: sandboxExecutor,
                egressProxyEndpoint: egressProxyEndpoint
            )
            return try buildDryRunOutcome(
                context: context,
                beforeDigests: beforeDigests,
                executionResult: executionResult
            )
        } catch {
            try? FileManager.default.removeItem(at: shadowRootURL)
            throw error
        }
    }

    private struct ShadowRunContext {
        let shadowID: UUID
        let command: SandboxCommandSpec
        let commandLine: String
        let liveRootURL: URL
        let workDirURL: URL
        let shadowRootURL: URL
        let authority: WorkspaceAuthority
        let forceManualReview: Bool
    }

    private func runCommandInShadowRoot(
        context: ShadowRunContext,
        sandboxExecutor: any SandboxExecuting,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        let relativeWorkDir = PathCanonicalizer.relativePath(
            fromRootPath: context.liveRootURL.path,
            toTargetPath: context.workDirURL.path
        )
        let shadowWorkDirURL = relativeWorkDir.isEmpty
            ? context.shadowRootURL
            : context.shadowRootURL.appendingPathComponent(relativeWorkDir, isDirectory: true)
        let shadowCommand = SandboxCommandSpec(
            executablePath: context.command.executablePath,
            arguments: context.command.arguments,
            workingDirectoryURL: shadowWorkDirURL,
            additionalEnvironment: context.command.additionalEnvironment,
            stdinPayload: context.command.stdinPayload,
            timeoutMilliseconds: context.command.timeoutMilliseconds,
            tier: context.command.tier
        )
        let shadowAuthority = context.authority.replacingRootDirectory(
            context.shadowRootURL,
            preserveCheckoutContext: false
        )
        return try await sandboxExecutor.execute(
            command: shadowCommand,
            authority: shadowAuthority,
            egressProxyEndpoint: egressProxyEndpoint
        )
    }

    private func buildDryRunOutcome(
        context: ShadowRunContext,
        beforeDigests: [String: String],
        executionResult: SandboxExecutionResult
    ) throws(SandboxExecutionError) -> ShadowDryRunOutcome {
        let afterDigests = try Self.captureFileDigests(in: context.shadowRootURL)
        let (created, modified, deleted) = Self.diffDigests(before: beforeDigests, after: afterDigests)

        for changedPath in created + modified + deleted {
            if ProtectedPathPolicy.isWriteProtected(relativePath: changedPath) {
                try? FileManager.default.removeItem(at: context.shadowRootURL)
                throw PathBoundaryError.protectedPathMutationAttempt(relativePath: changedPath)
            }
        }

        let delta = ShadowExecutionDelta(
            id: context.shadowID,
            sessionID: context.authority.sessionID,
            commandLine: context.commandLine,
            executedTier: context.command.tier,
            shadowRootPath: context.shadowRootURL.path,
            createdRelativePaths: created,
            modifiedRelativePaths: modified,
            deletedRelativePaths: deleted,
            forceManualReview: context.forceManualReview
        )
        if delta.isEmpty {
            try? FileManager.default.removeItem(at: context.shadowRootURL)
        }
        return ShadowDryRunOutcome(executionResult: executionResult, delta: delta)
    }

    package func commitDeltaToWorkspace(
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
        if !writes.isEmpty, !fm.fileExists(atPath: shadowRootURL.path) {
            throw .snapshotCreationFailed(
                reason: "\(ShadowDryRunTokens.missingShadowRootMessagePrefix)\(shadowRootURL.path)\(ShadowDryRunTokens.missingShadowRootMessageSuffix)"
            )
        }

        let validatedWritePairs = try collectValidatedWritePairs(
            writes: writes,
            canonicalLiveRoot: canonicalLiveRoot,
            shadowRootURL: shadowRootURL,
            validationAuthority: validationAuthority
        )
        let validatedDeleteURLs = try collectValidatedDeleteURLs(
            deletedPaths: delta.deletedRelativePaths,
            canonicalLiveRoot: canonicalLiveRoot,
            validationAuthority: validationAuthority
        )

        do {
            for (sourceURL, destinationURL) in validatedWritePairs {
                try fm.createDirectory(
                    at: destinationURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                let data = try Data(contentsOf: sourceURL)
                try data.write(to: destinationURL, options: .atomic)
                if let perms = (try? fm.attributesOfItem(atPath: sourceURL.path))?[.posixPermissions] as? NSNumber {
                    try? fm.setAttributes([.posixPermissions: perms.intValue], ofItemAtPath: destinationURL.path)
                }
            }
            for deleteURL in validatedDeleteURLs where fm.fileExists(atPath: deleteURL.path) {
                try fm.removeItem(at: deleteURL)
                Self.pruneEmptyParentDirectories(
                    from: deleteURL.deletingLastPathComponent(),
                    stoppingAt: canonicalLiveRoot
                )
            }
            try? fm.removeItem(at: shadowRootURL)
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }
    }

    private func collectValidatedWritePairs(
        writes: [String],
        canonicalLiveRoot: URL,
        shadowRootURL: URL,
        validationAuthority: WorkspaceAuthority
    ) throws(SandboxExecutionError) -> [(source: URL, destination: URL)] {
        var validatedWritePairs: [(source: URL, destination: URL)] = []
        for relPath in writes {
            guard !relPath.isEmpty else { continue }
            let liveTargetURL = canonicalLiveRoot.appendingPathComponent(relPath, isDirectory: false)
            let validatedLiveURL = try canonicalizer.validatePath(
                liveTargetURL,
                intent: .write,
                authority: validationAuthority
            )
            let shadowSourceURL = shadowRootURL.appendingPathComponent(relPath, isDirectory: false)
            let canonicalSourceURL = shadowSourceURL.resolvingSymlinksInPath().standardizedFileURL
            guard SandboxTokens.isSubpath(canonicalSourceURL.path, withinRoot: shadowRootURL.path) else {
                throw .symlinkEscapeDetected(
                    symlinkPath: shadowSourceURL.path,
                    resolvedTarget: canonicalSourceURL.path
                )
            }
            validatedWritePairs.append((canonicalSourceURL, validatedLiveURL))
        }
        return validatedWritePairs
    }

    private func collectValidatedDeleteURLs(
        deletedPaths: [String],
        canonicalLiveRoot: URL,
        validationAuthority: WorkspaceAuthority
    ) throws(SandboxExecutionError) -> [URL] {
        var validatedDeleteURLs: [URL] = []
        for relPath in deletedPaths {
            guard !relPath.isEmpty else { continue }
            let liveTargetURL = canonicalLiveRoot.appendingPathComponent(relPath, isDirectory: false)
            let validatedLiveURL = try canonicalizer.validatePath(
                liveTargetURL,
                intent: .write,
                authority: validationAuthority
            )
            validatedDeleteURLs.append(validatedLiveURL)
        }
        return validatedDeleteURLs
    }

    package func discardShadowWorkspace(_ delta: ShadowExecutionDelta) {
        let shadowURL = delta.shadowRootURL
        if FileManager.default.fileExists(atPath: shadowURL.path) {
            try? FileManager.default.removeItem(at: shadowURL)
        }
    }

    package func makeDiffPreview(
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

            let counts: (added: Int, deleted: Int) = if isBinary {
                (0, 0)
            } else if kind == .added {
                (newSpec.lines.count, 0)
            } else if kind == .deleted {
                (0, oldSpec.lines.count)
            } else {
                AgentFileDiffDocument.computeLineDiffCounts(oldLines: oldSpec.lines, newLines: newSpec.lines)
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
                actorTag: .defaultRoot,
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

    // MARK: - Приватные помощники APFS-клонирования и SHA-256 сверки

    private func createShadowClone(from sourceRootURL: URL, to destinationURL: URL) throws(SandboxExecutionError) {
        let fm = FileManager.default
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: shadowWorkspacesRootURL, using: fm)
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            // Пути C-строк передаются синхронно на время вызова Darwin.clonefile без удержания указателей.
            if unsafe Darwin
                .clonefile(sourceRootURL.path, destinationURL.path, ShadowDryRunTokens.clonefileNoFlags) != 0 {
                try fm.copyItem(at: sourceRootURL, to: destinationURL)
            }
            try fm.setAttributes(
                [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions],
                ofItemAtPath: destinationURL.path
            )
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
        ) else {
            return [:]
        }

        var digests: [String: String] = [:]
        while let itemURL = enumerator.nextObject() as? URL {
            let name = itemURL.lastPathComponent
            if name == ShadowDryRunTokens.dsStoreFileName {
                continue
            }
            if ShadowDryRunTokens.skippedHeavyDirectoryNames.contains(name) {
                enumerator.skipDescendants()
                continue
            }
            let rawRel = PathCanonicalizer.relativePath(
                fromRootPath: rootPath,
                toTargetPath: itemURL.standardizedFileURL.path
            )
            if ShadowDryRunTokens.skippedGitInternalPrefixes.contains(where: {
                rawRel.hasPrefix($0) || $0 == "\(rawRel)\(SandboxTokens.pathSeparator)"
            }) {
                enumerator.skipDescendants()
                continue
            }
            guard let values = try? itemURL.resourceValues(
                forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]
            ) else {
                continue
            }
            if values.isSymbolicLink == true {
                let resolvedTarget = itemURL.resolvingSymlinksInPath().standardizedFileURL
                if !SandboxTokens.isSubpath(resolvedTarget.path, withinRoot: rootPath) {
                    throw .symlinkEscapeDetected(symlinkPath: itemURL.path, resolvedTarget: resolvedTarget.path)
                }
                continue
            }
            guard values.isRegularFile == true, !rawRel.isEmpty else {
                continue
            }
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
        var created: [String] = []
        var modified: [String] = []
        var deleted: [String] = []
        for (path, newHash) in after {
            if let oldHash = before[path] {
                if oldHash != newHash {
                    modified.append(path)
                }
            } else {
                created.append(path)
            }
        }
        for path in before.keys where after[path] == nil {
            deleted.append(path)
        }
        return (created.sorted(), modified.sorted(), deleted.sorted())
    }

    private static func pruneEmptyParentDirectories(from startURL: URL, stoppingAt rootURL: URL) {
        let fm = FileManager.default
        var current = startURL.standardizedFileURL
        let rootPath = rootURL.standardizedFileURL.path
        while current.path != rootPath, SandboxTokens.isSubpath(current.path, withinRoot: rootPath) {
            guard let items = try? fm.contentsOfDirectory(atPath: current.path), items.isEmpty else {
                break
            }
            try? fm.removeItem(at: current)
            current = current.deletingLastPathComponent().standardizedFileURL
        }
    }
}
