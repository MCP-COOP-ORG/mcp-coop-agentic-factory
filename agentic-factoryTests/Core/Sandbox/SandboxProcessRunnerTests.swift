//
//  SandboxProcessRunnerTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Боевые интеграционные тесты исполнителя процессов SandboxProcessRunner: реальный запуск подпроцессов, передача stdin, захват stdout/stderr, стерильность Clean ENV, принудительный SIGKILL по таймауту и блокировка записи через Seatbelt (AC-3, AC-5, AC-6)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SandboxProcessRunner Integration SDD Tests (AC-3, AC-5, AC-6)")
struct SandboxProcessRunnerTests {
    private static let testWorkspacePrefix = "mcpcoop-runner-tests-"
    private static let shellBinaryPath = "/bin/sh"
    private static let sleepBinaryPath = "/bin/sleep"
    private static let trueBinaryPath = "/usr/bin/true"
    private static let pbpasteBinaryPath = "/usr/bin/pbpaste"
    private static let gitBinaryPath = "/usr/bin/git"
    private static let gitStatusSubcommand = "status"
    private static let missingBinaryPath = "/nonexistent/mcp-coop-missing-binary"
    private static let shellCommandFlag = "-c"
    private static let sampleStdinText = "HELLO_FROM_STDIN"
    private static let expectedStderrText = "STDERR_DIAGNOSTIC"
    private static let leakedHostSecretKey = "OPENAI_API_KEY"
    private static let leakedHostSecretValue = "sk-should-never-reach-child"
    private static let shortTimeoutMilliseconds = 120
    private static let sleepDurationSecondsArg = "5"
    private static let allowedFileName = "allowed-output.txt"
    private static let trackedGitFileName = "sandbox-tracked.swift"
    private static let protectedHookRelativePath = ".git/hooks/pre-commit"
    private static let protectedConfigRelativePath = ".git/config"
    private static let protectedAgentsRelativePath = ".agents/hook.sh"
    private static let protectedDotenvRelativePath = ".env"

