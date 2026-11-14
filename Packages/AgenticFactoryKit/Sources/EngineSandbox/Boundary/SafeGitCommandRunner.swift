// ABOUTME: EngineSandbox/Boundary/SafeGitCommandRunner.swift
// ROLE: Стерильный исполнитель подпроцессов /usr/bin/git без shell-интерполяции с чистым окружением, защитными флагами и контролем таймаута.
// BOUNDARIES: Запрещены shell-интерполяция команд, чтение пользовательских git-конфигов хоста при сканировании и UI-зависимости.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

import CommonFoundation
import Darwin
package import Foundation

/// Типизированные константы кодов завершения и таймаутов стерильного раннера `/usr/bin/git`.
package enum SafeGitCommandTokens: Sendable {
    package static let successExitCode: Int32 = 0
    package static let failedLaunchExitCode: Int32 = -1
    package static let timedOutExitCode: Int32 = -2
    package static let defaultTimeoutMilliseconds: Int = 15_000
    package static let pushTimeoutMilliseconds: Int = 60_000
    package static let minimumTimeoutMilliseconds: Int = 50
    package static let terminationGraceMilliseconds: Int = 50
    package static let pipeReaderQueueLabel = "com.mcp-coop.agentic-factory.safe-git-pipe"
}

/// Единый безопасный исполнитель команд `/usr/bin/git` без shell-интерполяции.
/// Запускает `git` напрямую через `Process` со стерильным словарём окружения (`GIT_TERMINAL_PROMPT=0`, `GIT_CONFIG_NOSYSTEM=1`),
/// отключением внешних диффов, пейджеров, фонового `fsmonitor`, индексных блокировок и защитой от зависаний по таймауту.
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

    package let defaultTimeoutMilliseconds: Int

    package init(defaultTimeoutMilliseconds: Int = SafeGitCommandTokens.defaultTimeoutMilliseconds) {
        self.defaultTimeoutMilliseconds = max(
            SafeGitCommandTokens.minimumTimeoutMilliseconds,
            defaultTimeoutMilliseconds
        )
    }

    /// Проверяет, содержит ли директория маркер Git-репозитория или связанного `git worktree` (`.git` как папка или файл `gitdir:`).
    package func isGitRepository(at directoryURL: URL) -> Bool {
        let gitEntryURL = directoryURL.appendingPathComponent(SandboxTokens.gitDirectoryName)
        return FileManager.default.fileExists(atPath: gitEntryURL.path)
    }

    /// Определяет имя текущей активной ветки Git-репозитория с резервным чтением `symbolic-ref` и фоллбэком на `main` для `detached HEAD`.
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

    /// Выполняет подкоманду `/usr/bin/git` в целевой директории `repositoryDirectoryURL` со стерильным окружением и таймаутом.
    package func runGit(
        subcommandArguments: [String],
        in repositoryDirectoryURL: URL,
        timeoutMilliseconds: Int? = nil
    ) -> CommandOutput {
        let safetyFlags = [
            SandboxTokens.gitFlagNoOptionalLocks,
            SandboxTokens.gitFlagConfigOverride,
            SandboxTokens.gitConfigDisableFSMonitor,
            SandboxTokens.gitFlagConfigOverride,
            SandboxTokens.gitConfigDisableExternalDiff,
            SandboxTokens.gitFlagConfigOverride,
            SandboxTokens.gitConfigCatPager,
            SandboxTokens.gitFlagRepositoryPath,
            repositoryDirectoryURL.path
        ]
        let environment = [
            SandboxTokens.envKeyPath: SandboxTokens.defaultSafePathValue,
            SandboxTokens.envKeyLang: SandboxTokens.defaultLocaleValue,
            SandboxTokens.envKeyHome: repositoryDirectoryURL.path,
            SandboxTokens.envKeyTmpdir: FileManager.default.temporaryDirectory.path,
            SandboxTokens.envKeyGitTerminalPrompt: SandboxTokens.gitDisabledFlagValue,
            SandboxTokens.envKeyGitConfigNoSystem: SandboxTokens.gitEnabledFlagValue
        ]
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
            subcommandArguments: [
                SandboxTokens.gitSubcommandRevParse,
                SandboxTokens.gitFlagAbbrevRef,
                SandboxTokens.gitFlagSymbolicFullName,
                SandboxTokens.gitUpstreamRefExpression
            ],
            in: repositoryDirectoryURL
        )
        let hasUpstream = upstreamCheck.isSuccess && !upstreamCheck.stdoutUTF8.isEmpty

        let pushSubcommandArguments: [String]
        if hasUpstream {
            pushSubcommandArguments = [
                SandboxTokens.gitSubcommandPush,
                SandboxTokens.gitFlagPorcelain
            ]
        } else {
            pushSubcommandArguments = [
                SandboxTokens.gitSubcommandPush,
                SandboxTokens.gitFlagPorcelain,
                SandboxTokens.gitFlagSetUpstream,
                SandboxTokens.gitDefaultRemoteOrigin,
                branchName
            ]
        }

        let safetyFlags = [
            SandboxTokens.gitFlagNoOptionalLocks,
            SandboxTokens.gitFlagConfigOverride,
            SandboxTokens.gitConfigDisableFSMonitor,
            SandboxTokens.gitFlagConfigOverride,
            SandboxTokens.gitConfigDisableExternalDiff,
            SandboxTokens.gitFlagConfigOverride,
            SandboxTokens.gitConfigCatPager,
            SandboxTokens.gitFlagConfigOverride,
            SandboxTokens.gitConfigProtocolAllowUser,
            SandboxTokens.gitFlagConfigOverride,
            SandboxTokens.gitConfigSafeBatchSSHCommand,
            SandboxTokens.gitFlagRepositoryPath,
            repositoryDirectoryURL.path
        ]

        var environment: [String: String] = [
            SandboxTokens.envKeyPath: SandboxTokens.defaultSafePathValue,
            SandboxTokens.envKeyLang: SandboxTokens.defaultLocaleValue,
            SandboxTokens.envKeyHome: userHomeDirectoryURL.path,
            SandboxTokens.envKeyTmpdir: FileManager.default.temporaryDirectory.path,
            SandboxTokens.envKeyGitTerminalPrompt: SandboxTokens.gitDisabledFlagValue,
            SandboxTokens.envKeyGitConfigNoSystem: SandboxTokens.gitEnabledFlagValue
        ]
        if let sshAuthSock = ProcessInfo.processInfo.environment[SandboxTokens.envKeySSHAuthSock],
           !sshAuthSock.isEmpty {
            environment[SandboxTokens.envKeySSHAuthSock] = sshAuthSock
        }

        let resolvedTimeout = max(SafeGitCommandTokens.minimumTimeoutMilliseconds, timeoutMilliseconds)
        let output = executeGitProcess(
            arguments: safetyFlags + pushSubcommandArguments,
            environment: environment,
            timeoutMilliseconds: resolvedTimeout
        )
        return (branchName, output)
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

        let terminationSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            terminationSemaphore.signal()
        }

        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            return CommandOutput(exitCode: SafeGitCommandTokens.failedLaunchExitCode)
        }

        let stdoutBox = MutexBox(Data())
        let stderrBox = MutexBox(Data())
        let readGroup = DispatchGroup()
        let readerQueue = DispatchQueue(
            label: SafeGitCommandTokens.pipeReaderQueueLabel,
            qos: .userInitiated,
            attributes: .concurrent
        )

        let stdoutHandle = stdoutPipe.fileHandleForReading
        let stderrHandle = stderrPipe.fileHandleForReading

        readGroup.enter()
        readerQueue.async {
            let data = stdoutHandle.readDataToEndOfFile()
            stdoutBox.value = data
            readGroup.leave()
        }

        readGroup.enter()
        readerQueue.async {
            let data = stderrHandle.readDataToEndOfFile()
            stderrBox.value = data
            readGroup.leave()
        }

        let waitResult = terminationSemaphore.wait(
            timeout: .now() + .milliseconds(timeoutMilliseconds)
        )
        let didTimeOut = (waitResult == .timedOut)

        if didTimeOut {
            let pid = process.processIdentifier
            if process.isRunning {
                process.terminate()
            }
            let graceWait = terminationSemaphore.wait(
                timeout: .now() + .milliseconds(SafeGitCommandTokens.terminationGraceMilliseconds)
            )
            if graceWait == .timedOut, pid > 0 {
                _ = Darwin.kill(pid, SIGKILL)
                terminationSemaphore.wait()
            }
        }

        readGroup.wait()

        return CommandOutput(
            exitCode: didTimeOut ? SafeGitCommandTokens.timedOutExitCode : process.terminationStatus,
            stdout: stdoutBox.value,
            stderr: stderrBox.value,
            wasTimedOut: didTimeOut
        )
    }
}
