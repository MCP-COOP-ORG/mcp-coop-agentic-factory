// ABOUTME: EngineRuntimeTests/AgentActivityLoggerAndClearWatermarkTests.swift
// ROLE: Юнит-тесты 4-уровневого контракта AgentActivityLogger, подавления BuiltInSessionStartHook и фильтрации logsClearedAt.
// BOUNDARIES: Изолированные headless-тесты во временной директории без сетевых вызовов и UI.
// CONTEXT: Тестовый таргет EngineRuntimeTests пакета AgenticFactoryKit.

@testable import Domain
@testable import EngineRuntime
@testable import EngineSandbox
import Foundation
import Testing

@Suite("AgentActivityLogger 4-Level Contract & Clear Watermark")
struct AgentActivityLoggerAndClearWatermarkTests {
    @Test
    func `AgentActivityLogger распределяет уровни: tool -> info/error, approval -> warning, Coordinator finish -> success, subagent finish -> info`() {
        let logger = AgentActivityLogger()
        let turnID = UUID()

        let okTool = logger.makeToolExecutionRecord(
            actorTag: .defaultRoot,
            turnID: turnID,
            toolName: "read_file",
            target: "Package.swift",
            isError: false,
            details: "Package.swift",
            durationMilliseconds: 45
        )
        #expect(okTool.level == .info)
        #expect(okTool.category == .toolExecution)
        #expect(okTool.turnID == turnID)
        #expect(okTool.durationMilliseconds == 45)

        let failedTool = logger.makeToolExecutionRecord(
            actorTag: .defaultRoot,
            turnID: turnID,
            toolName: "run_command",
            target: "swift test",
            isError: true,
            details: "Exit code 1",
            durationMilliseconds: 920
        )
        #expect(failedTool.level == .error)
        #expect(failedTool.category == .agentError)
        #expect(failedTool.details == "Exit code 1")

        let approval = logger.makeApprovalRequiredRecord(
            actorTag: .defaultRoot,
            turnID: turnID,
            commandLine: "rm -rf .build",
            reasons: ["Destructive deletion"]
        )
        #expect(approval.level == .warning)
        #expect(approval.category == .userIntervention)

        let mainFinish = logger.makeTurnCompletedRecord(
            actorTag: .defaultRoot,
            turnID: turnID,
            commandCount: 6,
            durationMilliseconds: 3400
        )
        #expect(mainFinish.level == .success)
        #expect(mainFinish.category == .turnCompleted)

        let subagentFinish = logger.makeTurnCompletedRecord(
            actorTag: AgentInstanceID(roleSlug: "architect", ordinal: 1),
            turnID: turnID,
            commandCount: 3,
            durationMilliseconds: 1200
        )
        #expect(subagentFinish.level == .info)
        #expect(subagentFinish.category == .subagent)
    }