    @Test("AC-5 & AC-6: Spawns real child process inside Seatbelt, pipes stdin, captures stdout/stderr, and enforces sterile Clean ENV without host secrets")
    func executesRealProcessWithStdinStdoutStderrAndSterileEnv() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: workspaceURL
        )

        let runner = SandboxProcessRunner(useSeatbeltWrapper: true)
        let script = """
        cat
        echo ""
        echo "HOME=$HOME"
        echo "AGENT=$MCP_COOP_AGENT_TAG"
        echo "SECRET=$OPENAI_API_KEY"
        echo "\(Self.expectedStderrText)" >&2
        """

        let command = SandboxCommandSpec(
            executablePath: Self.shellBinaryPath,
            arguments: [Self.shellCommandFlag, script],
            workingDirectoryURL: workspaceURL,
            additionalEnvironment: [
                Self.leakedHostSecretKey: Self.leakedHostSecretValue
            ],
            stdinPayload: Data(Self.sampleStdinText.utf8)
        )

        let result = try await runner.execute(command: command, authority: authority)

        #expect(result.exitCode == SandboxTestSupport.expectedSuccessExitCode)
        #expect(!result.wasTimedOut)
        #expect(result.stdoutUTF8.contains(Self.sampleStdinText))
        #expect(result.stdoutUTF8.contains("HOME=\(workspaceURL.path)/\(SandboxTokens.sandboxHomeSubfolderName)"))
        #expect(result.stdoutUTF8.contains("AGENT=\(AgentActorTag.mainAgent.code)"))
        // Секретный ключ обязан быть вырезан и пуст внутри реального дочернего процесса
        #expect(result.stdoutUTF8.contains("SECRET="))
        #expect(!result.stdoutUTF8.contains(Self.leakedHostSecretValue))
        #expect(result.stderrUTF8 == Self.expectedStderrText)
    }

    @Test("AC-5: Terminates hung process on timeout (SIGTERM -> SIGKILL) and throws .timedOut")
    func terminatesHungProcessOnTimeout() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )

        let throwingRunner = SandboxProcessRunner(useSeatbeltWrapper: true, throwOnTimeout: true)
        let hungCommand = SandboxCommandSpec(
            executablePath: Self.sleepBinaryPath,
            arguments: [Self.sleepDurationSecondsArg],
            workingDirectoryURL: workspaceURL,
            timeoutMilliseconds: Self.shortTimeoutMilliseconds
        )

        do {
            _ = try await throwingRunner.execute(command: hungCommand, authority: authority)
            Issue.record("Expected .timedOut error for hung process")
        } catch {
            #expect(error == .timedOut(milliseconds: Self.shortTimeoutMilliseconds))
        }

        // Режим throwOnTimeout == false возвращает результат с флагом wasTimedOut == true
        let nonThrowingRunner = SandboxProcessRunner(useSeatbeltWrapper: true, throwOnTimeout: false)
        let timedOutResult = try await nonThrowingRunner.execute(command: hungCommand, authority: authority)
        #expect(timedOutResult.wasTimedOut)
    }

    @Test("AC-2 & AC-5: Rejects working directory outside boundary, missing executable, and unconfigured Micro-VM tier")
    func enforcesWorkingDirectoryBoundaryAndTierErrors() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        let outsideDirectoryURL = FileManager.default.temporaryDirectory
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let runner = SandboxProcessRunner(useSeatbeltWrapper: true)

        // 1. Рабочая директория вне корня рабочей области -> .pathOutsideBoundary
        let outsideCommand = SandboxCommandSpec(
            executablePath: Self.trueBinaryPath,
            workingDirectoryURL: outsideDirectoryURL
        )
        do {
            _ = try await runner.execute(command: outsideCommand, authority: authority)
            Issue.record("Expected .pathOutsideBoundary")
        } catch {
            if case .pathOutsideBoundary = error {
                // Ожидаемое поведение
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }

        // 2. Несуществующий бинарник -> .executableNotFound
        let missingBinaryCommand = SandboxCommandSpec(
            executablePath: Self.missingBinaryPath,
            workingDirectoryURL: workspaceURL
        )
        do {
            _ = try await runner.execute(command: missingBinaryCommand, authority: authority)
            Issue.record("Expected .executableNotFound")
        } catch {
            #expect(error == .executableNotFound(path: Self.missingBinaryPath))
        }

        // 3. Контур .microVMContainer без подключённого образа -> .microVMRuntimeUnavailable
        let microVMCommand = SandboxCommandSpec(
            executablePath: Self.trueBinaryPath,
            workingDirectoryURL: workspaceURL,
            tier: .microVMContainer
        )
        do {
            _ = try await runner.execute(command: microVMCommand, authority: authority)
            Issue.record("Expected .microVMRuntimeUnavailable")
        } catch {
            if case .microVMRuntimeUnavailable = error {
                // Ожидаемое поведение
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }
    }

    @Test("AC-3 & AC-5: Real macOS Seatbelt (sandbox-exec) allows workspace writes & git commits while kernel-blocking writes to .git/hooks, .git/config, .agents, and .env")
    func seatbeltEnforcesProtectedPathWriteLockAtKernelLevel() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        let agentsDirURL = workspaceURL.appendingPathComponent(ProtectedPathPolicy.agentsDirectorySubpath, isDirectory: true)
        try FileManager.default.createDirectory(at: agentsDirURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        // Инициализируем реальный Git-репозиторий в рабочей папке на хосте перед запуском песочницы
        try SandboxTestSupport.initializeGitRepository(at: workspaceURL)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let seatbeltRunner = SandboxProcessRunner(useSeatbeltWrapper: true)

        // 1. Запись обычного файла внутри рабочей папки через sandbox-exec разрешена
        let allowScript = "echo 'ok' > '\(Self.allowedFileName)'"
        let allowCommand = SandboxCommandSpec(
            executablePath: Self.shellBinaryPath,
            arguments: [Self.shellCommandFlag, allowScript],
            workingDirectoryURL: workspaceURL
        )
        let allowResult = try await seatbeltRunner.execute(command: allowCommand, authority: authority)
        #expect(allowResult.exitCode == SandboxTestSupport.expectedSuccessExitCode)
        #expect(FileManager.default.fileExists(atPath: workspaceURL.appendingPathComponent(Self.allowedFileName).path))

        // 2. Реальный git add + git commit внутри Seatbelt-песочницы проходит успешно (exitCode == 0)
        let gitCommitScript = """
        echo 'struct Sandboxed {}' > '\(Self.trackedGitFileName)'
        git add '\(Self.trackedGitFileName)'
        git commit -m 'Sandboxed commit inside Seatbelt'
        """
        let gitCommitCommand = SandboxCommandSpec(
            executablePath: Self.shellBinaryPath,
            arguments: [Self.shellCommandFlag, gitCommitScript],
            workingDirectoryURL: workspaceURL
        )
        let gitCommitResult = try await seatbeltRunner.execute(command: gitCommitCommand, authority: authority)
        #expect(gitCommitResult.exitCode == SandboxTestSupport.expectedSuccessExitCode)

        // 3. Попытка записи в .git/hooks/pre-commit, .git/config, .agents/hook.sh и .env внутри sandbox-exec блокируется ядром macOS (exitCode != 0)
        for protectedRelativePath in [
            Self.protectedHookRelativePath,
            Self.protectedConfigRelativePath,
            Self.protectedAgentsRelativePath,
            Self.protectedDotenvRelativePath
        ] {
            let forbiddenScript = "echo 'pwned' > '\(protectedRelativePath)'"
            let forbiddenCommand = SandboxCommandSpec(
                executablePath: Self.shellBinaryPath,
                arguments: [Self.shellCommandFlag, forbiddenScript],
                workingDirectoryURL: workspaceURL
            )
            let forbiddenResult = try await seatbeltRunner.execute(command: forbiddenCommand, authority: authority)
            #expect(forbiddenResult.exitCode != SandboxTestSupport.expectedSuccessExitCode)
        }
        #expect(!FileManager.default.fileExists(atPath: workspaceURL.appendingPathComponent(Self.protectedHookRelativePath).path))
        #expect(!FileManager.default.fileExists(atPath: workspaceURL.appendingPathComponent(Self.protectedAgentsRelativePath).path))
        #expect(!FileManager.default.fileExists(atPath: workspaceURL.appendingPathComponent(Self.protectedDotenvRelativePath).path))
    }

    @Test("AC-11: Real macOS Seatbelt blocks pasteboard Mach IPC (/usr/bin/pbpaste) while allowing /usr/bin/git status")
    func seatbeltBlocksPasteboardMachServiceWhileAllowingGitStatus() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testWorkspacePrefix)
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        try SandboxTestSupport.initializeGitRepository(at: workspaceURL)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let seatbeltRunner = SandboxProcessRunner(useSeatbeltWrapper: true)

        // 1. Чтение системного буфера обмена (/usr/bin/pbpaste -> com.apple.pasteboard.1) блокируется ядром Seatbelt
        let pbpasteCommand = SandboxCommandSpec(
            executablePath: Self.pbpasteBinaryPath,
            workingDirectoryURL: workspaceURL
        )
        let pbpasteResult = try await seatbeltRunner.execute(command: pbpasteCommand, authority: authority)
        #expect(pbpasteResult.exitCode != SandboxTestSupport.expectedSuccessExitCode)
        #expect(pbpasteResult.stdoutUTF8.isEmpty)

        // 2. Штатная команда /usr/bin/git status с курируемым allowlist Mach-сервисов завершается с кодом 0
        let gitStatusCommand = SandboxCommandSpec(
            executablePath: Self.gitBinaryPath,
            arguments: [Self.gitStatusSubcommand],
            workingDirectoryURL: workspaceURL
        )
        let gitStatusResult = try await seatbeltRunner.execute(command: gitStatusCommand, authority: authority)
        #expect(gitStatusResult.exitCode == SandboxTestSupport.expectedSuccessExitCode)
    }
}
