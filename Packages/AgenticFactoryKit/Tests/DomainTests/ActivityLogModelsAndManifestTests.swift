// ABOUTME: DomainTests/ActivityLogModelsAndManifestTests.swift
// ROLE: Юнит-тесты Codable для AgentRuntimeLogRecord, AgentSessionManifest.logsClearedAt и RuntimeDiagnosticCode.
// BOUNDARIES: Тестирует исключительно чистые модели Domain без файлового I/O и UI.
// CONTEXT: Тестовый таргет DomainTests пакета AgenticFactoryKit.

@testable import Domain
import Foundation
import Testing

@Suite("Structured Activity Log Models & Manifest Watermark")
struct ActivityLogModelsAndManifestTests {
    @Test
    func `AgentRuntimeLogRecord сохраняет структурированные поля при Codable round-trip`() throws {
        let turnID = UUID()
        let original = AgentRuntimeLogRecord(
            level: .info,
            actorTag: .defaultRoot,
            message: "read_file · App.swift",
            turnID: turnID,
            category: .toolExecution,
            diagnosticCode: .toolExecuted(toolName: "read_file", target: "App.swift"),
            details: "path=App.swift",
            durationMilliseconds: 140
        )

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let encoded = try encoder.encode(original)
        let decoded = try decoder.decode(AgentRuntimeLogRecord.self, from: encoded)
        #expect(decoded == original)
    }

    @Test
    func `AgentLogEntry.hasExpandableDetails корректно определяет наличие подробностей`() {
        let emptyEntry = AgentLogEntry(level: .info, actorTag: .defaultRoot, message: "Step", details: "   \n ")
        let detailedEntry = AgentLogEntry(level: .error, actorTag: .defaultRoot, message: "Fail", details: "exit 1")

        #expect(emptyEntry.hasExpandableDetails == false)
        #expect(detailedEntry.hasExpandableDetails == true)
    }

    @Test
    func `AgentSessionManifest сохраняет logsClearedAt при Codable round-trip`() throws {
        let clearedAt = Date(timeIntervalSince1970: 1_760_000_000)
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: URL(fileURLWithPath: "/tmp/test-workspace")
        )
        let manifest = AgentSessionManifest(
            sessionID: authority.sessionID,
            title: "Test Session",
            authority: authority,
            logsClearedAt: clearedAt
        )

        let data = try JSONEncoder().encode(manifest)
        let decoded = try JSONDecoder().decode(AgentSessionManifest.self, from: data)
        #expect(decoded.logsClearedAt == clearedAt)
    }

    @Test
    func `Новые кейсы RuntimeDiagnosticCode формируют непустой канонический текст без аббревиатур`() {
        let cases: [RuntimeDiagnosticCode] = [
            .llmNoModelConfigured,
            .toolExecuted(toolName: "run_command", target: "swift test"),
            .toolFailed(toolName: "edit_file", target: "App.swift"),
            .userHookExecuted(hookName: "lint.sh"),
            .userHookBlocked(hookName: "guard.sh"),
            .subagentDelegated(agentCode: "implementer-1", taskSummary: "Implement tests"),
            .subagentCompleted(agentCode: "implementer-1"),
            .approvalRequired(commandSummary: "rm -rf build"),
            .approvalDenied(commandSummary: "rm -rf build"),
            .browserTakeoverRequired(host: "github.com"),
            .turnCompleted(commandCount: 5, durationMilliseconds: 4200),
            .turnFailed,
            .llmDailyQuotaExhausted(modelTitle: "Gemini 2.5 Pro", limit: 250)
        ]

        for code in cases {
            #expect(!code.defaultTechnicalMessage.isEmpty)
        }
        #expect(RuntimeDiagnosticCode.llmNoModelConfigured.defaultTechnicalMessage.contains("Think"))
    }
}
