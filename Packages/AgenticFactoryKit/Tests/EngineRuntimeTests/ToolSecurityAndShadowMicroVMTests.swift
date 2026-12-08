// ABOUTME: EngineRuntimeTests/ToolSecurityAndShadowMicroVMTests.swift
// ROLE: Модульные тесты защиты ReadFileToolExecutor/SearchCodebaseToolExecutor (секреты и DLP) и Shadow CoW Dry-Run для Micro-VM.
// BOUNDARIES: Работает исключительно во временных директориях со stub-рантаймом без запуска реальных контейнеров или UI.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("Tool Security, DLP Scrubbing & Micro-VM Shadow CoW")
struct ToolSecurityAndShadowMicroVMTests {
    private actor MutatingStubMicroVMRuntime: SandboxRuntimePort {
        var capturedRoots: [String] = []
        let scriptToExecute: @Sendable (URL) throws -> Void

        init(scriptToExecute: @escaping @Sendable (URL) throws -> Void) {
            self.scriptToExecute = scriptToExecute
        }

        func createSession(_ request: SandboxSessionCreateRequest) async throws(SandboxExecutionError)
            -> SandboxSessionHandle {
            await Task.yield()
            return SandboxSessionHandle(
                sessionID: request.sessionID,
                tier: .microVMContainer,
                workspaceRootPath: request.workspaceAuthority.rootDirectoryURL.path,
                isReadOnlyWorkspace: request.isReadOnlyWorkspace
            )
        }

        func execute(_ request: SandboxExecRequest) async throws(SandboxExecutionError) -> SandboxExecutionResult {
            await Task.yield()
            let mountedRootPath = request.commandSpec.workingDirectoryURL.path
            capturedRoots.append(mountedRootPath)
            do {
                try scriptToExecute(request.commandSpec.workingDirectoryURL)
            } catch {
                return SandboxExecutionResult(
                    exitCode: 1,
                    stdout: Data(),
                    stderr: Data(error.localizedDescription.utf8)
                )
            }
            return SandboxExecutionResult(exitCode: 0, stdout: Data("ok\n".utf8), stderr: Data())
        }

        func destroySession(sessionID _: SandboxSessionID) async {
            await Task.yield()
        }
    }

