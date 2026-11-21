// ABOUTME: EngineSandbox/Boundary/WorkspaceChangesScanner.swift
// ROLE: Безопасное сканирование изменений рабочей области (Git status/numstat/unpushed commits и APFS/Scratch фоллбэк) с защитой границ.
// BOUNDARIES: Запрещены низкоуровневый парсинг строк porcelain/log (делегируется в GitStatusOutputParser) и UI-зависимости.
// CONTEXT: Модуль EngineSandbox (Boundary) пакета AgenticFactoryKit.

package import Domain
import Foundation

/// Безопасный сканер изменённых файлов и локальных коммитов рабочей области сессии.
/// В Git-репозиториях опрашивает `SafeGitCommandRunner` и разбирает вывод через `GitStatusOutputParser`,
/// а в `Scratch`-песочницах и APFS-снапшотах без Git выполняет ограниченное по памяти (`<= 1 MB`) сканирование дерева.
package struct WorkspaceChangesScanner: WorkspaceChangesScanning, Sendable {
    private let gitRunner: SafeGitCommandRunner
    private let canonicalizer: PathCanonicalizer

    package init(
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner(),
        canonicalizer: PathCanonicalizer = PathCanonicalizer()
    ) {
        self.gitRunner = gitRunner
        self.canonicalizer = canonicalizer
    }

    /// Выполняет полное безопасное сканирование изменений в активной корневой директории `authority`.
    // swiftlint:disable:next async_without_await
    package func scanChanges(for authority: WorkspaceAuthority) async -> WorkspaceChangesScanResult {
        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        guard FileManager.default.fileExists(atPath: rootURL.path) else {
            return WorkspaceChangesScanResult()
        }

        if gitRunner.isGitRepository(at: rootURL) {
            return scanGitRepository(rootURL: rootURL, authority: authority)
        }

        return scanNonGitWorkspace(rootURL: rootURL, authority: authority)
    }

    // MARK: - Сканирование Git-репозитория и связанных git worktree

    private func scanGitRepository(
        rootURL: URL,
        authority: WorkspaceAuthority
    ) -> WorkspaceChangesScanResult {
        let branchName = gitRunner.detectCurrentBranch(in: rootURL)
        let availableBranches = gitRunner.listLocalBranches(in: rootURL)
        let unpushedCommits = collectUnpushedCommits(in: rootURL)
        let numstatMap = collectGitNumstat(in: rootURL)
        let statusOutput = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandStatus,
                SandboxTokens.gitFlagPorcelainV1,
                SandboxTokens.gitFlagNullTerminated,
                SandboxTokens.gitFlagUntrackedAll
            ],
            in: rootURL
        )

        guard statusOutput.isSuccess else {
            return WorkspaceChangesScanResult(
                changedFiles: [],
                unpushedCommits: unpushedCommits,
                detectedBranchName: branchName,
                availableBranches: availableBranches,
                isGitRepository: true,
                securityWarnings: []
            )
        }

        let statusEntries = GitStatusOutputParser.parsePorcelainV1Status(statusOutput.stdout)
        var changedFiles: [AgentChangedFileItem] = []
        var securityWarnings: [WorkspaceChangeSecurityWarning] = []
        var seenRelativePaths: Set<String> = []
        let scanContext = GitFileScanContext(
            rootURL: rootURL,
            authority: authority,
            numstatMap: numstatMap,
            timestamp: Date()
        )

        for statusEntry in statusEntries {
            if let item = buildValidatedGitChangedFile(
                statusEntry: statusEntry,
                context: scanContext,
                seenRelativePaths: &seenRelativePaths,
                securityWarnings: &securityWarnings
            ) {
                changedFiles.append(item)
            }
        }

        return WorkspaceChangesScanResult(
            changedFiles: AgentChangedFileItem.sortDeterministically(changedFiles),
            unpushedCommits: unpushedCommits,
            detectedBranchName: branchName,
            availableBranches: availableBranches,
            isGitRepository: true,
            securityWarnings: securityWarnings
        )
    }

    private struct GitFileScanContext {
        let rootURL: URL
        let authority: WorkspaceAuthority
        let numstatMap: [String: (added: Int, deleted: Int)]
        let timestamp: Date
    }

    private func buildValidatedGitChangedFile(
        statusEntry: GitPorcelainStatusEntry,
        context: GitFileScanContext,
        seenRelativePaths: inout Set<String>,
        securityWarnings: inout [WorkspaceChangeSecurityWarning]
    ) -> AgentChangedFileItem? {
        let rawRelativePath = statusEntry.relativePath
        let kind = statusEntry.kind

        if ProtectedPathPolicy.isWriteProtected(relativePath: rawRelativePath) {
            securityWarnings.append(.protectedPathModified(relativePath: rawRelativePath))
        }

        let candidateFileURL = context.rootURL.appendingPathComponent(rawRelativePath)
        var validatedFileURL = candidateFileURL
        if kind != .deleted {
            do {
                validatedFileURL = try canonicalizer.validatePath(
                    candidateFileURL,
                    intent: .read,
                    authority: context.authority
                )
            } catch let .symlinkEscapeDetected(symlinkPath, _) {
                securityWarnings.append(.symlinkEscapeBlocked(path: symlinkPath))
                return nil
            } catch let .pathOutsideBoundary(outsidePath, _) {
                securityWarnings.append(.symlinkEscapeBlocked(path: outsidePath))
                return nil
            } catch {
                return nil
            }
        } else {
            let standardizedCandidate = candidateFileURL.standardizedFileURL
            guard SandboxTokens.isSubpath(standardizedCandidate.path, withinRoot: context.rootURL.path) else {
                securityWarnings.append(.symlinkEscapeBlocked(path: candidateFileURL.path))
                return nil
            }
        }

        guard seenRelativePaths.insert(rawRelativePath).inserted else {
            return nil
        }

        let (addedLines, deletedLines) = resolveGitLineStats(
            for: rawRelativePath,
            kind: kind,
            validatedFileURL: validatedFileURL,
            numstatMap: context.numstatMap
        )

        return GitStatusOutputParser.makeChangedFileItem(
            relativePath: rawRelativePath,
            kind: kind,
            addedLines: addedLines,
            deletedLines: deletedLines,
            timestamp: context.timestamp,
            workspaceRootPath: context.rootURL.path
        )
    }

    private func collectUnpushedCommits(in rootURL: URL) -> [AgentUnpushedCommitItem] {
        let headVerify = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandRevParse,
                SandboxTokens.gitFlagVerify,
                SandboxTokens.gitHeadRefLiteral
            ],
            in: rootURL
        )
        guard headVerify.isSuccess else { return [] }

        let logArguments = [SandboxTokens.gitSubcommandLog]
            + resolveUnpushedRevisionArguments(in: rootURL)
            + [
                SandboxTokens.gitUnpushedCommitsMaxCountFlag,
                SandboxTokens.gitUnpushedLogFormatFlag,
                SandboxTokens.gitFlagNumstat
            ]
        let logOutput = gitRunner.runGit(subcommandArguments: logArguments, in: rootURL)
        let rawLog = logOutput.stdoutUTF8
        guard logOutput.isSuccess, !rawLog.isEmpty else { return [] }
        return GitStatusOutputParser.parseUnpushedCommitsLog(rawLog)
    }

    private func resolveUnpushedRevisionArguments(in rootURL: URL) -> [String] {
        let upstreamCheck = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandRevParse,
                SandboxTokens.gitFlagAbbrevRef,
                SandboxTokens.gitFlagSymbolicFullName,
                SandboxTokens.gitUpstreamRefExpression
            ],
            in: rootURL
        )
        if upstreamCheck.isSuccess, !upstreamCheck.stdoutUTF8.isEmpty {
            return [SandboxTokens.gitUpstreamRangeToHead]
        }

        let remotesCheck = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandForEachRef,
                SandboxTokens.gitFlagCountOne,
                SandboxTokens.gitRefsRemotesPrefix
            ],
            in: rootURL
        )
        if remotesCheck.isSuccess, !remotesCheck.stdoutUTF8.isEmpty {
            return [SandboxTokens.gitHeadRefLiteral, SandboxTokens.gitFlagNot, SandboxTokens.gitFlagRemotes]
        }

        return [SandboxTokens.gitHeadRefLiteral]
    }

    private func collectGitNumstat(in rootURL: URL) -> [String: (added: Int, deleted: Int)] {
        let headDiffOutput = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandDiff,
                SandboxTokens.gitHeadRefLiteral,
                SandboxTokens.gitFlagNumstat,
                SandboxTokens.gitFlagNullTerminated
            ],
            in: rootURL
        )
        if headDiffOutput.isSuccess {
            return GitStatusOutputParser.parseNumstatNullTerminated(headDiffOutput.stdout)
        }

        var combined: [String: (added: Int, deleted: Int)] = [:]
        let unstagedOutput = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandDiff,
                SandboxTokens.gitFlagNumstat,
                SandboxTokens.gitFlagNullTerminated
            ],
            in: rootURL
        )
        if unstagedOutput.isSuccess {
            GitStatusOutputParser.mergeNumstatMap(
                &combined,
                with: GitStatusOutputParser.parseNumstatNullTerminated(unstagedOutput.stdout)
            )
        }

        let stagedOutput = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandDiff,
                SandboxTokens.gitFlagCached,
                SandboxTokens.gitFlagNumstat,
                SandboxTokens.gitFlagNullTerminated
            ],
            in: rootURL
        )
        if stagedOutput.isSuccess {
            GitStatusOutputParser.mergeNumstatMap(
                &combined,
                with: GitStatusOutputParser.parseNumstatNullTerminated(stagedOutput.stdout)
            )
        }

        return combined
    }

    private func resolveGitLineStats(
        for relativePath: String,
        kind: AgentChangeKind,
        validatedFileURL: URL,
        numstatMap: [String: (added: Int, deleted: Int)]
    ) -> (added: Int, deleted: Int) {
        if let stats = numstatMap[relativePath] {
            if kind == .added, stats.added == 0 {
                return (added: GitStatusOutputParser.countLinesInTextFileIfSafe(at: validatedFileURL), deleted: 0)
            }
            return stats
        }
        if kind == .added {
            return (added: GitStatusOutputParser.countLinesInTextFileIfSafe(at: validatedFileURL), deleted: 0)
        }
        return (added: 0, deleted: 0)
    }

    // MARK: - Сканирование Non-Git папок, APFS CoW снапшотов и Scratch-песочниц

    private func scanNonGitWorkspace(
        rootURL: URL,
        authority: WorkspaceAuthority
    ) -> WorkspaceChangesScanResult {
        let projectRootURL = authority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        if authority.isIsolatedWorktreeActive,
           projectRootURL.path != rootURL.path,
           FileManager.default.fileExists(atPath: projectRootURL.path) {
            return scanIsolatedAPFSSnapshotDiff(
                snapshotRootURL: rootURL,
                baseProjectRootURL: projectRootURL,
                authority: authority
            )
        }

        let (snapshotFiles, securityWarnings) = enumerateValidatedRelativeFiles(in: rootURL, authority: authority)
        let now = Date()
        let changedFiles = snapshotFiles.map { relativePath, validatedURL in
            GitStatusOutputParser.makeChangedFileItem(
                relativePath: relativePath,
                kind: .added,
                addedLines: GitStatusOutputParser.countLinesInTextFileIfSafe(at: validatedURL),
                deletedLines: 0,
                timestamp: now,
                workspaceRootPath: rootURL.path
            )
        }

        return WorkspaceChangesScanResult(
            changedFiles: AgentChangedFileItem.sortDeterministically(changedFiles),
            detectedBranchName: nil,
            isGitRepository: false,
            securityWarnings: securityWarnings
        )
    }

    private func scanIsolatedAPFSSnapshotDiff(
        snapshotRootURL: URL,
        baseProjectRootURL: URL,
        authority: WorkspaceAuthority
    ) -> WorkspaceChangesScanResult {
        let (snapshotFiles, securityWarnings) = enumerateValidatedRelativeFiles(
            in: snapshotRootURL,
            authority: authority
        )
        let baseAuthority = authority.replacingRootDirectory(baseProjectRootURL, preserveCheckoutContext: false)
        let (baseFiles, _) = enumerateValidatedRelativeFiles(in: baseProjectRootURL, authority: baseAuthority)

        let allRelativePaths = Set(snapshotFiles.keys).union(baseFiles.keys)
        let now = Date()
        let changedFiles = allRelativePaths.compactMap { relativePath in
            makeAPFSChangedFileItem(
                relativePath: relativePath,
                snapshotFileURL: snapshotFiles[relativePath],
                baseFileURL: baseFiles[relativePath],
                snapshotRootPath: snapshotRootURL.path,
                timestamp: now
            )
        }

        return WorkspaceChangesScanResult(
            changedFiles: AgentChangedFileItem.sortDeterministically(changedFiles),
            detectedBranchName: nil,
            isGitRepository: false,
            securityWarnings: securityWarnings
        )
    }

    private func makeAPFSChangedFileItem(
        relativePath: String,
        snapshotFileURL: URL?,
        baseFileURL: URL?,
        snapshotRootPath: String,
        timestamp: Date
    ) -> AgentChangedFileItem? {
        switch (snapshotFileURL, baseFileURL) {
        case (let newURL?, nil):
            return GitStatusOutputParser.makeChangedFileItem(
                relativePath: relativePath,
                kind: .added,
                addedLines: GitStatusOutputParser.countLinesInTextFileIfSafe(at: newURL),
                deletedLines: 0,
                timestamp: timestamp,
                workspaceRootPath: snapshotRootPath
            )
        case (nil, let oldURL?):
            return GitStatusOutputParser.makeChangedFileItem(
                relativePath: relativePath,
                kind: .deleted,
                addedLines: 0,
                deletedLines: GitStatusOutputParser.countLinesInTextFileIfSafe(at: oldURL),
                timestamp: timestamp,
                workspaceRootPath: snapshotRootPath
            )
        case let (newURL?, oldURL?):
            guard !FileManager.default.contentsEqual(atPath: newURL.path, andPath: oldURL.path) else {
                return nil
            }
            let (added, deleted) = GitStatusOutputParser.computeTextDiffStatsIfSafe(
                oldFileURL: oldURL,
                newFileURL: newURL
            )
            return GitStatusOutputParser.makeChangedFileItem(
                relativePath: relativePath,
                kind: .modified,
                addedLines: added,
                deletedLines: deleted,
                timestamp: timestamp,
                workspaceRootPath: snapshotRootPath
            )
        case (nil, nil):
            return nil
        }
    }

    private func enumerateValidatedRelativeFiles(
        in rootURL: URL,
        authority: WorkspaceAuthority
    ) -> (files: [String: URL], warnings: [WorkspaceChangeSecurityWarning]) {
        let fileManager = FileManager.default
        let resourceKeys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]
        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: resourceKeys,
            options: []
        ) else {
            return ([:], [])
        }

        var files: [String: URL] = [:]
        var warnings: [WorkspaceChangeSecurityWarning] = []
        let rootPrefix = rootURL.path.hasSuffix(SandboxTokens.pathSeparator)
            ? rootURL.path
            : "\(rootURL.path)\(SandboxTokens.pathSeparator)"

        for case let itemURL as URL in enumerator {
            let standardizedItemPath = itemURL.standardizedFileURL.path
            guard standardizedItemPath.hasPrefix(rootPrefix) else { continue }
            let relativePath = String(standardizedItemPath.dropFirst(rootPrefix.count))
            guard !relativePath.isEmpty else { continue }

            if GitStatusOutputParser.shouldSkipInternalEntry(relativePath: relativePath) {
                enumerator.skipDescendants()
                continue
            }

            guard isRegularOrSymlinkItem(itemURL, resourceKeys: resourceKeys, fileManager: fileManager) else {
                continue
            }

            if ProtectedPathPolicy.isWriteProtected(relativePath: relativePath) {
                warnings.append(.protectedPathModified(relativePath: relativePath))
            }

            if let validatedURL = validateEnumeratedFile(
                itemURL: itemURL,
                authority: authority,
                fileManager: fileManager,
                warnings: &warnings
            ) {
                files[relativePath] = validatedURL
            }
        }

        return (files, warnings)
    }

    private func isRegularOrSymlinkItem(
        _ itemURL: URL,
        resourceKeys: [URLResourceKey],
        fileManager: FileManager
    ) -> Bool {
        let values = try? itemURL.resourceValues(forKeys: Set(resourceKeys))
        let isSymlink = (values?.isSymbolicLink == true)
            || ((try? fileManager.destinationOfSymbolicLink(atPath: itemURL.path)) != nil)
        let isDirectory = values?.isDirectory ?? false
        let isRegularFile = values?.isRegularFile ?? false
        if isDirectory, !isSymlink {
            return false
        }
        return isRegularFile || isSymlink
    }

    private func validateEnumeratedFile(
        itemURL: URL,
        authority: WorkspaceAuthority,
        fileManager: FileManager,
        warnings: inout [WorkspaceChangeSecurityWarning]
    ) -> URL? {
        do {
            let validatedURL = try canonicalizer.validatePath(itemURL, intent: .read, authority: authority)
            var isTargetDirectory: ObjCBool = false
            // Передача локального ObjCBool по адресу валидна на время синхронного вызова fileExists.
            if unsafe fileManager.fileExists(atPath: validatedURL.path, isDirectory: &isTargetDirectory),
               !isTargetDirectory.boolValue {
                return validatedURL
            }
        } catch let .symlinkEscapeDetected(symlinkPath, _) {
            warnings.append(.symlinkEscapeBlocked(path: symlinkPath))
        } catch let .pathOutsideBoundary(outsidePath, _) {
            warnings.append(.symlinkEscapeBlocked(path: outsidePath))
        } catch {
            return nil
        }
        return nil
    }
}
