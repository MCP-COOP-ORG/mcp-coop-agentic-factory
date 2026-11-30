// ABOUTME: EngineSandbox/Boundary/SafeGitCommandRunner+Async.swift
// ROLE: Неблокирующие async-методы стерильного раннера /usr/bin/git (без DispatchSemaphore) и нейтрализация filter.* в .git/config.
// BOUNDARIES: nonisolated, SE-0458; запрещены shell-интерполяция, DispatchSemaphore.wait и UI-зависимости.
// CONTEXT: Предоставляет асинхронный запуск git-команд и защиту от опасных git-фильтров для WorkspaceChangesScanner и WorkspaceSnapshotService.

package import Foundation
import CommonFoundation
import Darwin

package extension SafeGitCommandRunner {
    // MARK: - Неблокирующие async-операции Git без DispatchSemaphore

    /// Неблокирующе определяет имя текущей активной ветки Git-репозитория.
    @concurrent
    func detectCurrentBranchAsync(in directoryURL: URL) async -> String? {
        guard isGitRepository(at: directoryURL) else {
            return nil
        }

        let revParseOutput = await runGitAsync(
            subcommandArguments: [
                SandboxTokens.gitSubcommandRevParse,
                SandboxTokens.gitFlagAbbrevRef,
                SandboxTokens.gitHeadRefLiteral
            ],
            in: directoryURL
        )
        if revParseOutput.isSuccess {
            let branch = revParseOutput.stdoutUTF8
            if !branch.isEmpty, branch != SandboxTokens.gitHeadRefLiteral {
                return branch
            }
        }

        let symbolicRefOutput = await runGitAsync(
            subcommandArguments: [
                SandboxTokens.gitSubcommandSymbolicRef,
                SandboxTokens.gitFlagShortRef,
                SandboxTokens.gitHeadRefLiteral
            ],
            in: directoryURL
        )
        if symbolicRefOutput.isSuccess {
            let branch = symbolicRefOutput.stdoutUTF8
            if !branch.isEmpty, branch != SandboxTokens.gitHeadRefLiteral {
                return branch
            }
        }

        return SandboxTokens.gitFallbackDefaultBranchName
    }

    /// Неблокирующе возвращает список локальных веток Git (`main` первая, далее по алфавиту).
    @concurrent
    func listLocalBranchesAsync(in directoryURL: URL) async -> [String] {
        guard isGitRepository(at: directoryURL) else {
            return []
        }

        let output = await runGitAsync(
            subcommandArguments: [
                SandboxTokens.gitSubcommandForEachRef,
                SandboxTokens.gitFlagShortBranchFormat,
                SandboxTokens.gitRefsHeadsPrefix
            ],
            in: directoryURL
        )
        guard output.isSuccess else {
            if let current = await detectCurrentBranchAsync(in: directoryURL) {
                return [current]
            }
            return []
        }

        let parsed = output.stdoutUTF8
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return Self.sortBranchesWithMainFirst(parsed)
    }

    /// Неблокирующе переключает локальную ветку (`git checkout <branchName>`).
    @concurrent
    func checkoutBranchAsync(
        _ branchName: String,
        in directoryURL: URL
    ) async -> CommandOutput {
        let trimmed = branchName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isGitRepository(at: directoryURL),
              !trimmed.isEmpty,
              !trimmed.hasPrefix(SandboxTokens.gitDisallowedOptionPrefix),
              !trimmed.contains(SandboxTokens.gitDoubleDotRangeToken),
              trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            return CommandOutput(
                exitCode: SafeGitCommandTokens.failedLaunchExitCode,
                stdout: Data(),
                stderr: Data(SafeGitCommandTokens.invalidBranchNameMessage.utf8),
                wasTimedOut: false
            )
        }

        return await runGitAsync(
            subcommandArguments: [SandboxTokens.gitSubcommandCheckout, trimmed],
            in: directoryURL
        )
    }

    /// Неблокирующе индексирует изменения (`git add -A`) и создаёт локальный коммит (`git commit -m`).
    @concurrent
    func commitAllChangesAsync(
        message: String,
        in repositoryDirectoryURL: URL,
        userHomeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        timeoutMilliseconds: Int = SafeGitCommandTokens.defaultTimeoutMilliseconds
    ) async -> CommandOutput {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isGitRepository(at: repositoryDirectoryURL), !trimmed.isEmpty else {
            return CommandOutput(
                exitCode: SafeGitCommandTokens.failedLaunchExitCode,
                stdout: Data(),
                stderr: Data(SafeGitCommandTokens.emptyCommitMessageError.utf8),
                wasTimedOut: false
            )
        }

        let safetyFlags = baseSafetyFlags(for: repositoryDirectoryURL)
        let environment = baseEnvironment(homeDirectoryURL: userHomeDirectoryURL)
        let resolvedTimeout = max(SafeGitCommandTokens.minimumTimeoutMilliseconds, timeoutMilliseconds)

        let stageOutput = await executeGitProcessAsync(
            arguments: safetyFlags + [SafeGitCommandTokens.gitSubcommandAdd, SafeGitCommandTokens.gitFlagAll],
            environment: environment,
            timeoutMilliseconds: resolvedTimeout
        )
        guard stageOutput.isSuccess else {
            return stageOutput
        }

        return await executeGitProcessAsync(
            arguments: safetyFlags + [
                SafeGitCommandTokens.gitSubcommandCommit,
                SafeGitCommandTokens.gitFlagMessage,
                trimmed
            ],
            environment: environment,
            timeoutMilliseconds: resolvedTimeout
        )
    }

    /// Неблокирующе выполняет подкоманду `/usr/bin/git` в целевой директории `repositoryDirectoryURL`.
    @concurrent
    func runGitAsync(
        subcommandArguments: [String],
        in repositoryDirectoryURL: URL,
        timeoutMilliseconds: Int? = nil
    ) async -> CommandOutput {
        let safetyFlags = baseSafetyFlags(for: repositoryDirectoryURL)
        let environment = baseEnvironment(homeDirectoryURL: repositoryDirectoryURL)
        let resolvedTimeout = max(
            SafeGitCommandTokens.minimumTimeoutMilliseconds,
            timeoutMilliseconds ?? defaultTimeoutMilliseconds
        )
        return await executeGitProcessAsync(
            arguments: safetyFlags + subcommandArguments,
            environment: environment,
            timeoutMilliseconds: resolvedTimeout
        )
    }

    /// Неблокирующе выполняет fast-forward `git push` текущей активной ветки без `--force`.
    @concurrent
    func pushUnpushedCommitsAsync(
        in repositoryDirectoryURL: URL,
        userHomeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        timeoutMilliseconds: Int = SafeGitCommandTokens.pushTimeoutMilliseconds
    ) async -> (branchName: String, output: CommandOutput) {
        guard isGitRepository(at: repositoryDirectoryURL),
              let branchName = await detectCurrentBranchAsync(in: repositoryDirectoryURL),
              !branchName.isEmpty,
              branchName != SandboxTokens.gitHeadRefLiteral,
              !branchName.hasPrefix(SandboxTokens.gitDisallowedOptionPrefix) else {
            return ("", CommandOutput(exitCode: SafeGitCommandTokens.failedLaunchExitCode))
        }

        let upstreamCheck = await runGitAsync(
            subcommandArguments: Self.upstreamCheckArguments,
            in: repositoryDirectoryURL
        )
        let hasUpstream = upstreamCheck.isSuccess && !upstreamCheck.stdoutUTF8.isEmpty
        let request = makePushInvocation(
            branchName: branchName,
            hasUpstream: hasUpstream,
            repositoryDirectoryURL: repositoryDirectoryURL,
            userHomeDirectoryURL: userHomeDirectoryURL
        )

        let resolvedTimeout = max(SafeGitCommandTokens.minimumTimeoutMilliseconds, timeoutMilliseconds)
        let output = await executeGitProcessAsync(
            arguments: request.arguments,
            environment: request.environment,
            timeoutMilliseconds: resolvedTimeout
        )
        return (branchName, output)
    }
}

