// ABOUTME: EngineSandbox/Boundary/SafeGitCommandRunner.swift
// ROLE: Стерильный исполнитель подпроцессов /usr/bin/git без shell-интерполяции с Clean ENV, защитными флагами и контролем таймаута.
// BOUNDARIES: nonisolated, SE-0458; запрещены shell-интерполяция, чтение пользовательских git-конфигов хоста при сканировании и UI-зависимости.
// CONTEXT: Изолирует вызовы /usr/bin/git для WorkspaceChangesScanner, WorkspaceFileDiffProvider, WorkspaceChangesRevertService и WorkspaceSnapshotService.

package import Foundation
import CommonFoundation
import Darwin
import Synchronization

/// Типизированные константы кодов завершения и таймаутов стерильного раннера `/usr/bin/git`.
package enum SafeGitCommandTokens: Sendable {
    package static let successExitCode: Int32 = 0
    package static let failedLaunchExitCode: Int32 = -1
    package static let timedOutExitCode: Int32 = -2
    package static let defaultTimeoutMilliseconds: Int = 15000
    package static let pushTimeoutMilliseconds: Int = 60000
    package static let minimumTimeoutMilliseconds: Int = 50
    package static let terminationGraceMilliseconds: Int = 50
    package static let pipeDrainGraceMilliseconds: Int = 500
    package static let pipeReaderQueueLabel = "com.mcp-coop.agentic-factory.safe-git-pipe"
    package static let invalidBranchNameMessage = "Invalid branch name"
    package static let emptyCommitMessageError = "Commit message cannot be empty"
    package static let gitSubcommandAdd = "add"
    package static let gitFlagAll = "-A"
    package static let gitSubcommandCommit = "commit"
    package static let gitFlagMessage = "-m"
}

