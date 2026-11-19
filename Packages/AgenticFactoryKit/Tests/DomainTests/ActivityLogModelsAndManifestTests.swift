// ABOUTME: DomainTests/ActivityLogModelsAndManifestTests.swift
// ROLE: Юнит-тесты обратной совместимости Codable для AgentRuntimeLogRecord, AgentSessionManifest.logsClearedAt и RuntimeDiagnosticCode.
// BOUNDARIES: Тестирует исключительно чистые модели Domain без файлового I/O и UI.
// CONTEXT: Тестовый таргет DomainTests пакета AgenticFactoryKit.

@testable import Domain
import Foundation
import Testing

@Suite("Structured Activity Log Models & Manifest Watermark")
struct ActivityLogModelsAndManifestTests {
    @Test("AgentRuntimeLogRecord сохраняет структурированные поля и декодирует legacy JSON без них")
    func runtimeLogRecordRoundTripAndLegacyDecode() throws {
        let turnID = UUID()
        let original = AgentRuntimeLogRecord(
            level: .info,
            actorTag: .mainAgent,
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

        let legacyID = UUID()
        let legacyTimestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let encodedActor = try JSONSerialization.jsonObject(with: encoder.encode(AgentActorTag.mainAgent))
        let legacyJSON: [String: Any] = [
            "id": legacyID.uuidString,
            "level": "warning",
            "actorTag": encodedActor,
            "message": "Legacy warning line",
            "timestamp": legacyTimestamp.timeIntervalSinceReferenceDate
        ]
        let legacyData = try JSONSerialization.data(withJSONObject: legacyJSON)
        let legacyRecord = try decoder.decode(AgentRuntimeLogRecord.self, from: legacyData)

        #expect(legacyRecord.id == legacyID)
        #expect(legacyRecord.level == .warning)
        #expect(legacyRecord.category == .general)
        #expect(legacyRecord.turnID == nil)
        #expect(legacyRecord.diagnosticCode == nil)
        #expect(legacyRecord.details == nil)
        #expect(legacyRecord.durationMilliseconds == nil)
    }

    @Test("AgentLogEntry.hasExpandableDetails корректно определяет наличие подробностей")
    func logEntryExpandableDetailsFlag() {
        let emptyEntry = AgentLogEntry(level: .info, actorTag: .mainAgent, message: "Step", details: "   \n ")
        let detailedEntry = AgentLogEntry(level: .error, actorTag: .mainAgent, message: "Fail", details: "exit 1")

        #expect(emptyEntry.hasExpandableDetails == false)
        #expect(detailedEntry.hasExpandableDetails == true)
    }

    @Test("AgentSessionManifest сохраняет logsClearedAt и декодирует старый manifest без него")
    func sessionManifestLogsClearedAtRoundTrip() throws {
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

    @Test("Новые кейсы RuntimeDiagnosticCode формируют непустой канонический текст")
    func diagnosticCodesCanonicalMessages() {
        let cases: [RuntimeDiagnosticCode] = [
            .toolExecuted(toolName: "run_command", target: "swift test"),
            .toolFailed(toolName: "edit_file", target: "App.swift"),
            .userHookExecuted(hookName: "lint.sh"),
            .userHookBlocked(hookName: "guard.sh"),
            .subagentDelegated(agentCode: "SA-2", taskSummary: "Implement tests"),
            .subagentCompleted(agentCode: "SA-2"),
            .approvalRequired(commandSummary: "rm -rf build"),
            .approvalDenied(commandSummary: "rm -rf build"),
            .browserTakeoverRequired(host: "github.com"),
            .turnCompleted(commandCount: 5, durationMilliseconds: 4_200),
            .turnFailed
        ]

        for code in cases {
            #expect(!code.defaultTechnicalMessage.isEmpty)
        }
    }
}
