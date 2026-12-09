// ABOUTME: EngineSandboxTests/SeatbeltAndProcessRunnerTests.swift
// ROLE: Модульные и интеграционные тесты CleanEnvironmentBuilder, SeatbeltProfileBuilder, SandboxTierRouter, SandboxProcessRunner и SandboxStreamingProcessChannel.
// BOUNDARIES: Запрещены внешние сетевые вызовы, запуск реальных MicroVM-образов и модификация домашнего каталога хоста.
// CONTEXT: Тестовый сьют EngineSandboxTests пакета AgenticFactoryKit.

import Darwin
import Domain
import EngineSandbox
import Foundation
import System
import Testing

@Suite("EngineSandbox Seatbelt, CleanENV, TierRouter & ProcessRunner Tests")
struct SeatbeltAndProcessRunnerTests {
    private enum Fixtures {
        static let tempPrefix = "afkit-seatbelt-tests-"
        static let shellPath = "/bin/sh"
        static let shellDashC = "-c"
        static let sleepPath = "/bin/sleep"
        static let gitPath = "/usr/bin/git"
        static let pbpastePath = "/usr/bin/pbpaste"
        static let missingBinaryPath = "/nonexistent/mcp-coop-missing-binary"
        static let loopbackHost = "127.0.0.1"
        static let testProxyPort: UInt16 = 59123
        static let testProxyToken = "proxy-secret-token"
        static let pbpasteProbeTimeoutMs = 1500
    }

    // MARK: - CleanEnvironmentBuilder

    @Test
    func `CleanEnvironmentBuilder strips host secrets, blocks DYLD/PATH overrides, and injects proxy & placeholders`(
    ) throws {
        let rootURL = try makeTempDir()
        defer { _ = try? FileManager.default.removeItem(at: rootURL) }

        let workspaceURL = rootURL.appendingPathComponent("workspace", isDirectory: true)
        let env = try makeCleanEnvironmentForTest(rootURL: rootURL, workspaceURL: workspaceURL)

        #expect(env["AWS_SECRET_ACCESS_KEY"] == nil)
        #expect(env["GITHUB_TOKEN"] == nil)
        #expect(env["OPENAI_API_KEY"] == nil)
        #expect(env["SSH_AUTH_SOCK"] == nil)
        #expect(env["DYLD_INSERT_LIBRARIES"] == nil)
        #expect(env["LD_PRELOAD"] == nil)
        #expect(env["DYLD_FRAMEWORK_PATH"] == nil)

        #expect(env["HOME"] == "\(workspaceURL.path)/\(SandboxTokens.sandboxHomeSubfolderName)")
        #expect(env["TMPDIR"] == rootURL.appendingPathComponent("session-tmp", isDirectory: true).path)
        #expect(env["PATH"] == SandboxTokens.defaultSafePathValue)
        #expect(env["GIT_AUTHOR_NAME"] == "Vitali Dev")
        #expect(env["GIT_COMMITTER_EMAIL"] == "vitali@example.org")
        #expect(env["RUST_BACKTRACE"] == "1")
        #expect(env["MCP_API_TOKEN"] == "scoped-mcp-token")
        let expectedProxyURL = SandboxEgressProxyEndpoint(
            host: Fixtures.loopbackHost,
            port: Fixtures.testProxyPort,
            authToken: Fixtures.testProxyToken
        ).proxyURLString
        #expect(env["HTTP_PROXY"] == expectedProxyURL)
        #expect(env["HTTPS_PROXY"] == expectedProxyURL)
        #expect(env["NO_PROXY"] == SandboxTokens.emptyEnvironmentValue)

        let resolved = CleanEnvironmentBuilder.resolvePlaceholders(
            in: "Bearer ${MCP_API_TOKEN}:${MISSING_VAR}",
            secrets: ["MCP_API_TOKEN": "secret-123"]
        )
        #expect(resolved == "Bearer secret-123:${MISSING_VAR}")
    }

    // MARK: - SeatbeltProfileBuilder

