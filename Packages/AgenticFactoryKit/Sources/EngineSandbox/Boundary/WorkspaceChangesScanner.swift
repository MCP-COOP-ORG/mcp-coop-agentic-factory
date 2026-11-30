// ABOUTME: EngineSandbox/Boundary/WorkspaceChangesScanner.swift
// ROLE: Безопасное сканирование изменений рабочей области (Git status/numstat/unpushed commits и APFS/Scratch фоллбэк) с защитой границ.
// BOUNDARIES: nonisolated; запрещены низкоуровневый парсинг строк porcelain/log (делегируется в GitStatusOutputParser) и UI-зависимости.
// CONTEXT: Собирает WorkspaceChangesScanResult поверх SafeGitCommandRunner и PathCanonicalizer для FeatureSourceControl через порты AppComposition.

package import Domain
import Foundation

/// Безопасный сканер изменённых файлов и локальных коммитов рабочей области сессии.
/// В Git-репозиториях опрашивает `SafeGitCommandRunner` и разбирает вывод через `GitStatusOutputParser`,
/// а в `Scratch`-песочницах и APFS-снапшотах без Git выполняет ограниченное по памяти (`<= 1 MB`) сканирование дерева.
package struct WorkspaceChangesScanner: Sendable {
    private let gitRunner: SafeGitCommandRunner
    let canonicalizer: PathCanonicalizer

    package init(
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner(),
        canonicalizer: PathCanonicalizer = PathCanonicalizer()
    ) {
        self.gitRunner = gitRunner
        self.canonicalizer = canonicalizer
    }

    /// Выполняет полное безопасное сканирование изменений в активной корневой директории `authority`.
    @concurrent
    package func scanChanges(for authority: WorkspaceAuthority) async -> WorkspaceChangesScanResult {
        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        guard FileManager.default.fileExists(atPath: rootURL.path) else {
            return WorkspaceChangesScanResult()
        }

        if gitRunner.isGitRepository(at: rootURL) {
            return await scanGitRepository(rootURL: rootURL, authority: authority)
        }

        return scanNonGitWorkspace(rootURL: rootURL, authority: authority)
    }

    // MARK: - Сканирование Git-репозитория и связанных git worktree

    private func scanGitRepository(
        rootURL: URL,
        authority: WorkspaceAuthority
    ) async -> WorkspaceChangesScanResult {
        async let branchNameTask = gitRunner.detectCurrentBranchAsync(in: rootURL)
        async let availableBranchesTask = gitRunner.listLocalBranchesAsync(in: rootURL)
        async let unpushedCommitsTask = collectUnpushedCommits(in: rootURL)
        async let numstatMapTask = collectGitNumstat(in: rootURL)
        async let statusOutputTask = gitRunner.runGitAsync(
            subcommandArguments: [
                SandboxTokens.gitSubcommandStatus,
                SandboxTokens.gitFlagPorcelainV1,
                SandboxTokens.gitFlagNullTerminated,
                SandboxTokens.gitFlagUntrackedAll
            ],
            in: rootURL
        )

        let (branchName, availableBranches, unpushedCommits, numstatMap, statusOutput) = await (
            branchNameTask,
            availableBranchesTask,
            unpushedCommitsTask,
            numstatMapTask,
            statusOutputTask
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
        let scanContext = GitFileScanContext(
            rootURL: rootURL,
            authority: authority,
            numstatMap: numstatMap,
            timestamp: Date()
        )
        let collected = collectGitChangedFiles(statusEntries: statusEntries, context: scanContext)

        return WorkspaceChangesScanResult(
            changedFiles: AgentChangedFileItem.sortDeterministically(collected.changedFiles),
            unpushedCommits: unpushedCommits,
            detectedBranchName: branchName,
            availableBranches: availableBranches,
            isGitRepository: true,
            securityWarnings: collected.securityWarnings
        )
    }

    private func collectGitChangedFiles(
        statusEntries: [GitPorcelainStatusEntry],
        context: GitFileScanContext
    ) -> (changedFiles: [AgentChangedFileItem], securityWarnings: [WorkspaceChangeSecurityWarning]) {
        var changedFiles: [AgentChangedFileItem] = []
        var securityWarnings: [WorkspaceChangeSecurityWarning] = []
        var seenRelativePaths: Set<String> = []

        for statusEntry in statusEntries {
            if let item = buildValidatedGitChangedFile(
                statusEntry: statusEntry,
                context: context,
                seenRelativePaths: &seenRelativePaths,
                securityWarnings: &securityWarnings
            ) {
                changedFiles.append(item)
            }
        }
        return (changedFiles, securityWarnings)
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

    private func collectUnpushedCommits(in rootURL: URL) async -> [AgentUnpushedCommitItem] {
        let headVerify = await gitRunner.runGitAsync(
            subcommandArguments: [
                SandboxTokens.gitSubcommandRevParse,
                SandboxTokens.gitFlagVerify,
                SandboxTokens.gitHeadRefLiteral
            ],
            in: rootURL
        )
        guard headVerify.isSuccess else { return [] }

        let logArguments = await [SandboxTokens.gitSubcommandLog]
            + resolveUnpushedRevisionArguments(in: rootURL)
            + [
                SandboxTokens.gitUnpushedCommitsMaxCountFlag,
                SandboxTokens.gitUnpushedLogFormatFlag,
                SandboxTokens.gitFlagNumstat
            ]
        let logOutput = await gitRunner.runGitAsync(subcommandArguments: logArguments, in: rootURL)
        let rawLog = logOutput.stdoutUTF8
        guard logOutput.isSuccess, !rawLog.isEmpty else { return [] }
        return GitStatusOutputParser.parseUnpushedCommitsLog(rawLog)
    }

    private func resolveUnpushedRevisionArguments(in rootURL: URL) async -> [String] {
        let upstreamCheck = await gitRunner.runGitAsync(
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

        let remotesCheck = await gitRunner.runGitAsync(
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

    private func collectGitNumstat(in rootURL: URL) async -> [String: (added: Int, deleted: Int)] {
        let headDiffOutput = await gitRunner.runGitAsync(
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
        let unstagedOutput = await gitRunner.runGitAsync(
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

        let stagedOutput = await gitRunner.runGitAsync(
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
}
