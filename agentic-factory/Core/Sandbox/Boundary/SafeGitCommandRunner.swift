//
//  SafeGitCommandRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Безопасный исполнитель команд /usr/bin/git без shell-интерполяции со стерильным окружением и защитными флагами 2026 года (--no-optional-locks, core.fsmonitor=false, diff.external=, core.pager=cat) (AC-4 / Zero-Trust Git / Sendable / DRY)
//

import Foundation

/// Единый безопасный исполнитель команд `/usr/bin/git` (`AC-4` / `100% DRY`).
/// Запускает `git` напрямую через `Process` без shell-интерполяции, со стерильным словарём окружения
/// (`GIT_TERMINAL_PROMPT=0`, `GIT_CONFIG_NOSYSTEM=1`) и принудительным отключением внешних диффов,
/// пейджеров, фонового `fsmonitor` и индексных блокировок (`.git/index.lock`).
nonisolated public struct SafeGitCommandRunner: Sendable {
    private static let successExitCode: Int32 = 0
    private static let failedLaunchExitCode: Int32 = -1

    /// Детерминированный результат выполнения подкоманды `/usr/bin/git`.
    public struct CommandOutput: Sendable, Equatable {
        public let exitCode: Int32
        public let stdout: Data
        public let stderr: Data

        public var isSuccess: Bool {
            exitCode == SafeGitCommandRunner.successExitCode
        }

        public var stdoutUTF8: String {
            String(decoding: stdout, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        public var stderrUTF8: String {
            String(decoding: stderr, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        public init(
            exitCode: Int32,
            stdout: Data = Data(),
            stderr: Data = Data()
        ) {
            self.exitCode = exitCode
            self.stdout = stdout
            self.stderr = stderr
        }
    }

    public init() {}

    /// Проверяет, содержит ли директория маркер Git-репозитория или связанного `git worktree` (`.git` как папка или файл `gitdir:`).
    public func isGitRepository(at directoryURL: URL) -> Bool {
        let gitEntryURL = directoryURL.appendingPathComponent(SandboxTokens.gitDirectoryName)
        return FileManager.default.fileExists(atPath: gitEntryURL.path)
    }

    /// Определяет имя текущей активной ветки Git-репозитория (с резервным чтением `symbolic-ref` для репозиториев без первого коммита и фоллбэком на `main` для `detached HEAD`).
    public func detectCurrentBranch(in directoryURL: URL) -> String? {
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

    /// Выполняет подкоманду `/usr/bin/git` в целевой директории `repositoryDirectoryURL` с жёсткими флагами безопасности 2026 года.
    public func runGit(
        subcommandArguments: [String],
        in repositoryDirectoryURL: URL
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
        return executeGitProcess(
            arguments: safetyFlags + subcommandArguments,
            environment: environment
        )
    }

    /// Безопасно выполняет fast-forward `git push` текущей активной ветки в удалённый репозиторий без shell-интерполяции и без флагов `--force`.
    /// Защищает от подмены `core.sshCommand` и внешних протоколов (`protocol.allow=user`, `CVE-2026-48124`) и пробрасывает только минимальный белый список авторизации (`HOME`, `SSH_AUTH_SOCK`, `GIT_TERMINAL_PROMPT=0`).
    public func pushUnpushedCommits(
        in repositoryDirectoryURL: URL,
        userHomeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> (branchName: String, output: CommandOutput) {
        guard isGitRepository(at: repositoryDirectoryURL),
              let branchName = detectCurrentBranch(in: repositoryDirectoryURL),
              !branchName.isEmpty,
              branchName != SandboxTokens.gitHeadRefLiteral,
              !branchName.hasPrefix(SandboxTokens.gitDisallowedOptionPrefix) else {
            return ("", CommandOutput(exitCode: Self.failedLaunchExitCode))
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

        let output = executeGitProcess(
            arguments: safetyFlags + pushSubcommandArguments,
            environment: environment
        )
        return (branchName, output)
    }

    private func executeGitProcess(
        arguments: [String],
        environment: [String: String]
    ) -> CommandOutput {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return CommandOutput(exitCode: Self.failedLaunchExitCode)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: SandboxTokens.gitBinaryPath)
        process.arguments = arguments
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
            // Читаем потоки вывода до waitUntilExit(), чтобы не допустить дедлока при переполнении 64-КБ буфера ОС на больших диффах.
            let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return CommandOutput(
                exitCode: process.terminationStatus,
                stdout: stdoutData,
                stderr: stderrData
            )
        } catch {
            return CommandOutput(exitCode: Self.failedLaunchExitCode)
        }
    }
}