    @Test
    func `Встроенные хуки подавляются, а внешние пользовательские хуки логируются как info или warning`() {
        let logger = AgentActivityLogger()
        let builtInDescriptor = AgentHookDescriptor(
            id: AgentHookTokens.builtInSessionStartID,
            eventKind: .sessionStart,
            title: "SessionStart",
            source: .builtInSwift(identifier: AgentHookTokens.builtInSessionStartID),
            isEnabled: true
        )
        let builtInDecision = AgentHookDecision.allow(
            hookID: builtInDescriptor.id,
            eventKind: .sessionStart
        )
        #expect(logger.makeExternalHookRecord(
            actorTag: .defaultRoot,
            descriptor: builtInDescriptor,
            decision: builtInDecision
        ) == nil)

        let externalDescriptor = AgentHookDescriptor(
            id: "custom-lint",
            eventKind: .preToolUse,
            title: "Custom Lint",
            source: .externalScript(scriptPath: ".agents/hooks/lint.sh", expectedSHA256: "abc"),
            isEnabled: true
        )
        let allowedRecord = logger.makeExternalHookRecord(
            actorTag: .defaultRoot,
            descriptor: externalDescriptor,
            decision: .allow(hookID: externalDescriptor.id, eventKind: .preToolUse)
        )
        #expect(allowedRecord?.level == .info)
        #expect(allowedRecord?.category == .userHook)

        let blockedRecord = logger.makeExternalHookRecord(
            actorTag: .defaultRoot,
            descriptor: externalDescriptor,
            decision: .block(hookID: externalDescriptor.id, eventKind: .preToolUse, reason: "Lint failed")
        )
        #expect(blockedRecord?.level == .warning)
        #expect(blockedRecord?.category == .userIntervention)
        #expect(blockedRecord?.details == "Lint failed")
    }

    @Test
    func `BuiltInSessionStartHook не эмитит шумные пользовательские логи`() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("session-start-hook-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: tempDir
        )
        let payload = AgentHookPayload(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            eventKind: .sessionStart,
            workspaceAuthority: authority
        )
        let decision = try await BuiltInSessionStartHook().execute(payload: payload, authority: authority)

        #expect(decision.isAllowed)
        #expect(decision.emittedLogs.isEmpty)
    }

    @Test
    func `SessionCatalogService.loadSessionLogRecords фильтрует записи до отметки clearedAfter`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("catalog-logs-clear-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = JSONLSessionEventStore(sessionsRootURL: tempRoot)
        let sessionID = UUID()
        let oldTime = Date(timeIntervalSince1970: 1_700_000_100)
        let watermark = Date(timeIntervalSince1970: 1_700_000_200)
        let newTime = Date(timeIntervalSince1970: 1_700_000_300)

        let oldRecord = AgentRuntimeLogRecord(
            level: .info,
            actorTag: .defaultRoot,
            message: "Old step",
            timestamp: oldTime
        )
        let newRecord = AgentRuntimeLogRecord(
            level: .success,
            actorTag: .defaultRoot,
            message: "New finish",
            timestamp: newTime
        )

        try await store.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                timestamp: oldTime,
                payload: .logEmitted(record: oldRecord)
            )
        )
        try await store.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                timestamp: newTime,
                payload: .logEmitted(record: newRecord)
            )
        )

        let catalog = SessionCatalogService(sessionStore: store)
        let allLogs = try await catalog.loadSessionLogRecords(sessionID: sessionID, agents: [.defaultRoot])
        #expect(allLogs.count == 2)

        let filteredLogs = try await catalog.loadSessionLogRecords(
            sessionID: sessionID,
            agents: [.defaultRoot],
            clearedAfter: watermark
        )
        #expect(filteredLogs.count == 1)
        #expect(filteredLogs.first?.id == newRecord.id)
    }

    @Test
    func `AgentKernel.bootstrapSession сохраняет logsClearedAt при повторном открытии сессии`() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("kernel-logs-clear-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let sessionsDir = rootURL.appendingPathComponent("sessions", isDirectory: true)
        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsDir)
        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: rootURL),
            snapshotService: WorkspaceSnapshotService(worktreesRootURL: rootURL.appendingPathComponent(
                "snapshots",
                isDirectory: true
            )),
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: rootURL.appendingPathComponent(
                "projects",
                isDirectory: true
            )),
            artifactStore: SessionArtifactStore(sessionsRootURL: sessionsDir),
            telemetryStore: JSONLTelemetryStore(
                sessionsRootURL: sessionsDir,
                telemetryRootURL: rootURL.appendingPathComponent("telemetry", isDirectory: true)
            )
        )

        let authority = try await kernel.bootstrapSession()
        let clearedAt = Date(timeIntervalSince1970: 1_760_123_456)
        _ = try await kernel.updateSessionManifest(sessionID: authority.sessionID) { manifest in
            manifest.logsClearedAt = clearedAt
        }

        _ = try await kernel.bootstrapSession(sessionID: authority.sessionID, authority: authority)
        let reloaded = try await sessionStore.loadManifest(sessionID: authority.sessionID)
        #expect(reloaded?.logsClearedAt == clearedAt)
    }
}
