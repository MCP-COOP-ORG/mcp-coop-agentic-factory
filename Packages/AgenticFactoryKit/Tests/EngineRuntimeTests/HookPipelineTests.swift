// ABOUTME: EngineRuntimeTests/HookPipelineTests.swift
// ROLE: Модульные тесты BuiltInSessionStartHook, ExternalScriptHookRunner (SHA-256) и fail-closed диспетчера HookPipelineDispatcher.
// BOUNDARIES: Запрещены обращения к AppStrings, запуск неконтролируемых внешних процессов хоста и UI-зависимости.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import Testing

private final class RecordingSandboxExecutorStub: SandboxExecuting, Sendable {
    private let state: MutexBox<(calls: [SandboxCommandSpec], nextResult: SandboxExecutionResult)>

    init(nextResult: SandboxExecutionResult) {
        self.state = MutexBox((calls: [], nextResult: nextResult))
    }

    var recordedCalls: [SandboxCommandSpec] {
        state.withLock { $0.calls }
    }

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority
        // swiftlint:disable:next async_without_await
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        state.withLock { box in
            box.calls.append(command)
            return box.nextResult
        }
    }
}

@Suite("Hook Pipeline, SHA-256 Verification & RuntimeDiagnosticCode Tests")
struct HookPipelineTests {
    private enum Tokens {
        static let tempPrefix = "afkit-hooks-tests-"
        static let scriptFileName = "pre_tool_check.sh"
        static let secondScriptFileName = "should_not_run.sh"
        static let scriptBody = "#!/bin/sh\nexit 0\n"
        static let repeatUnit = "A"
        static let oversizedLength: Int = 400
        static let hookIDFirst = "custom.hook.first"
        static let hookIDSecond = "custom.hook.second"
        static let hookIDDisabled = "custom.hook.disabled"
        static let hookTitleFirst = "Verify Write Policy"
        static let hookTitleSecond = "Post Check"
        static let stdoutAllowedSummary = "Hook verified write target"
        static let stderrBlockedReason = "Mutation rejected by project policy"
        static let bogusSHA256 = "0000000000000000000000000000000000000000000000000000000000000000"
    }