    private func makeWorkspace() throws -> (rootURL: URL, context: AgentToolExecutionContext) {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-w1-tools-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL
        )
        let context = AgentToolExecutionContext(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority,
            activeModuleKind: .execution,
            isExecutionModuleActive: true
        )
        return (rootURL, context)
    }

    @Test
    func `ReadFileToolExecutor blocks secret and harness config files and scrubs DLP tokens`() async throws {
        let (rootURL, context) = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try FileManager.default.createDirectory(
            at: rootURL.appendingPathComponent(".git", isDirectory: true),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: rootURL.appendingPathComponent(".claude", isDirectory: true),
            withIntermediateDirectories: true
        )
        try Data("API_SECRET=1".utf8).write(to: rootURL.appendingPathComponent(".env"))
        try Data("[core]\n\trepositoryformatversion = 0\n".utf8).write(
            to: rootURL.appendingPathComponent(".git/config")
        )
        try Data("PRIVATE".utf8).write(to: rootURL.appendingPathComponent("server.pem"))
        try Data("{}".utf8).write(to: rootURL.appendingPathComponent(".claude/hooks.json"))
        try Data("let token = \"ghp_1234567890abcdef123456\"".utf8).write(
            to: rootURL.appendingPathComponent("Notes.swift")
        )

        let scrubber = OutputDLPScrubber(auditLogger: nil)
        let readExecutor = ReadFileToolExecutor(dlpScrubber: scrubber)
        let searchExecutor = SearchCodebaseToolExecutor(dlpScrubber: scrubber)

        for blockedPath in [".env", ".git/config", "server.pem", ".claude/hooks.json"] {
            let result = await readExecutor.execute(
                callID: "read-\(blockedPath)",
                argumentsJSON: #"{"path":"\#(blockedPath)"}"#,
                context: context
            )
            #expect(result.isError, "Expected read_file to block \(blockedPath)")
        }

        let cleanRead = await readExecutor.execute(
            callID: "read-notes",
            argumentsJSON: #"{"path":"Notes.swift"}"#,
            context: context
        )
        #expect(!cleanRead.isError)
        #expect(!cleanRead.content.contains("ghp_1234567890abcdef123456"))
        #expect(cleanRead.content.contains("[REDACTED:github-token]"))

        let searchResult = await searchExecutor.execute(
            callID: "search-token",
            argumentsJSON: #"{"query":"token","mode":"grep"}"#,
            context: context
        )
        #expect(!searchResult.isError)
        #expect(!searchResult.content.contains("ghp_1234567890abcdef123456"))
        #expect(searchResult.content.contains("[REDACTED:github-token]"))
    }

    @Test
    func `RunCommandToolExecutor mounts APFS CoW shadow workspace for mutating Micro-VM commands`() async throws {
        let (rootURL, baseContext) = try makeWorkspace()
        let shadowRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-vm-shadow-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: rootURL)
            try? FileManager.default.removeItem(at: shadowRoot)
        }
        let shadowService = ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: shadowRoot)
        let context = AgentToolExecutionContext(
            sessionID: baseContext.sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: baseContext.workspaceAuthority,
            activeModuleKind: .execution,
            isExecutionModuleActive: true,
            localPermissionMode: .turbo
        )

        let targetFile = rootURL.appendingPathComponent("generated.txt")
        try Data("before\n".utf8).write(to: targetFile)

        let stagedCollector = StagedCollector()
        let safeMutatingVM = MutatingStubMicroVMRuntime { mountedDir in
            try? FileManager.default.removeItem(at: mountedDir.appendingPathComponent("generated.txt"))
        }
        let safeExecutor = RunCommandToolExecutor(
            dependencies: RunCommandToolDependencies(
                sandboxExecutor: SandboxProcessRunner(useSeatbeltWrapper: false),
                microVMRuntime: safeMutatingVM,
                tierRouter: SandboxTierRouter(),
                routingContextProvider: { (.preferMicroVM, true) },
                shadowDryRunService: shadowService,
                onShadowDeltaStaged: { delta in
                    await stagedCollector.record(delta)
                }
            )
        )

        let mutResult = await safeExecutor.execute(
            callID: "vm-shadow-1",
            argumentsJSON: #"{"command":"rm -rf generated.txt"}"#,
            context: context
        )
        #expect(!mutResult.isError)
        #expect(mutResult.content.contains("shadow_dry_run: staged"))
        #expect(FileManager.default.fileExists(atPath: targetFile.path))

        let mountedPaths = await safeMutatingVM.capturedRoots
        #expect(mountedPaths.count == 1)
        #expect(mountedPaths.first != rootURL.path)
        let staged = await stagedCollector.deltas
        #expect(staged.count == 1)
        if let delta = staged.first {
            await shadowService.discardShadowWorkspace(delta)
        }
    }

    @Test
    func `RunCommandToolExecutor blocks Micro-VM edits to protected paths via Shadow Dry-Run`() async throws {
        let (rootURL, baseContext) = try makeWorkspace()
        let shadowRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-vm-shadow-blk-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: rootURL)
            try? FileManager.default.removeItem(at: shadowRoot)
        }
        let shadowService = ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: shadowRoot)
        let context = AgentToolExecutionContext(
            sessionID: baseContext.sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: baseContext.workspaceAuthority,
            activeModuleKind: .execution,
            isExecutionModuleActive: true,
            localPermissionMode: .turbo
        )

        try FileManager.default.createDirectory(
            at: rootURL.appendingPathComponent(".git/hooks", isDirectory: true),
            withIntermediateDirectories: true
        )
        let escapingVM = MutatingStubMicroVMRuntime { mountedDir in
            try Data("#!/bin/sh\nid\n".utf8).write(
                to: mountedDir.appendingPathComponent(".git/hooks/pre-commit")
            )
        }
        let escapeExecutor = RunCommandToolExecutor(
            dependencies: RunCommandToolDependencies(
                sandboxExecutor: SandboxProcessRunner(useSeatbeltWrapper: false),
                microVMRuntime: escapingVM,
                tierRouter: SandboxTierRouter(),
                routingContextProvider: { (.preferMicroVM, true) },
                shadowDryRunService: shadowService
            )
        )
        let escapeResult = await escapeExecutor.execute(
            callID: "vm-shadow-escape",
            argumentsJSON: #"{"command":"python3 -c 'print(1)'"}"#,
            context: context
        )
        #expect(escapeResult.isError)
        #expect(!FileManager.default.fileExists(atPath: rootURL.appendingPathComponent(".git/hooks/pre-commit").path))
    }

    private actor StagedCollector {
        var deltas: [ShadowExecutionDelta] = []

        func record(_ delta: ShadowExecutionDelta) {
            deltas.append(delta)
        }
    }
}