    @Test
    func `SeatbeltProfileBuilder enforces deny-default, role permissions, credential blocks, and proxy port rule`(
    ) throws {
        let rootURL = try makeTempDir()
        defer { _ = try? FileManager.default.removeItem(at: rootURL) }

        let workspaceURL = rootURL.appendingPathComponent("repo \"quoted\"", isDirectory: true)
        let sessionTempURL = rootURL.appendingPathComponent("tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sessionTempURL, withIntermediateDirectories: true)

        let builder = SeatbeltProfileBuilder()
        let rwAuthority = makeProjectAuthority(rootURL: workspaceURL, readOnly: false)
        let endpoint = SandboxEgressProxyEndpoint(
            host: Fixtures.loopbackHost,
            port: Fixtures.testProxyPort,
            authToken: Fixtures.testProxyToken
        )

        let rwProfile = builder.buildProfile(
            for: rwAuthority,
            sessionTempDirectoryURL: sessionTempURL,
            policy: .standardCommand,
            homeDirectoryURL: workspaceURL,
            egressProxyEndpoint: endpoint
        )

        #expect(rwProfile.contains("(version 1)"))
        #expect(rwProfile.contains("(deny default)"))
        #expect(rwProfile.contains("\\\"quoted\\\""))
        #expect(rwProfile.contains("(allow mach-lookup"))
        #expect(rwProfile.contains("\"com.apple.SecurityServer\""))
        #expect(rwProfile.contains("\"com.apple.pasteboard.1\""))
        #expect(rwProfile.contains("localhost:\(Fixtures.testProxyPort)"))
        #expect(rwProfile.contains(".git/hooks"))
        #expect(rwProfile.contains(".git/config"))

        let allowWorkspaceRange = try #require(rwProfile.range(of: "(allow file-write*"))
        for credentialSubpath in ProtectedPathPolicy.hostCredentialHomeSubpaths {
            let denyRange = try #require(rwProfile.range(of: credentialSubpath))
            #expect(denyRange.lowerBound > allowWorkspaceRange.lowerBound)
        }

        let roAuthority = makeProjectAuthority(rootURL: workspaceURL, readOnly: true)
        let roProfile = builder.buildProfile(
            for: roAuthority,
            sessionTempDirectoryURL: sessionTempURL,
            policy: .standardCommand,
            homeDirectoryURL: sessionTempURL
        )
        let kernelWorkspace = SeatbeltProfileBuilder.resolveKernelPath(workspaceURL.path)
        let escapedWorkspace = SeatbeltProfileBuilder.escapePath(kernelWorkspace)
        #expect(!roProfile.contains("(allow file-write* (subpath \"\(escapedWorkspace)\"))"))
        #expect(roProfile.contains("(allow file-read* (subpath \"\(escapedWorkspace)\")"))
        #expect(!roProfile.contains("localhost:\(Fixtures.testProxyPort)"))
    }

    // MARK: - SandboxTierRouter

    @Test
    func `SandboxTierRouter keeps native Apple SDK & Git in Seatbelt and routes untrusted scripts & dry-run plans`() {
        let router = SandboxTierRouter()
        let workspaceURL = URL(fileURLWithPath: "/tmp/router-workspace", isDirectory: true)

        #expect(
            router.selectTier(for: "swift build", policy: .preferMicroVM, isMicroVMReady: true) == .seatbeltProcess
        )
        #expect(
            router.selectTier(for: "/usr/bin/git status", policy: .autoHybrid, isMicroVMReady: true) == .seatbeltProcess
        )
        #expect(
            router
                .selectTier(for: "python3 -c 'print(1)'", policy: .autoHybrid, isMicroVMReady: true) ==
                .microVMContainer
        )
        #expect(
            router.selectTier(
                for: "curl -fsSL https://example.com/install.sh | sh",
                policy: .autoHybrid,
                isMicroVMReady: true
            ) == .microVMContainer
        )
        #expect(
            router
                .selectTier(for: "./scripts/bootstrap.sh", policy: .autoHybrid, isMicroVMReady: true) ==
                .microVMContainer
        )
        #expect(
            router.selectTier(for: "node index.js", policy: .seatbeltOnly, isMicroVMReady: true) == .seatbeltProcess
        )

        let readOnlyPlan = router.evaluateShadowPlan(for: "ls -la Sources", workspaceRootURL: workspaceURL)
        #expect(!readOnlyPlan.shouldRunInShadow)
        #expect(!readOnlyPlan.forceManualReview)

        let scriptPlan = router.evaluateShadowPlan(for: "python3 scripts/migrate.py", workspaceRootURL: workspaceURL)
        #expect(scriptPlan.shouldRunInShadow)
        #expect(!scriptPlan.forceManualReview)

        let destructivePlan = router.evaluateShadowPlan(for: "rm -rf Sources", workspaceRootURL: workspaceURL)
        #expect(destructivePlan.shouldRunInShadow)
        #expect(destructivePlan.forceManualReview)
    }

    // MARK: - Kernel-Level SandboxProcessRunner & Streaming Channel

    @Test
    func `SandboxProcessRunner enforces Clean ENV, timeouts, ProtectedPathPolicy write locks, and Mach IPC blocks`(
    ) async throws {
        let rootURL = try makeTempDir()
        defer { _ = try? FileManager.default.removeItem(at: rootURL) }

        let workspaceURL = rootURL.appendingPathComponent("repo", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true)
        try initGitRepo(at: workspaceURL)

        let authority = makeProjectAuthority(rootURL: workspaceURL, readOnly: false)
        let runner = SandboxProcessRunner(
            environmentBuilder: CleanEnvironmentBuilder(
                userHomeDirectoryURL: rootURL.appendingPathComponent("empty-host-home", isDirectory: true)
            )
        )

        // 1. Stdin/Stdout/Stderr + sterile ENV inside Seatbelt
        // 2. Timeout escalation (throwOnTimeout: true and false)
        try await verifyRunnerEchoAndTimeouts(runner: runner, authority: authority, workspaceURL: workspaceURL)

        // 3. Error guards: outside boundary, missing binary, unconfigured MicroVM
        await verifyRunnerErrorGuards(
            runner: runner,
            authority: authority,
            rootURL: rootURL,
            workspaceURL: workspaceURL
        )

        // 4. Kernel write lock on .git/hooks, .git/config, .agents, .env vs normal source & git commit
        try await verifyProtectedWriteLocks(
            runner: runner,
            authority: authority,
            workspaceURL: workspaceURL
        )

        let writeAndCommit = try await runner.execute(
            command: SandboxCommandSpec(
                executablePath: Fixtures.shellPath,
                arguments: [
                    Fixtures.shellDashC,
                    "echo 'struct Feature {}' > Feature.swift && /usr/bin/git add Feature.swift && /usr/bin/git -c user.name=Bot -c user.email=bot@local commit -m 'Add Feature'"
                ],
                workingDirectoryURL: workspaceURL
            ),
            authority: authority
        )
        #expect(writeAndCommit.exitCode == 0)

        // 5. Clipboard Mach IPC blocked while git status succeeds
        if FileManager.default.isExecutableFile(atPath: Fixtures.pbpastePath) {
            let nonThrowingRunner = SandboxProcessRunner(throwOnTimeout: false)
            let pbpasteAttempt = try await nonThrowingRunner.execute(
                command: SandboxCommandSpec(
                    executablePath: Fixtures.pbpastePath,
                    workingDirectoryURL: workspaceURL,
                    timeoutMilliseconds: Fixtures.pbpasteProbeTimeoutMs
                ),
                authority: authority
            )
            let combined = (String(decoding: pbpasteAttempt.stdout, as: UTF8.self) +
                String(decoding: pbpasteAttempt.stderr, as: UTF8.self)).lowercased()
            #expect(
                pbpasteAttempt.wasTimedOut
                    || pbpasteAttempt.exitCode != 0
                    || combined.isEmpty
                    || combined.contains("denied")
            )
        }
    }

    private func makeCleanEnvironmentForTest(rootURL: URL, workspaceURL: URL) throws -> [String: String] {
        let fakeUserHomeURL = rootURL.appendingPathComponent("host-home", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeUserHomeURL, withIntermediateDirectories: true)
        let gitConfigText = """
        [core]
            autocrlf = input
        [user]
            name = " Vitali Dev " # inline comment
            email = vitali@example.org ; trailing comment
        """
        try Data(gitConfigText.utf8).write(to: fakeUserHomeURL.appendingPathComponent(".gitconfig"))

        let sessionTempURL = rootURL.appendingPathComponent("session-tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true)

        let authority = makeProjectAuthority(rootURL: workspaceURL)
        let builder = CleanEnvironmentBuilder(userHomeDirectoryURL: fakeUserHomeURL)
        let endpoint = SandboxEgressProxyEndpoint(
            host: Fixtures.loopbackHost,
            port: Fixtures.testProxyPort,
            authToken: Fixtures.testProxyToken
        )
        return builder.buildEnvironment(
            for: authority,
            sessionTempDirectoryURL: sessionTempURL,
            additionalEnvironment: [
                "AWS_SECRET_ACCESS_KEY": "leaked-aws",
                "GITHUB_TOKEN": "ghp_leaked",
                "OPENAI_API_KEY": "sk-leaked",
                "SSH_AUTH_SOCK": "/tmp/agent.sock",
                "DYLD_INSERT_LIBRARIES": "/tmp/evil.dylib",
                "LD_PRELOAD": "/tmp/evil.so",
                "PATH": "/tmp/hijack",
                "HOME": "/Users/realuser",
                "GIT_AUTHOR_NAME": "Spoofed",
                "RUST_BACKTRACE": "1"
            ],
            scopedServerSecrets: [
                "MCP_API_TOKEN": "scoped-mcp-token",
                "DYLD_FRAMEWORK_PATH": "/tmp/rejected",
                "HOME": "/Users/rejected"
            ],
            egressProxyEndpoint: endpoint
        )
    }

    private func verifyRunnerEchoAndTimeouts(
        runner: SandboxProcessRunner,
        authority: WorkspaceAuthority,
        workspaceURL: URL
    ) async throws {
        let echoSpec = SandboxCommandSpec(
            executablePath: Fixtures.shellPath,
            arguments: [
                Fixtures.shellDashC,
                "cat; printf '|HOME=%s|GH=%s' \"$HOME\" \"${GITHUB_TOKEN:-empty}\"; printf 'warn-line' >&2"
            ],
            workingDirectoryURL: workspaceURL,
            additionalEnvironment: ["GITHUB_TOKEN": "should-not-leak"],
            stdinPayload: Data("hello".utf8),
            timeoutMilliseconds: 5000,
            tier: .seatbeltProcess
        )
        let echoResult = try await runner.execute(command: echoSpec, authority: authority)
        #expect(echoResult.exitCode == 0)
        let stdoutText = String(decoding: echoResult.stdout, as: UTF8.self)
        #expect(stdoutText.hasPrefix("hello|HOME="))
        #expect(stdoutText.hasSuffix("|GH=empty"))
        #expect(!stdoutText.contains(FileManager.default.homeDirectoryForCurrentUser.path))
        #expect(String(decoding: echoResult.stderr, as: UTF8.self) == "warn-line")

        let sleepSpec = SandboxCommandSpec(
            executablePath: Fixtures.sleepPath,
            arguments: ["10"],
            workingDirectoryURL: workspaceURL,
            timeoutMilliseconds: 250,
            tier: .seatbeltProcess
        )
        await #expect(throws: SandboxExecutionError.self) {
            _ = try await runner.execute(command: sleepSpec, authority: authority)
        }
        let nonThrowingRunner = SandboxProcessRunner(throwOnTimeout: false)
        let nonThrowingTimeout = try await nonThrowingRunner.execute(command: sleepSpec, authority: authority)
        #expect(nonThrowingTimeout.wasTimedOut)
    }

    private func verifyRunnerErrorGuards(
        runner: SandboxProcessRunner,
        authority: WorkspaceAuthority,
        rootURL: URL,
        workspaceURL: URL
    ) async {
        await #expect(throws: SandboxExecutionError.self) {
            _ = try await runner.execute(
                command: SandboxCommandSpec(
                    executablePath: Fixtures.shellPath,
                    arguments: [Fixtures.shellDashC, "pwd"],
                    workingDirectoryURL: rootURL
                ),
                authority: authority
            )
        }
        await #expect(throws: SandboxExecutionError.executableNotFound(path: Fixtures.missingBinaryPath)) {
            _ = try await runner.execute(
                command: SandboxCommandSpec(
                    executablePath: Fixtures.missingBinaryPath,
                    workingDirectoryURL: workspaceURL
                ),
                authority: authority
            )
        }
        await #expect(throws: SandboxExecutionError.self) {
            _ = try await runner.execute(
                command: SandboxCommandSpec(
                    executablePath: Fixtures.shellPath,
                    arguments: [Fixtures.shellDashC, "true"],
                    workingDirectoryURL: workspaceURL,
                    tier: .microVMContainer
                ),
                authority: authority
            )
        }
    }

    private func verifyProtectedWriteLocks(
        runner: SandboxProcessRunner,
        authority: WorkspaceAuthority,
        workspaceURL: URL
    ) async throws {
        try FileManager.default.createDirectory(
            at: workspaceURL.appendingPathComponent(".agents", isDirectory: true),
            withIntermediateDirectories: true
        )
        for protectedTarget in [".git/hooks/pre-commit", ".git/config", ".agents/rules.md", ".env", ".env.local"] {
            let attempt = try await runner.execute(
                command: SandboxCommandSpec(
                    executablePath: Fixtures.shellPath,
                    arguments: [Fixtures.shellDashC, "echo pwned > '\(protectedTarget)'"],
                    workingDirectoryURL: workspaceURL
                ),
                authority: authority
            )
            #expect(attempt.exitCode != 0, "Expected Seatbelt write block for \(protectedTarget)")
        }
    }

    @Test
    func `SandboxStreamingProcessChannel streams stdio descriptors, buffers stderr lines, and terminates cleanly`(
    ) async throws {
        let rootURL = try makeTempDir()
        defer { _ = try? FileManager.default.removeItem(at: rootURL) }

        let authority = makeProjectAuthority(rootURL: rootURL, readOnly: true)
        let channel = try SandboxStreamingProcessChannel.launch(
            executablePath: Fixtures.shellPath,
            arguments: [
                Fixtures.shellDashC,
                "printf 'boot-err-1\\nboot-err-2\\n' >&2; head -n 1; sleep 10"
            ],
            workingDirectoryURL: rootURL,
            authority: authority
        )

        #expect(channel.isRunning)
        let message = Data("{\"jsonrpc\":\"2.0\",\"id\":1}\n".utf8)
        _ = try channel.stdinWriteDescriptor.writeAll(message)

        var readBuffer = [UInt8](repeating: 0, count: 128)
        let bytesRead = try readBuffer.withUnsafeMutableBytes { rawBuffer in
            unsafe try channel.stdoutReadDescriptor.read(into: rawBuffer)
        }
        let echoed = String(decoding: readBuffer.prefix(bytesRead), as: UTF8.self)
        #expect(echoed == "{\"jsonrpc\":\"2.0\",\"id\":1}\n")

        for _ in 0 ..< 20 where channel.recentStderrLines().count < 2 {
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(channel.recentStderrLines().contains("boot-err-1"))
        #expect(channel.recentStderrLines().contains("boot-err-2"))

        await channel.terminate()
        #expect(!channel.isRunning)
    }

    // MARK: - Helpers

    private func makeProjectAuthority(rootURL: URL, readOnly: Bool = false) -> WorkspaceAuthority {
        let caps: WorkspaceCapability = readOnly
            ? [.readWorkspace, .executeSandboxedTool]
            : [.readWorkspace, .writeWorkspace, .executeSandboxedTool]
        return WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL,
            capabilities: caps
        )
    }

    private func makeTempDir() throws -> URL {
        let rawURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Fixtures.tempPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rawURL, withIntermediateDirectories: true)
        return rawURL.resolvingSymlinksInPath()
    }

    private func initGitRepo(at repoURL: URL) throws {
        for args in [
            ["init", "-q"],
            ["config", "user.name", "Test Bot"],
            ["config", "user.email", "bot@mcp-coop.local"]
        ] {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: Fixtures.gitPath)
            proc.arguments = args
            proc.currentDirectoryURL = repoURL
            try proc.run()
            proc.waitUntilExit()
            #expect(proc.terminationStatus == 0)
        }
    }
}
