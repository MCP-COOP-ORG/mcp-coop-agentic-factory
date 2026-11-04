//
//  WorkspaceChangesScanner.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Безопасный сканер изменений рабочей области сессии (Git status/numstat -z + APFS/Scratch фоллбэк) с защитой от симлинк-побегов и детекцией модификаций ProtectedPathPolicy (AC-4, AC-5 / 2026 Safe Diff Scanner / Sendable)
//

import Foundation

/// Безопасный сканер изменённых файлов рабочей области сессии для вкладки `Inspector -> Changes` (`AC-4`, `AC-5`).
/// В Git-репозиториях и связанных `git worktree` вычисляет статусы `Added / Modified / Deleted` и счётчики строк `+N / -M`
/// через `SafeGitCommandRunner` (`git status --porcelain=v1 -z -uall` и `git diff HEAD --numstat -z`),
/// а в `Scratch`-песочницах и APFS-снапшотах без Git выполняет ограниченное по памяти (`<= 1 MB`) сканирование дерева.
nonisolated public struct WorkspaceChangesScanner: WorkspaceChangesScanning, Sendable {
    private static let dsStoreFileName = ".DS_Store"
    private static let tabSeparatorCharacter: Character = "\t"
    private static let newlineCharacter: Character = "\n"
    private static let maxMyersDiffLineTotal: Int = 4_000

    private let gitRunner: SafeGitCommandRunner
    private let canonicalizer: PathCanonicalizer

    public init(
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner(),
        canonicalizer: PathCanonicalizer = PathCanonicalizer()
    ) {
        self.gitRunner = gitRunner
        self.canonicalizer = canonicalizer
    }

    /// Выполняет полное безопасное сканирование изменений в активной корневой директории `authority`.
    public func scanChanges(for authority: WorkspaceAuthority) async -> WorkspaceChangesScanResult {
        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        guard FileManager.default.fileExists(atPath: rootURL.path) else {
            return WorkspaceChangesScanResult()
        }

        if gitRunner.isGitRepository(at: rootURL) {
            return scanGitRepository(rootURL: rootURL, authority: authority)
        }

        return scanNonGitWorkspace(rootURL: rootURL, authority: authority)
    }

    // MARK: - Git Repository & Git Worktree Scanning (AC-4, AC-5)

    private func scanGitRepository(
        rootURL: URL,
        authority: WorkspaceAuthority
    ) -> WorkspaceChangesScanResult {
        let branchName = gitRunner.detectCurrentBranch(in: rootURL)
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
                isGitRepository: true,
                securityWarnings: []
            )
        }

        let rawTokens = splitNullTerminatedUTF8(statusOutput.stdout)
        var changedFiles: [AgentChangedFileItem] = []
        var securityWarnings: [WorkspaceChangeSecurityWarning] = []
        var seenRelativePaths: Set<String> = []
        let now = Date()

        var index = 0
        while index < rawTokens.count {
            let entry = rawTokens[index]
            guard entry.count >= SandboxTokens.gitPorcelainEntryMinLength else {
                index += 1
                continue
            }

            let statusIndexEnd = entry.index(entry.startIndex, offsetBy: SandboxTokens.gitPorcelainPathOffset - 1)
            let pathStartIndex = entry.index(entry.startIndex, offsetBy: SandboxTokens.gitPorcelainPathOffset)
            let xy = String(entry[..<statusIndexEnd])
            let rawRelativePath = String(entry[pathStartIndex...])

            if xy.first == SandboxTokens.gitStatusRenamedChar || xy.first == SandboxTokens.gitStatusCopiedChar {
                index += 2
            } else {
                index += 1
            }

            guard xy != SandboxTokens.gitStatusIgnoredCode,
                  !rawRelativePath.isEmpty,
                  !shouldSkipInternalEntry(relativePath: rawRelativePath) else {
                continue
            }

            let kind = resolveGitChangeKind(fromStatusCode: xy)
            if ProtectedPathPolicy.isWriteProtected(relativePath: rawRelativePath) {
                securityWarnings.append(.protectedPathModified(relativePath: rawRelativePath))
            }

            let candidateFileURL = rootURL.appendingPathComponent(rawRelativePath)
            var validatedFileURL = candidateFileURL
            if kind != .deleted {
                do {
                    validatedFileURL = try canonicalizer.validatePath(
                        candidateFileURL,
                        intent: .read,
                        authority: authority
                    )
                } catch .symlinkEscapeDetected(let symlinkPath, _) {
                    securityWarnings.append(.symlinkEscapeBlocked(path: symlinkPath))
                    continue
                } catch .pathOutsideBoundary(let outsidePath, _) {
                    securityWarnings.append(.symlinkEscapeBlocked(path: outsidePath))
                    continue
                } catch {
                    continue
                }
            } else {
                let standardizedCandidate = candidateFileURL.standardizedFileURL
                guard SandboxTokens.isSubpath(standardizedCandidate.path, withinRoot: rootURL.path) else {
                    securityWarnings.append(.symlinkEscapeBlocked(path: candidateFileURL.path))
                    continue
                }
            }

            guard seenRelativePaths.insert(rawRelativePath).inserted else {
                continue
            }

            let (addedLines, deletedLines) = resolveGitLineStats(
                for: rawRelativePath,
                kind: kind,
                validatedFileURL: validatedFileURL,
                numstatMap: numstatMap
            )

            changedFiles.append(
                makeChangedFileItem(
                    relativePath: rawRelativePath,
                    kind: kind,
                    addedLines: addedLines,
                    deletedLines: deletedLines,
                    timestamp: now,
                    workspaceRootPath: rootURL.path
                )
            )
        }

        let sortedFiles = AgentChangedFileItem.sortDeterministically(changedFiles)
        return WorkspaceChangesScanResult(
            changedFiles: sortedFiles,
            unpushedCommits: unpushedCommits,
            detectedBranchName: branchName,
            isGitRepository: true,
            securityWarnings: securityWarnings
        )
    }

    // MARK: - Безопасное чтение незапушенных коммитов Git (AC-9, AC-10)

    /// Собирает список незапушенных локальных коммитов (`HEAD` сверху) со статистикой строк `+N / -M` (`AC-9`).
    private func collectUnpushedCommits(in rootURL: URL) -> [AgentUnpushedCommitItem] {
        let headVerify = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandRevParse,
                SandboxTokens.gitFlagVerify,
                SandboxTokens.gitHeadRefLiteral
            ],
            in: rootURL
        )
        guard headVerify.isSuccess else {
            return []
        }

        let revisionArguments = resolveUnpushedRevisionArguments(in: rootURL)
        var logArguments = [SandboxTokens.gitSubcommandLog]
        logArguments.append(contentsOf: revisionArguments)
        logArguments.append(contentsOf: [
            SandboxTokens.gitUnpushedCommitsMaxCountFlag,
            SandboxTokens.gitUnpushedLogFormatFlag,
            SandboxTokens.gitFlagNumstat
        ])

        let logOutput = gitRunner.runGit(subcommandArguments: logArguments, in: rootURL)
        guard logOutput.isSuccess,
              let rawLog = String(data: logOutput.stdout, encoding: .utf8),
              !rawLog.isEmpty else {
            return []
        }

        return parseUnpushedCommitsLog(rawLog)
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
            return [
                SandboxTokens.gitHeadRefLiteral,
                SandboxTokens.gitFlagNot,
                SandboxTokens.gitFlagRemotes
            ]
        }

        return [SandboxTokens.gitHeadRefLiteral]
    }

    private func parseUnpushedCommitsLog(_ rawLog: String) -> [AgentUnpushedCommitItem] {
        let records = rawLog.split(
            separator: SandboxTokens.gitLogRecordSeparator,
            omittingEmptySubsequences: true
        )
        var commits: [AgentUnpushedCommitItem] = []
        commits.reserveCapacity(records.count)

        for record in records {
            let lines = record.split(
                separator: Self.newlineCharacter,
                omittingEmptySubsequences: true
            )
            guard let headerLine = lines.first else {
                continue
            }

            let headerFields = headerLine.split(
                separator: SandboxTokens.gitLogFieldSeparator,
                maxSplits: SandboxTokens.gitLogHeaderFieldsCount - 1,
                omittingEmptySubsequences: false
            )
            guard headerFields.count == SandboxTokens.gitLogHeaderFieldsCount else {
                continue
            }

            let commitHash = String(headerFields[0])
            let shortHash = String(headerFields[1])
            let unixSeconds = TimeInterval(headerFields[2]) ?? 0
            let subject = String(headerFields[3])
            guard !commitHash.isEmpty else {
                continue
            }

            var totalAdded = 0
            var totalDeleted = 0

            for line in lines.dropFirst() {
                let columns = line.split(
                    separator: Self.tabSeparatorCharacter,
                    maxSplits: SandboxTokens.gitNumstatColumnsCount - 1,
                    omittingEmptySubsequences: false
                )
                guard columns.count == SandboxTokens.gitNumstatColumnsCount else {
                    continue
                }
                let counts = Self.parseNumstatLineCounts(
                    addedText: columns[0],
                    deletedText: columns[1]
                )
                totalAdded += counts.added
                totalDeleted += counts.deleted
            }

            commits.append(
                AgentUnpushedCommitItem(
                    commitHash: commitHash,
                    shortHash: shortHash,
                    subject: subject,
                    addedLines: totalAdded,
                    deletedLines: totalDeleted,
                    timestamp: Date(timeIntervalSince1970: unixSeconds)
                )
            )
        }

        return commits
    }

    private static func parseNumstatLineCounts(
        addedText: Substring,
        deletedText: Substring
    ) -> (added: Int, deleted: Int) {
        let added = addedText == SandboxTokens.gitBinaryNumstatMarker ? 0 : (Int(addedText) ?? 0)
        let deleted = deletedText == SandboxTokens.gitBinaryNumstatMarker ? 0 : (Int(deletedText) ?? 0)
        return (added, deleted)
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
            return parseGitNumstatNullTerminated(headDiffOutput.stdout)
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
            mergeNumstatMap(&combined, with: parseGitNumstatNullTerminated(unstagedOutput.stdout))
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
            mergeNumstatMap(&combined, with: parseGitNumstatNullTerminated(stagedOutput.stdout))
        }

        return combined
    }

    private func parseGitNumstatNullTerminated(_ data: Data) -> [String: (added: Int, deleted: Int)] {
        let tokens = splitNullTerminatedUTF8(data)
        var result: [String: (added: Int, deleted: Int)] = [:]
        var index = 0

        while index < tokens.count {
            let token = tokens[index]
            guard !token.isEmpty else {
                index += 1
                continue
            }

            let columns = token.split(
                separator: Self.tabSeparatorCharacter,
                maxSplits: SandboxTokens.gitNumstatColumnsCount - 1,
                omittingEmptySubsequences: false
            )
            guard columns.count == SandboxTokens.gitNumstatColumnsCount else {
                index += 1
                continue
            }

            let inlinePath = String(columns[2])
            let counts = Self.parseNumstatLineCounts(addedText: columns[0], deletedText: columns[1])
            let added = counts.added
            let deleted = counts.deleted

            let resolvedPath: String
            if inlinePath.isEmpty {
                guard index + 2 < tokens.count else {
                    break
                }
                resolvedPath = tokens[index + 2]
                index += 3
            } else {
                resolvedPath = inlinePath
                index += 1
            }

            guard !resolvedPath.isEmpty else {
                continue
            }
            let existing = result[resolvedPath] ?? (added: 0, deleted: 0)
            result[resolvedPath] = (added: existing.added + added, deleted: existing.deleted + deleted)
        }

        return result
    }

    private func mergeNumstatMap(
        _ target: inout [String: (added: Int, deleted: Int)],
        with source: [String: (added: Int, deleted: Int)]
    ) {
        for (path, stats) in source {
            let existing = target[path] ?? (added: 0, deleted: 0)
            target[path] = (added: existing.added + stats.added, deleted: existing.deleted + stats.deleted)
        }
    }

    private func resolveGitChangeKind(fromStatusCode xy: String) -> AgentChangeKind {
        if xy == SandboxTokens.gitStatusUntrackedCode || xy.contains(SandboxTokens.gitStatusAddedChar) {
            return .added
        }
        if xy.contains(SandboxTokens.gitStatusDeletedChar) {
            return .deleted
        }
        return .modified
    }

    private func resolveGitLineStats(
        for relativePath: String,
        kind: AgentChangeKind,
        validatedFileURL: URL,
        numstatMap: [String: (added: Int, deleted: Int)]
    ) -> (added: Int, deleted: Int) {
        if let stats = numstatMap[relativePath] {
            if kind == .added, stats.added == 0 {
                return (added: countLinesInTextFileIfSafe(at: validatedFileURL), deleted: 0)
            }
            return stats
        }
        if kind == .added {
            return (added: countLinesInTextFileIfSafe(at: validatedFileURL), deleted: 0)
        }
        return (added: 0, deleted: 0)
    }

    // MARK: - Non-Git Folder & Scratch Scanning (AC-4, AC-5)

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

        let (snapshotFiles, securityWarnings) = enumerateValidatedRelativeFiles(
            in: rootURL,
            authority: authority
        )
        let now = Date()
        var changedFiles: [AgentChangedFileItem] = []
        changedFiles.reserveCapacity(snapshotFiles.count)

        for (relativePath, validatedURL) in snapshotFiles {
            let lineCount = countLinesInTextFileIfSafe(at: validatedURL)
            changedFiles.append(
                makeChangedFileItem(
                    relativePath: relativePath,
                    kind: .added,
                    addedLines: lineCount,
                    deletedLines: 0,
                    timestamp: now,
                    workspaceRootPath: rootURL.path
                )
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
        let baseAuthority = WorkspaceAuthority(
            sessionID: authority.sessionID,
            mode: authority.mode,
            rootDirectoryURL: baseProjectRootURL,
            capabilities: authority.capabilities
        )
        let (baseFiles, _) = enumerateValidatedRelativeFiles(
            in: baseProjectRootURL,
            authority: baseAuthority
        )

        let allRelativePaths = Set(snapshotFiles.keys).union(baseFiles.keys)
        let now = Date()
        var changedFiles: [AgentChangedFileItem] = []

        for relativePath in allRelativePaths {
            let snapshotFileURL = snapshotFiles[relativePath]
            let baseFileURL = baseFiles[relativePath]

            switch (snapshotFileURL, baseFileURL) {
            case (let newURL?, nil):
                let added = countLinesInTextFileIfSafe(at: newURL)
                changedFiles.append(
                    makeChangedFileItem(
                        relativePath: relativePath,
                        kind: .added,
                        addedLines: added,
                        deletedLines: 0,
                        timestamp: now,
                        workspaceRootPath: snapshotRootURL.path
                    )
                )
            case (nil, let oldURL?):
                let deleted = countLinesInTextFileIfSafe(at: oldURL)
                changedFiles.append(
                    makeChangedFileItem(
                        relativePath: relativePath,
                        kind: .deleted,
                        addedLines: 0,
                        deletedLines: deleted,
                        timestamp: now,
                        workspaceRootPath: snapshotRootURL.path
                    )
                )
            case (let newURL?, let oldURL?):
                guard !FileManager.default.contentsEqual(atPath: newURL.path, andPath: oldURL.path) else {
                    continue
                }
                let (added, deleted) = computeTextDiffStatsIfSafe(oldFileURL: oldURL, newFileURL: newURL)
                changedFiles.append(
                    makeChangedFileItem(
                        relativePath: relativePath,
                        kind: .modified,
                        addedLines: added,
                        deletedLines: deleted,
                        timestamp: now,
                        workspaceRootPath: snapshotRootURL.path
                    )
                )
            case (nil, nil):
                continue
            }
        }

        return WorkspaceChangesScanResult(
            changedFiles: AgentChangedFileItem.sortDeterministically(changedFiles),
            detectedBranchName: nil,
            isGitRepository: false,
            securityWarnings: securityWarnings
        )
    }

    private func enumerateValidatedRelativeFiles(
        in rootURL: URL,
        authority: WorkspaceAuthority
    ) -> (files: [String: URL], warnings: [WorkspaceChangeSecurityWarning]) {
        let fileManager = FileManager.default
        let resourceKeys: [URLResourceKey] = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey
        ]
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
            guard standardizedItemPath.hasPrefix(rootPrefix) else {
                continue
            }
            let relativePath = String(standardizedItemPath.dropFirst(rootPrefix.count))
            guard !relativePath.isEmpty else {
                continue
            }

            if shouldSkipInternalEntry(relativePath: relativePath) {
                enumerator.skipDescendants()
                continue
            }

            let values = try? itemURL.resourceValues(forKeys: Set(resourceKeys))
            let isSymlink = (values?.isSymbolicLink == true)
                || ((try? fileManager.destinationOfSymbolicLink(atPath: itemURL.path)) != nil)
            let isDirectory = values?.isDirectory ?? false
            let isRegularFile = values?.isRegularFile ?? false

            if isDirectory && !isSymlink {
                continue
            }

            guard isRegularFile || isSymlink else {
                continue
            }

            if ProtectedPathPolicy.isWriteProtected(relativePath: relativePath) {
                warnings.append(.protectedPathModified(relativePath: relativePath))
            }

            do {
                let validatedURL = try canonicalizer.validatePath(
                    itemURL,
                    intent: .read,
                    authority: authority
                )
                var isTargetDirectory: ObjCBool = false
                if fileManager.fileExists(atPath: validatedURL.path, isDirectory: &isTargetDirectory),
                   !isTargetDirectory.boolValue {
                    files[relativePath] = validatedURL
                }
            } catch .symlinkEscapeDetected(let symlinkPath, _) {
                warnings.append(.symlinkEscapeBlocked(path: symlinkPath))
            } catch .pathOutsideBoundary(let outsidePath, _) {
                warnings.append(.symlinkEscapeBlocked(path: outsidePath))
            } catch {
                continue
            }
        }

        return (files, warnings)
    }

    // MARK: - Line Counting & Text Diff Helpers (Zero Magic Numbers)

    private func countLinesInTextFileIfSafe(at fileURL: URL) -> Int {
        guard let data = readSafeTextFileData(at: fileURL), !data.isEmpty else {
            return 0
        }
        let newlineCount = data.reduce(0) { count, byte in
            byte == SandboxTokens.newlineByte ? count + 1 : count
        }
        return data.last == SandboxTokens.newlineByte ? newlineCount : (newlineCount + 1)
    }

    private func computeTextDiffStatsIfSafe(
        oldFileURL: URL,
        newFileURL: URL
    ) -> (added: Int, deleted: Int) {
        guard let oldData = readSafeTextFileData(at: oldFileURL),
              let newData = readSafeTextFileData(at: newFileURL) else {
            return (added: 0, deleted: 0)
        }

        let oldLines = splitTextLines(from: oldData)
        let newLines = splitTextLines(from: newData)

        if oldLines.count + newLines.count <= Self.maxMyersDiffLineTotal {
            let diff = newLines.difference(from: oldLines)
            return (added: diff.insertions.count, deleted: diff.removals.count)
        }

        var oldCounts: [String: Int] = [:]
        for line in oldLines {
            oldCounts[line, default: 0] += 1
        }
        var sharedCount = 0
        for line in newLines {
            if let remaining = oldCounts[line], remaining > 0 {
                sharedCount += 1
                oldCounts[line] = remaining - 1
            }
        }
        return (
            added: max(0, newLines.count - sharedCount),
            deleted: max(0, oldLines.count - sharedCount)
        )
    }

    private func readSafeTextFileData(at fileURL: URL) -> Data? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let fileSize = (attributes[.size] as? NSNumber)?.intValue,
              fileSize >= 0,
              fileSize <= SandboxTokens.maxDiffableFileBytes else {
            return nil
        }
        if fileSize == 0 {
            return Data()
        }
        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else {
            return nil
        }
        let sampleLength = min(data.count, SandboxTokens.binaryCheckSampleBytes)
        if data.prefix(sampleLength).contains(SandboxTokens.nulByte) {
            return nil
        }
        return data
    }

    private func splitTextLines(from data: Data) -> [String] {
        guard !data.isEmpty else {
            return []
        }
        var text = String(decoding: data, as: UTF8.self)
        if text.last == Self.newlineCharacter {
            text.removeLast()
        }
        guard !text.isEmpty else {
            return [""]
        }
        return text.split(separator: Self.newlineCharacter, omittingEmptySubsequences: false).map(String.init)
    }

    // MARK: - Path & Sorting Utilities

    private func splitNullTerminatedUTF8(_ data: Data) -> [String] {
        guard !data.isEmpty else {
            return []
        }
        return data
            .split(separator: SandboxTokens.nulByte, omittingEmptySubsequences: false)
            .map { String(decoding: $0, as: UTF8.self) }
    }

    private func shouldSkipInternalEntry(relativePath: String) -> Bool {
        let components = relativePath.split(separator: InspectorFileSyntaxTokens.pathSeparatorCharacter).map(String.init)
        guard let first = components.first, let last = components.last else {
            return true
        }
        return last == Self.dsStoreFileName
            || first == SandboxTokens.sandboxHomeSubfolderName
            || first == SandboxTokens.gitDirectoryName
    }

    private func makeChangedFileItem(
        relativePath: String,
        kind: AgentChangeKind,
        addedLines: Int,
        deletedLines: Int,
        timestamp: Date,
        workspaceRootPath: String
    ) -> AgentChangedFileItem {
        let nsPath = relativePath as NSString
        let rawDirectory = nsPath.deletingLastPathComponent
        let rawFileName = nsPath.lastPathComponent
        return AgentChangedFileItem(
            directoryPath: rawDirectory,
            fileName: rawFileName,
            kind: kind,
            addedLines: addedLines,
            deletedLines: deletedLines,
            timestamp: timestamp,
            actorTag: .mainAgent,
            workspaceRootPath: workspaceRootPath
        )
    }
}
