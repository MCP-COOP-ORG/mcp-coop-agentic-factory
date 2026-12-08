// ABOUTME: PresentationStateTests/EvalCasesStoreTests.swift
// ROLE: Модульные тесты управления Golden Dataset в SettingsStore+EvalCases и пометки логов в DiagnosticsStore+EvalCases.
// BOUNDARIES: Pure Swift Testing поверх PresentationState и Domain; без дискового I/O и UI.
// CONTEXT: Верифицирует реактивные состояния, оптимистичные откаты и порты EvalCases в PresentationStateTests.

import Domain
import Foundation
import PresentationState
import Testing

@MainActor
@Suite("EvalCases SettingsStore & DiagnosticsStore")
struct EvalCasesStoreTests {
    private enum TestTokens {
        static let modelID = "anthropic/claude-sonnet-4"
        static let promptA = "Fix failing migration script"
        static let promptB = "Update tool schema parameters"
        static let diagnosticA = "Undo rollback triggered after edit"
        static let diagnosticB = "Foreman detected repeated tool error"
        static let failureText = "Simulated eval storage failure"
        static let userNote = "Reproduce with empty workspace"
    }

    private struct SimulatedEvalFailure: LocalizedError {
        let message: String
        var errorDescription: String? {
            message
        }
    }

    private func makeCase(
        id: UUID = UUID(),
        origin: EvalCaseOrigin,
        prompt: String,
        diagnostic: String
    ) -> EvalGoldenCase {
        EvalGoldenCase(
            id: id,
            origin: origin,
            metadata: EvalGoldenCaseMetadata(modelIdentifier: TestTokens.modelID, role: .execution),
            promptSummary: prompt,
            toolTrace: [
                EvalToolTraceStep(
                    toolName: "edit_file",
                    argumentsSummary: "path=App.swift",
                    succeeded: false,
                    errorCode: "E_SCHEMA"
                )
            ],
            diagnosticSummary: diagnostic
        )
    }

    @Test
    func `SettingsStore hydrates, reloads, deletes, clears, exports, and toggles autoCaptureEvalCases`() async {
        let caseA = makeCase(origin: .undo, prompt: TestTokens.promptA, diagnostic: TestTokens.diagnosticA)
        let caseB = makeCase(origin: .foremanLoop, prompt: TestTokens.promptB, diagnostic: TestTokens.diagnosticB)
        let exportURL = URL(filePath: "/tmp/eval-golden-cases.jsonl")

        let loadedCasesBox = Box([caseA, caseB])
        var savedAutoCaptureValues: [Bool] = []
        var deletedIDs: [UUID] = []
        var didClear = false

        var port = SettingsActionPort.noop
        port.loadSettings = {
            SettingsSnapshot(autoCaptureEvalCases: false, evalGoldenCases: [caseA])
        }
        port.loadEvalGoldenCases = { loadedCasesBox.value }
        port.deleteEvalGoldenCase = { id in deletedIDs.append(id) }
        port.clearEvalGoldenCases = { didClear = true }
        port.exportEvalGoldenCasesJSONL = { exportURL }
        port.saveAutoCaptureEvalCases = { savedAutoCaptureValues.append($0) }

        let store = SettingsStore(port: port)
        await store.load()
        #expect(!store.autoCaptureEvalCases)
        #expect(store.evalGoldenCases == [caseA])

        await store.setAutoCaptureEvalCases(true)
        #expect(store.autoCaptureEvalCases)
        #expect(savedAutoCaptureValues == [true])

        await store.reloadEvalGoldenCases()
        #expect(store.evalGoldenCases == [caseA, caseB])

        let exported = await store.exportEvalGoldenCasesJSONL()
        #expect(exported == exportURL)
        #expect(store.lastExportedEvalCasesURL == exportURL)

        await store.deleteEvalGoldenCase(id: caseA.id)
        #expect(deletedIDs == [caseA.id])
        #expect(store.evalGoldenCases == [caseB])

        await store.clearEvalGoldenCases()
        #expect(didClear)
        #expect(store.evalGoldenCases.isEmpty)
        #expect(store.lastExportedEvalCasesURL == nil)

        loadedCasesBox.value = []
        await store.reloadEvalGoldenCases()
        #expect(store.evalGoldenCases.isEmpty)
    }