    private static func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Tokens.tempPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [
            .posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions
        ])
        return dir
    }

    @Test
    func `BuiltInSessionStartHook emits RuntimeDiagnosticCode messages and truncates .context/index.md preview`(
    ) async throws {
        let fm = FileManager.default
        let scratchDir = try Self.makeTempDir()
        defer { try? fm.removeItem(at: scratchDir) }
        let projectDir = try Self.makeTempDir()
        defer { try? fm.removeItem(at: projectDir) }

        let hook = BuiltInSessionStartHook()

        // 1. Scratch session
        let scratchAuth = WorkspaceAuthority(
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: scratchDir
        )
        let scratchPayload = AgentHookPayload(
            sessionID: scratchAuth.sessionID,
            actorTag: .defaultRoot,
            eventKind: .sessionStart,
            workspaceAuthority: scratchAuth
        )
        let scratchDecision = try await hook.execute(payload: scratchPayload, authority: scratchAuth)
        #expect(scratchDecision.isAllowed)
        #expect(scratchDecision.hookID == AgentHookTokens.builtInSessionStartID)
        #expect(scratchDecision.emittedLogs.isEmpty)

        // 2. Project session with oversized .context/index.md
        let contextDir = projectDir.appendingPathComponent(SandboxTokens.contextDirectoryName, isDirectory: true)
        try fm.createDirectory(at: contextDir, withIntermediateDirectories: true)
        let oversizedIndex = String(repeating: Tokens.repeatUnit, count: Tokens.oversizedLength)
        try Data(oversizedIndex.utf8).write(
            to: contextDir.appendingPathComponent(SandboxTokens.contextIndexFileName, isDirectory: false)
        )

        let projectAuth = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: projectDir.path),
            rootDirectoryURL: projectDir
        )
        let projectPayload = AgentHookPayload(
            sessionID: projectAuth.sessionID,
            actorTag: .defaultRoot,
            eventKind: .sessionStart,
            workspaceAuthority: projectAuth
        )
        let projectDecision = try await hook.execute(payload: projectPayload, authority: projectAuth)
        #expect(projectDecision.isAllowed)
        #expect(projectDecision.contextSummary?.count == SandboxTokens.previewMaxCharacters)
        #expect(projectDecision.emittedLogs.isEmpty)
    }

    @Test
    func `ExternalScriptHookRunner verifies SHA-256 via SHA256Digest, blocks untrusted digests with RuntimeDiagnosticCode, and executes trusted scripts`(
    ) async throws {
        let fm = FileManager.default
        let projectDir = try Self.makeTempDir()
        defer { try? fm.removeItem(at: projectDir) }

        let scriptURL = projectDir.appendingPathComponent(Tokens.scriptFileName)
        try Data(Tokens.scriptBody.utf8).write(to: scriptURL)

        let expectedHex = SHA256Digest.hex(for: Tokens.scriptBody)
        #expect(try ExternalScriptHookRunner.computeSHA256Hex(of: scriptURL) == expectedHex)
        #expect(throws: SandboxExecutionError.self) {
            _ = try ExternalScriptHookRunner.computeSHA256Hex(of: projectDir)
        }

        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: projectDir.path),
            rootDirectoryURL: projectDir
        )
        let payload = AgentHookPayload(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            eventKind: .preToolUse,
            workspaceAuthority: authority,
            targetRelativePath: "Sources/App.swift"
        )
        let descriptor = AgentHookDescriptor(
            id: Tokens.hookIDFirst,
            eventKind: .preToolUse,
            title: Tokens.hookTitleFirst,
            source: .externalScript(scriptPath: scriptURL.path, expectedSHA256: expectedHex.uppercased())
        )

        let allowStub = RecordingSandboxExecutorStub(
            nextResult: SandboxExecutionResult(
                exitCode: AgentHookTokens.exitCodeAllow,
                stdout: Data(Tokens.stdoutAllowedSummary.utf8),
                durationMilliseconds: 5
            )
        )
        let untrustedRunner = ExternalScriptHookRunner(sandboxExecutor: allowStub, trustedDigests: [])
        let blockedByDigest = try await untrustedRunner.execute(
            descriptor: descriptor, payload: payload, authority: authority
        )
        #expect(!blockedByDigest.isAllowed)
        #expect(blockedByDigest.isExternalScript)
        #expect(blockedByDigest.reason == RuntimeDiagnosticCode.externalHookBlockedDigest.defaultTechnicalMessage)
        #expect(blockedByDigest.emittedLogs.first?.message == RuntimeDiagnosticCode.externalHookBlockedDigest
            .defaultTechnicalMessage)
        #expect(allowStub.recordedCalls.isEmpty)

        await #expect(throws: SandboxExecutionError.self) {
            _ = try await untrustedRunner.execute(
                descriptor: descriptor, payload: payload, authority: authority, throwOnUntrustedDigest: true
            )
        }

        try await assertTrustedAndFailingScriptRuns(
            scriptURL: scriptURL, expectedHex: expectedHex, allowStub: allowStub,
            descriptor: descriptor, payload: payload, authority: authority
        )
    }

    // swiftlint:disable:next function_parameter_count
    private func assertTrustedAndFailingScriptRuns(
        scriptURL: URL,
        expectedHex: String,
        allowStub: RecordingSandboxExecutorStub,
        descriptor: AgentHookDescriptor,
        payload: AgentHookPayload,
        authority: WorkspaceAuthority
    ) async throws {
        let mismatchDescriptor = AgentHookDescriptor(
            id: Tokens.hookIDFirst,
            eventKind: .preToolUse,
            title: Tokens.hookTitleFirst,
            source: .externalScript(scriptPath: scriptURL.path, expectedSHA256: Tokens.bogusSHA256)
        )
        let trustedRunner = ExternalScriptHookRunner(
            sandboxExecutor: allowStub,
            trustedDigests: [expectedHex.uppercased()]
        )
        let mismatchDecision = try await trustedRunner.execute(
            descriptor: mismatchDescriptor,
            payload: payload,
            authority: authority
        )
        #expect(!mismatchDecision.isAllowed)
        #expect(allowStub.recordedCalls.isEmpty)

        let allowedDecision = try await trustedRunner.execute(
            descriptor: descriptor,
            payload: payload,
            authority: authority
        )
        #expect(allowedDecision.isAllowed)
        #expect(allowedDecision.contextSummary == Tokens.stdoutAllowedSummary)
        let recordedCommand = try #require(allowStub.recordedCalls.first)
        let decodedStdinPayload = try JSONDecoder().decode(
            AgentHookPayload.self,
            from: #require(recordedCommand.stdinPayload)
        )
        #expect(decodedStdinPayload == payload)

        let failStub = RecordingSandboxExecutorStub(
            nextResult: SandboxExecutionResult(
                exitCode: AgentHookTokens.exitCodeBlock,
                stderr: Data(Tokens.stderrBlockedReason.utf8),
                durationMilliseconds: 4
            )
        )
        let failingRunner = ExternalScriptHookRunner(sandboxExecutor: failStub, trustedDigests: [expectedHex])
        let scriptBlockDecision = try await failingRunner.execute(
            descriptor: descriptor,
            payload: payload,
            authority: authority
        )
        #expect(!scriptBlockDecision.isAllowed)
        #expect(scriptBlockDecision.reason == Tokens.stderrBlockedReason)
    }

    @Test
    func `HookPipelineDispatcher enforces deterministic built-in ordering and fail-closed short-circuiting`(
    ) async throws {
        let fm = FileManager.default
        let projectDir = try Self.makeTempDir()
        defer { try? fm.removeItem(at: projectDir) }

        let (firstScriptURL, secondScriptURL, secondDigest) = try prepareDispatcherScripts(in: projectDir)
        let stub = RecordingSandboxExecutorStub(
            nextResult: SandboxExecutionResult(
                exitCode: AgentHookTokens.exitCodeAllow,
                stdout: Data(Tokens.stdoutAllowedSummary.utf8),
                durationMilliseconds: 2
            )
        )
        let dispatcher = HookPipelineDispatcher(
            externalScriptRunner: ExternalScriptHookRunner(sandboxExecutor: stub, trustedDigests: [secondDigest])
        )
        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: projectDir.path),
            rootDirectoryURL: projectDir
        )
        let customHooks = makeDispatcherTestHooks(
            firstScriptURL: firstScriptURL,
            secondScriptURL: secondScriptURL,
            secondDigest: secondDigest
        )
        let payload = AgentHookPayload(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            eventKind: .userPromptSubmit,
            workspaceAuthority: authority,
            userPrompt: "Refactor parser"
        )

        let decisions = try await dispatcher.dispatch(payload: payload, authority: authority, customHooks: customHooks)

        #expect(decisions.map(\.hookID) == [AgentHookTokens.builtInUserPromptSubmitID, Tokens.hookIDFirst])
        #expect(decisions.first?.isAllowed == true)
        #expect(decisions.last?.isAllowed == false)
        #expect(stub.recordedCalls.isEmpty)
    }

    private func prepareDispatcherScripts(in projectDir: URL) throws -> (URL, URL, String) {
        let firstScriptURL = projectDir.appendingPathComponent(Tokens.scriptFileName)
        let secondScriptURL = projectDir.appendingPathComponent(Tokens.secondScriptFileName)
        try Data(Tokens.scriptBody.utf8).write(to: firstScriptURL)
        try Data("#!/bin/sh\necho second\n".utf8).write(to: secondScriptURL)
        let secondDigest = try ExternalScriptHookRunner.computeSHA256Hex(of: secondScriptURL)
        return (firstScriptURL, secondScriptURL, secondDigest)
    }

    private func makeDispatcherTestHooks(
        firstScriptURL: URL,
        secondScriptURL: URL,
        secondDigest: String
    ) -> [AgentHookDescriptor] {
        [
            AgentHookDescriptor(
                id: Tokens.hookIDDisabled,
                eventKind: .userPromptSubmit,
                title: "Disabled Hook",
                source: .externalScript(scriptPath: firstScriptURL.path, expectedSHA256: nil),
                isEnabled: false
            ),
            AgentHookDescriptor(
                id: Tokens.hookIDFirst,
                eventKind: .userPromptSubmit,
                title: Tokens.hookTitleFirst,
                source: .externalScript(scriptPath: firstScriptURL.path, expectedSHA256: nil),
                isEnabled: true
            ),
            AgentHookDescriptor(
                id: Tokens.hookIDSecond,
                eventKind: .userPromptSubmit,
                title: Tokens.hookTitleSecond,
                source: .externalScript(scriptPath: secondScriptURL.path, expectedSHA256: secondDigest),
                isEnabled: true
            )
        ]
    }

    @Test
    func `AgentToolDispatcher fails closed and emits audit event when PreToolUse hook throws`() async throws {
        let projectDir = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(atPath: projectDir.path) }

        let auditFileURL = projectDir.appendingPathComponent("security-audit.jsonl")
        let auditStore = SecurityAuditLedgerStore(fileURL: auditFileURL)
        let stubExecutor = RecordingSandboxExecutorStub(
            nextResult: SandboxExecutionResult(exitCode: 0, stdout: Data("should not run".utf8), stderr: Data())
        )
        let dispatcher = AgentToolDispatcher(
            executors: [ReadFileToolExecutor()],
            hookDispatcher: ThrowingPreToolHookDispatcherStub(),
            zeroTrustDependencies: ZeroTrustRuntimeDependencies(auditLogger: auditStore)
        )
        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: projectDir.path),
            rootDirectoryURL: projectDir
        )
        let context = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority
        )
        let call = AgentToolCall(id: "call-1", toolName: "read_file", argumentsJSON: #"{"path":"README.md"}"#)

        let outcome = await dispatcher.dispatch(call: call, context: context)
        #expect(outcome.result.isError == true)
        #expect(stubExecutor.recordedCalls.isEmpty)

        let events = await auditStore.loadRecentEvents(limit: 10)
        #expect(events.contains { $0.kind == .protectedPathBlocked && $0.sessionID == authority.sessionID })
    }
}

private struct ThrowingPreToolHookDispatcherStub: AgentHookDispatching {
    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
    ) async throws(SandboxExecutionError) -> [AgentHookDecision] {
        await Task.yield()
        _ = (authority, customHooks)
        if payload.eventKind == .preToolUse {
            throw .processLaunchFailed(reason: "Hook runner crashed")
        }
        return []
    }
}