/// Единый безопасный исполнитель команд `/usr/bin/git` без shell-интерполяции.
/// Запускает `git` напрямую через `Process` со стерильным словарём окружения (`GIT_TERMINAL_PROMPT=0`,
/// `GIT_CONFIG_NOSYSTEM=1`),
/// отключением внешних диффов, пейджеров, фонового `fsmonitor`, индексных блокировок и защитой от зависаний по
/// таймауту.
package struct SafeGitCommandRunner: Sendable {
    /// Детерминированный результат выполнения подкоманды `/usr/bin/git`.
    package struct CommandOutput: Sendable, Equatable {
        package let exitCode: Int32
        package let stdout: Data
        package let stderr: Data
        package let wasTimedOut: Bool

        package var isSuccess: Bool {
            exitCode == SafeGitCommandTokens.successExitCode && !wasTimedOut
        }

        package var stdoutUTF8: String {
            String(decoding: stdout, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        package var stderrUTF8: String {
            String(decoding: stderr, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        package init(
            exitCode: Int32,
            stdout: Data = Data(),
            stderr: Data = Data(),
            wasTimedOut: Bool = false
        ) {
            self.exitCode = exitCode
            self.stdout = stdout
            self.stderr = stderr
            self.wasTimedOut = wasTimedOut
        }
    }

    static let sharedPipeReaderQueue = DispatchQueue(
        label: SafeGitCommandTokens.pipeReaderQueueLabel,
        qos: .userInitiated,
        attributes: .concurrent
    )

    package let defaultTimeoutMilliseconds: Int

    package init(defaultTimeoutMilliseconds: Int = SafeGitCommandTokens.defaultTimeoutMilliseconds) {
        self.defaultTimeoutMilliseconds = max(
            SafeGitCommandTokens.minimumTimeoutMilliseconds,
            defaultTimeoutMilliseconds
        )
    }

    /// Проверяет, содержит ли директория маркер Git-репозитория или связанного `git worktree` (`.git` как папка или
    /// файл `gitdir:`).
    package func isGitRepository(at directoryURL: URL) -> Bool {
        let gitEntryURL = directoryURL.appendingPathComponent(SandboxTokens.gitDirectoryName)
        return FileManager.default.fileExists(atPath: gitEntryURL.path)
    }

    /// Определяет имя текущей активной ветки Git-репозитория с резервным чтением `symbolic-ref` и фоллбэком на `main`
    /// для `detached HEAD`.
    package func detectCurrentBranch(in directoryURL: URL) -> String? {
        guard isGitRepository(at: directoryURL) else {
            return nil
        }

        let revParseOutput = runGit(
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

        let symbolicRefOutput = runGit(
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

    /// Возвращает список локальных веток Git (`main` всегда первая, далее по алфавиту).
    package func listLocalBranches(in directoryURL: URL) -> [String] {
        guard isGitRepository(at: directoryURL) else {
            return []
        }

        let output = runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandForEachRef,
                SandboxTokens.gitFlagShortBranchFormat,
                SandboxTokens.gitRefsHeadsPrefix
            ],
            in: directoryURL
        )
        guard output.isSuccess else {
            if let current = detectCurrentBranch(in: directoryURL) {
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

    /// Сортирует список веток так, чтобы `main` всегда была первой, а остальные шли по алфавиту без дубликатов.
    package static func sortBranchesWithMainFirst(_ branches: [String]) -> [String] {
        var seen: Set<String> = []
        let unique = branches.filter { seen.insert($0).inserted }
        let mainBranch = SandboxTokens.gitFallbackDefaultBranchName
        let others = unique
            .filter { $0 != mainBranch }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        if unique.contains(mainBranch) {
            return [mainBranch] + others
        }
        return others
    }

    /// Безопасно переключает текущую локальную ветку (`git checkout <branchName>`).
    package func checkoutBranch(
        _ branchName: String,
        in directoryURL: URL
    ) -> CommandOutput {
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

        return runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandCheckout,
                trimmed
            ],
            in: directoryURL
        )
    }

    /// Индексирует все изменения (`git add -A`) и создаёт локальный коммит (`git commit -m`) с конфигом пользователя.
    package func commitAllChanges(
        message: String,
        in repositoryDirectoryURL: URL,
        userHomeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        timeoutMilliseconds: Int = SafeGitCommandTokens.defaultTimeoutMilliseconds
    ) -> CommandOutput {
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

        let stageOutput = executeGitProcess(
            arguments: safetyFlags + [SafeGitCommandTokens.gitSubcommandAdd, SafeGitCommandTokens.gitFlagAll],
            environment: environment,
            timeoutMilliseconds: resolvedTimeout
        )
        guard stageOutput.isSuccess else {
            return stageOutput
        }

        return executeGitProcess(
            arguments: safetyFlags + [
                SafeGitCommandTokens.gitSubcommandCommit,
                SafeGitCommandTokens.gitFlagMessage,
                trimmed
            ],
            environment: environment,
            timeoutMilliseconds: resolvedTimeout
        )
    }

    /// Выполняет подкоманду `/usr/bin/git` в целевой директории `repositoryDirectoryURL` со стерильным окружением и
    /// таймаутом.
    package func runGit(
        subcommandArguments: [String],
        in repositoryDirectoryURL: URL,
        timeoutMilliseconds: Int? = nil
    ) -> CommandOutput {
        let safetyFlags = baseSafetyFlags(for: repositoryDirectoryURL)
        let environment = baseEnvironment(homeDirectoryURL: repositoryDirectoryURL)
        let resolvedTimeout = max(
            SafeGitCommandTokens.minimumTimeoutMilliseconds,
            timeoutMilliseconds ?? defaultTimeoutMilliseconds
        )
        return executeGitProcess(
            arguments: safetyFlags + subcommandArguments,
            environment: environment,
            timeoutMilliseconds: resolvedTimeout
        )
    }

    /// Безопасно выполняет fast-forward `git push` текущей активной ветки без shell-интерполяции и без `--force`.
    /// Защищает от подмены `core.sshCommand` и внешних протоколов (`protocol.allow=user`, `CVE-2026-48124`).
    package func pushUnpushedCommits(
        in repositoryDirectoryURL: URL,
        userHomeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        timeoutMilliseconds: Int = SafeGitCommandTokens.pushTimeoutMilliseconds
    ) -> (branchName: String, output: CommandOutput) {
        guard isGitRepository(at: repositoryDirectoryURL),
              let branchName = detectCurrentBranch(in: repositoryDirectoryURL),
              !branchName.isEmpty,
              branchName != SandboxTokens.gitHeadRefLiteral,
              !branchName.hasPrefix(SandboxTokens.gitDisallowedOptionPrefix) else {
            return ("", CommandOutput(exitCode: SafeGitCommandTokens.failedLaunchExitCode))
        }

        let upstreamCheck = runGit(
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
        let output = executeGitProcess(
            arguments: request.arguments,
            environment: request.environment,
            timeoutMilliseconds: resolvedTimeout
        )
        return (branchName, output)
    }

    static let upstreamCheckArguments: [String] = [
        SandboxTokens.gitSubcommandRevParse,
        SandboxTokens.gitFlagAbbrevRef,
        SandboxTokens.gitFlagSymbolicFullName,
        SandboxTokens.gitUpstreamRefExpression
    ]

    func makePushInvocation(
        branchName: String,
        hasUpstream: Bool,
        repositoryDirectoryURL: URL,
        userHomeDirectoryURL: URL
    ) -> (arguments: [String], environment: [String: String]) {
        let pushSubcommandArguments: [String] = if hasUpstream {
            [
                SandboxTokens.gitSubcommandPush,
                SandboxTokens.gitFlagPorcelain
            ]
        } else {
            [
                SandboxTokens.gitSubcommandPush,
                SandboxTokens.gitFlagPorcelain,
                SandboxTokens.gitFlagSetUpstream,
                SandboxTokens.gitDefaultRemoteOrigin,
                branchName
            ]
        }

        let safetyFlags = baseSafetyFlags(
            for: repositoryDirectoryURL,
            extraConfigOverrides: [
                SandboxTokens.gitConfigProtocolAllowUser,
                SandboxTokens.gitConfigSafeBatchSSHCommand
            ]
        )

        var environment = baseEnvironment(homeDirectoryURL: userHomeDirectoryURL)
        if let sshAuthSock = ProcessInfo.processInfo.environment[SandboxTokens.envKeySSHAuthSock],
           !sshAuthSock.isEmpty {
            environment[SandboxTokens.envKeySSHAuthSock] = sshAuthSock
        }

        return (safetyFlags + pushSubcommandArguments, environment)
    }

    // MARK: - Запуск процесса с параллельным вычитыванием потоков и таймаутом

    private func executeGitProcess(
        arguments: [String],
        environment: [String: String],
        timeoutMilliseconds: Int
    ) -> CommandOutput {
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

        let terminationGroup = DispatchGroup()
        terminationGroup.enter()
        let exitedOnce = Mutex(false)
        process.terminationHandler = { _ in
            if exitedOnce.withLock({ let was = $0; $0 = true; return !was }) {
                terminationGroup.leave()
            }
        }

        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            if exitedOnce.withLock({ let was = $0; $0 = true; return !was }) {
                terminationGroup.leave()
            }
            return CommandOutput(exitCode: SafeGitCommandTokens.failedLaunchExitCode)
        }

        return awaitProcessAndReadPipes(
            process: process,
            stdoutPipe: stdoutPipe,
            stderrPipe: stderrPipe,
            terminationGroup: terminationGroup,
            timeoutMilliseconds: timeoutMilliseconds
        )
    }

    private func awaitProcessAndReadPipes(
        process: Process,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        terminationGroup: DispatchGroup,
        timeoutMilliseconds: Int
    ) -> CommandOutput {
        let stdoutBox = MutexBox(Data())
        let stderrBox = MutexBox(Data())
        let readGroup = DispatchGroup()

        let stdoutHandle = stdoutPipe.fileHandleForReading
        let stderrHandle = stderrPipe.fileHandleForReading

        readGroup.enter()
        Self.sharedPipeReaderQueue.async {
            stdoutBox.value = stdoutHandle.readDataToEndOfFile()
            try? stdoutHandle.close()
            readGroup.leave()
        }

        readGroup.enter()
        Self.sharedPipeReaderQueue.async {
            stderrBox.value = stderrHandle.readDataToEndOfFile()
            try? stderrHandle.close()
            readGroup.leave()
        }

        let waitResult = terminationGroup.wait(
            timeout: .now() + .milliseconds(timeoutMilliseconds)
        )
        let didTimeOut = (waitResult == .timedOut)

        if didTimeOut {
            let pid = process.processIdentifier
            if process.isRunning {
                process.terminate()
            }
            let graceWait = terminationGroup.wait(
                timeout: .now() + .milliseconds(SafeGitCommandTokens.terminationGraceMilliseconds)
            )
            if graceWait == .timedOut, pid > 0 {
                _ = Darwin.kill(pid, SIGKILL)
                _ = terminationGroup.wait(
                    timeout: .now() + .milliseconds(SafeGitCommandTokens.terminationGraceMilliseconds)
                )
            }
        }

        _ = readGroup.wait(
            timeout: .now() + .milliseconds(SafeGitCommandTokens.pipeDrainGraceMilliseconds)
        )

        return CommandOutput(
            exitCode: didTimeOut ? SafeGitCommandTokens.timedOutExitCode : process.terminationStatus,
            stdout: stdoutBox.value,
            stderr: stderrBox.value,
            wasTimedOut: didTimeOut
        )
    }

    func baseSafetyFlags(
        for repositoryDirectoryURL: URL,
        extraConfigOverrides: [String] = []
    ) -> [String] {
        var overrides = [
            SandboxTokens.gitConfigDisableFSMonitor,
            SandboxTokens.gitConfigDisableExternalDiff,
            SandboxTokens.gitConfigCatPager,
            SandboxTokens.gitConfigDisableHooksPath,
            SandboxTokens.gitConfigDisableGitProxy,
            SandboxTokens.gitConfigDisableCredentialHelper,
            SandboxTokens.gitConfigDisableSSHCommand
        ]
        overrides.append(contentsOf: Self.filterNeutralizationOverrides(for: repositoryDirectoryURL))
        overrides.append(contentsOf: extraConfigOverrides)

        var flags = [SandboxTokens.gitFlagNoOptionalLocks]
        for override in overrides {
            flags.append(SandboxTokens.gitFlagConfigOverride)
            flags.append(override)
        }
        flags.append(SandboxTokens.gitFlagRepositoryPath)
        flags.append(repositoryDirectoryURL.path)
        return flags
    }

    func baseEnvironment(homeDirectoryURL: URL) -> [String: String] {
        [
            SandboxTokens.envKeyPath: SandboxTokens.defaultSafePathValue,
            SandboxTokens.envKeyLang: SandboxTokens.defaultLocaleValue,
            SandboxTokens.envKeyHome: homeDirectoryURL.path,
            SandboxTokens.envKeyTmpdir: FileManager.default.temporaryDirectory.path,
            SandboxTokens.envKeyGitTerminalPrompt: SandboxTokens.gitDisabledFlagValue,
            SandboxTokens.envKeyGitConfigNoSystem: SandboxTokens.gitEnabledFlagValue
        ]
    }
}
