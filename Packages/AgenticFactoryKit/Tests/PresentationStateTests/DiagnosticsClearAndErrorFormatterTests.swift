// ABOUTME: PresentationStateTests/DiagnosticsClearAndErrorFormatterTests.swift
// ROLE: Юнит-тесты персистентной очистки логов DiagnosticsStore и инъекции PresentationErrorFormatter во все сторы.
// BOUNDARIES: Изолированные @MainActor тесты без DesignSystem, Engine* и дискового I/O.
// CONTEXT: Тестовый таргет PresentationStateTests пакета AgenticFactoryKit.

@testable import Domain
@testable import PresentationState
import Foundation
import Testing

@Suite("Diagnostics Clear Persistence & Store Error Formatter Injection")
struct DiagnosticsClearAndErrorFormatterTests {
    private enum RawTestError: Error {
        case rawTechnicalFailure
    }

    @Test("DiagnosticsStore.clearLogsPersisting очищает память и вызывает port.clearLogs для активной сессии")
    func clearLogsPersistingCallsPort() async {
        let sessionID = UUID()
        var clearedSessionIDs: [UUID] = []

        let port = DiagnosticsActionPort(
            clearLogs: { id in
                clearedSessionIDs.append(id)
            }
        )
        let store = DiagnosticsStore(
            activeSessionID: sessionID,
            initialSnapshot: DiagnosticsSnapshot(
                logs: [AgentRuntimeLogRecord(level: .info, actorTag: .mainAgent, message: "Step 1")]
            ),
            port: port
        )

        #expect(store.logs.count == 1)
        await store.clearLogsPersisting()
        #expect(store.logs.isEmpty)
        #expect(clearedSessionIDs == [sessionID])
    }

    @Test("Инъекция formatError перехватывает сырые ошибки в DiagnosticsStore и SettingsStore")
    func customErrorFormatterInterceptsRawErrors() async {
        let normalizedText = "Friendly localized error"
        let formatter: PresentationErrorFormatter = { _ in normalizedText }

        let diagnosticsStore = DiagnosticsStore(
            activeSessionID: UUID(),
            port: DiagnosticsActionPort(
                loadDiagnostics: { _ in throw RawTestError.rawTechnicalFailure }
            ),
            formatError: formatter
        )
        await diagnosticsStore.loadDiagnostics(sessionID: UUID())
        #expect(diagnosticsStore.lastErrorMessage == normalizedText)

        let settingsStore = SettingsStore(
            port: SettingsActionPort(
                loadSettings: { throw RawTestError.rawTechnicalFailure }
            ),
            formatError: formatter
        )
        await settingsStore.load()
        #expect(settingsStore.lastErrorMessage == normalizedText)
    }
}