extension SafeGitCommandRunner {
    // MARK: - Асинхронный запуск Process с параллельным дренированием pipe и нейтрализация filter.*

    @concurrent
    private func executeGitProcessAsync(
        arguments: [String],
        environment: [String: String],
        timeoutMilliseconds: Int
    ) async -> CommandOutput {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return CommandOutput(exitCode: SafeGitCommandTokens.failedLaunchExitCode)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: SandboxTokens.gitBinaryPath)
        process.arguments = arguments
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        return await awaitProcessAsync(
            process: process,
            stdoutPipe: stdoutPipe,
            stderrPipe: stderrPipe,
            timeoutMilliseconds: timeoutMilliseconds
        )
    }

    private struct AsyncProcessExitState: Sendable {
        var didExit = false
        var status: Int32 = SafeGitCommandTokens.failedLaunchExitCode
        var continuation: CheckedContinuation<Int32, Never>?
    }

    @concurrent
    private func awaitProcessAsync(
        process: Process,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        timeoutMilliseconds: Int
    ) async -> CommandOutput {
        let didTimeoutBox = MutexBox(false)
        let pidBox = MutexBox<pid_t>(0)
        let exitStateBox = MutexBox(AsyncProcessExitState())

        Self.installTerminationHandler(on: process, exitStateBox: exitStateBox)
        guard Self.launchProcess(process, stdoutPipe: stdoutPipe, stderrPipe: stderrPipe, pidBox: pidBox) else {
            return CommandOutput(exitCode: SafeGitCommandTokens.failedLaunchExitCode)
        }

        async let stdoutData = Self.readPipeToEndAndClose(stdoutPipe.fileHandleForReading)
        async let stderrData = Self.readPipeToEndAndClose(stderrPipe.fileHandleForReading)

        let watchdog = Self.scheduleProcessWatchdog(
            timeoutMilliseconds: timeoutMilliseconds,
            didTimeoutBox: didTimeoutBox,
            pidBox: pidBox,
            exitStateBox: exitStateBox
        )

        let exitStatus = await Self.awaitProcessExitStatus(pidBox: pidBox, exitStateBox: exitStateBox)
        watchdog.cancel()

        let (out, err) = await (stdoutData, stderrData)
        let didTimeOut = didTimeoutBox.value
        return CommandOutput(
            exitCode: didTimeOut ? SafeGitCommandTokens.timedOutExitCode : exitStatus,
            stdout: out,
            stderr: err,
            wasTimedOut: didTimeOut
        )
    }

    private static func installTerminationHandler(
        on process: Process,
        exitStateBox: MutexBox<AsyncProcessExitState>
    ) {
        process.terminationHandler = { terminated in
            let cont: CheckedContinuation<Int32, Never>? = exitStateBox.withLock { state in
                state.didExit = true
                state.status = terminated.terminationStatus
                let pending = state.continuation
                state.continuation = nil
                return pending
            }
            cont?.resume(returning: terminated.terminationStatus)
        }
    }

    private static func launchProcess(
        _ process: Process,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        pidBox: MutexBox<pid_t>
    ) -> Bool {
        do {
            try process.run()
            pidBox.value = process.processIdentifier
            return true
        } catch {
            process.terminationHandler = nil
            try? stdoutPipe.fileHandleForWriting.close()
            try? stderrPipe.fileHandleForWriting.close()
            try? stdoutPipe.fileHandleForReading.close()
            try? stderrPipe.fileHandleForReading.close()
            return false
        }
    }

    private static func scheduleProcessWatchdog(
        timeoutMilliseconds: Int,
        didTimeoutBox: MutexBox<Bool>,
        pidBox: MutexBox<pid_t>,
        exitStateBox: MutexBox<AsyncProcessExitState>
    ) -> Task<Void, Never> {
        Task {
            try? await Task.sleep(for: .milliseconds(timeoutMilliseconds))
            guard !Task.isCancelled, !exitStateBox.read({ $0.didExit }) else { return }
            didTimeoutBox.value = true
            await terminateProcessByPID(pidBox: pidBox, exitStateBox: exitStateBox)
        }
    }

    private static func awaitProcessExitStatus(
        pidBox: MutexBox<pid_t>,
        exitStateBox: MutexBox<AsyncProcessExitState>
    ) async -> Int32 {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let immediateStatus: Int32? = exitStateBox.withLock { state in
                    if state.didExit {
                        return state.status
                    }
                    state.continuation = continuation
                    return nil
                }
                if let immediateStatus {
                    continuation.resume(returning: immediateStatus)
                }
            }
        } onCancel: {
            Task.detached {
                await terminateProcessByPID(pidBox: pidBox, exitStateBox: exitStateBox)
            }
        }
    }

    @concurrent
    private static func readPipeToEndAndClose(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            sharedPipeReaderQueue.async {
                let data = handle.readDataToEndOfFile()
                try? handle.close()
                continuation.resume(returning: data)
            }
        }
    }

    private static func terminateProcessByPID(
        pidBox: MutexBox<pid_t>,
        exitStateBox: MutexBox<AsyncProcessExitState>
    ) async {
        let pid = pidBox.value
        guard pid > 0, !exitStateBox.read({ $0.didExit }) else { return }
        _ = Darwin.kill(pid, SIGTERM)
        try? await Task.sleep(for: .milliseconds(SafeGitCommandTokens.terminationGraceMilliseconds))
        if !exitStateBox.read({ $0.didExit }) {
            _ = Darwin.kill(pid, SIGKILL)
        }
    }

    static func filterNeutralizationOverrides(for repositoryDirectoryURL: URL) -> [String] {
        let configURLs = resolveGitConfigURLs(in: repositoryDirectoryURL)
        var discoveredDrivers: [String] = []
        var seenDrivers: Set<String> = []

        for configURL in configURLs {
            guard let rawText = try? String(contentsOf: configURL, encoding: .utf8) else { continue }
            for driver in extractFilterDriverNames(from: rawText) where seenDrivers.insert(driver).inserted {
                discoveredDrivers.append(driver)
            }
        }

        var overrides: [String] = []
        for driver in discoveredDrivers {
            let prefix = "\(SandboxTokens.gitFilterDriverPrefix)\(driver)"
            overrides.append("\(prefix)\(SandboxTokens.gitFilterCleanSuffix)")
            overrides.append("\(prefix)\(SandboxTokens.gitFilterSmudgeSuffix)")
            overrides.append("\(prefix)\(SandboxTokens.gitFilterProcessSuffix)")
            overrides.append("\(prefix)\(SandboxTokens.gitFilterRequiredFalseSuffix)")
        }
        return overrides
    }

    private static func resolveGitConfigURLs(in repositoryDirectoryURL: URL) -> [URL] {
        let gitEntryURL = repositoryDirectoryURL.appendingPathComponent(SandboxTokens.gitDirectoryName)
        let fm = FileManager.default
        var isDir: ObjCBool = false
        // Синхронное чтение ObjCBool допустимо в рамках локальной проверки FileManager.
        guard unsafe fm.fileExists(atPath: gitEntryURL.path, isDirectory: &isDir) else {
            return []
        }
        if isDir.boolValue {
            return [gitEntryURL.appendingPathComponent(SandboxTokens.gitConfigFileName)]
        }
        guard let pointerText = try? String(contentsOf: gitEntryURL, encoding: .utf8) else {
            return []
        }
        let trimmed = pointerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix(SandboxTokens.gitWorktreeFilePrefix) else {
            return []
        }
        let rawGitDir = trimmed.dropFirst(SandboxTokens.gitWorktreeFilePrefix.count)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawGitDir.isEmpty else { return [] }
        let gitDirURL = URL(fileURLWithPath: rawGitDir, relativeTo: repositoryDirectoryURL).standardizedFileURL
        var urls = [gitDirURL.appendingPathComponent(SandboxTokens.gitConfigFileName)]
        let commonDirFileURL = gitDirURL.appendingPathComponent(SandboxTokens.gitCommonDirFileName)
        if let commonRel = try? String(contentsOf: commonDirFileURL, encoding: .utf8) {
            let cleanCommon = commonRel.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanCommon.isEmpty {
                let commonURL = URL(fileURLWithPath: cleanCommon, relativeTo: gitDirURL).standardizedFileURL
                urls.append(commonURL.appendingPathComponent(SandboxTokens.gitConfigFileName))
            }
        }
        return urls
    }

    private static func extractFilterDriverNames(from configText: String) -> [String] {
        var names: [String] = []
        for rawLine in configText.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowered = trimmed.lowercased()
            guard lowered.hasPrefix(SandboxTokens.gitFilterSectionLowerPrefix) else { continue }
            let afterPrefix = trimmed.dropFirst(SandboxTokens.gitFilterSectionLowerPrefix.count)
            if let closingQuote = afterPrefix.firstIndex(of: "\"") {
                let name = String(afterPrefix[..<closingQuote])
                if !name.isEmpty, !name.contains("\n"), !name.contains("=") {
                    names.append(name)
                }
            }
        }
        return names
    }
}