    @Test
    func `SettingsStore rolls back EvalCases mutations and captures error on port failure`() async {
        let caseA = makeCase(origin: .toolSchemaError, prompt: TestTokens.promptA, diagnostic: TestTokens.diagnosticA)
        var port = SettingsActionPort.noop
        port.deleteEvalGoldenCase = { _ in throw SimulatedEvalFailure(message: TestTokens.failureText) }
        port.clearEvalGoldenCases = { throw SimulatedEvalFailure(message: TestTokens.failureText) }
        port.exportEvalGoldenCasesJSONL = { throw SimulatedEvalFailure(message: TestTokens.failureText) }
        port.saveAutoCaptureEvalCases = { _ in throw SimulatedEvalFailure(message: TestTokens.failureText) }

        let store = SettingsStore(
            initialSnapshot: SettingsSnapshot(autoCaptureEvalCases: true, evalGoldenCases: [caseA]),
            port: port
        )

        await store.setAutoCaptureEvalCases(false)
        #expect(store.autoCaptureEvalCases)
        #expect(store.lastErrorMessage == TestTokens.failureText)

        await store.deleteEvalGoldenCase(id: caseA.id)
        #expect(store.evalGoldenCases == [caseA])
        #expect(store.lastErrorMessage == TestTokens.failureText)

        await store.clearEvalGoldenCases()
        #expect(store.evalGoldenCases == [caseA])
        #expect(store.lastErrorMessage == TestTokens.failureText)

        let exported = await store.exportEvalGoldenCasesJSONL()
        #expect(exported == nil)
        #expect(store.lastErrorMessage == TestTokens.failureText)
    }

    @Test
    func `DiagnosticsStore flagLogAsEvalCase forwards log and note and tracks flaggedEvalLogIDs`() async {
        let log = AgentRuntimeLogRecord(
            level: .error,
            actorTag: .defaultRoot,
            message: "Tool schema validation failed",
            details: "Missing required field `path`"
        )
        var capturedLog: AgentRuntimeLogRecord?
        var capturedNote: String?
        let shouldFailBox = Box(false)

        var port = DiagnosticsActionPort.noop
        port.flagLogAsEvalCase = { record, note in
            if shouldFailBox.value {
                throw SimulatedEvalFailure(message: TestTokens.failureText)
            }
            capturedLog = record
            capturedNote = note
            return EvalGoldenCase(
                origin: .manual,
                metadata: EvalGoldenCaseMetadata(modelIdentifier: TestTokens.modelID),
                promptSummary: record.message,
                diagnosticSummary: record.details ?? record.message,
                userNote: note
            )
        }

        let store = DiagnosticsStore(port: port)
        let saved = await store.flagLogAsEvalCase(log, note: TestTokens.userNote)
        #expect(saved != nil)
        #expect(capturedLog == log)
        #expect(capturedNote == TestTokens.userNote)
        #expect(store.flaggedEvalLogIDs.contains(log.id))
        #expect(store.lastErrorMessage == nil)

        if let savedID = saved?.id {
            store.unflagEvalCase(caseID: savedID)
        }
        #expect(!store.flaggedEvalLogIDs.contains(log.id))

        _ = await store.flagLogAsEvalCase(log, note: TestTokens.userNote)
        #expect(store.flaggedEvalLogIDs.contains(log.id))
        store.clearFlaggedEvalCases()
        #expect(store.flaggedEvalLogIDs.isEmpty)

        shouldFailBox.value = true
        let secondLog = AgentRuntimeLogRecord(
            level: .warning,
            actorTag: AgentInstanceID(roleSlug: "explorer"),
            message: "Loop warning"
        )
        let failedSave = await store.flagLogAsEvalCase(secondLog)
        #expect(failedSave == nil)
        #expect(!store.flaggedEvalLogIDs.contains(secondLog.id))
        #expect(store.lastErrorMessage == TestTokens.failureText)
    }
}

private final class Box<Value> {
    var value: Value
    init(_ value: Value) {
        self.value = value
    }
}
