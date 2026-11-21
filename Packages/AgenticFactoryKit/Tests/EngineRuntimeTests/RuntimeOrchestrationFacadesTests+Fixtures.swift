// ABOUTME: EngineRuntimeTests/RuntimeOrchestrationFacadesTests+Fixtures.swift
// ROLE: Лёгкие заглушки и тестовые двойники для проверки фасадов оркестрации EngineRuntime.
// BOUNDARIES: Без сетевых вызовов и дискового Keychain; используется только модулем EngineRuntimeTests.
// CONTEXT: Выделяет вспомогательные стабы (Keychain, компакция, откат изменений) из RuntimeOrchestrationFacadesTests.

import CommonFoundation
import Domain
import Foundation

final class InMemoryTestMCPKeychainStore: MCPKeychainStoring, Sendable {
    private let secrets = MutexBox<[String: String]>([:])

    func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        secrets.withLock { $0["\(serverID)::\(keyName)"] = secretValue }
    }

    func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        secrets.read { $0["\(serverID)::\(keyName)"] }
    }

    func deleteServerSecret(serverID: String, keyName: String) throws {
        _ = secrets.withLock { $0.removeValue(forKey: "\(serverID)::\(keyName)") }
    }
}

enum StubCompactionMetrics {
    static let tokensBefore = 1200
    static let tokensAfter = 240
}

struct StubCompactionService: SessionContextCompacting {
    // swiftlint:disable:next async_without_await
    func compactSessionContext(request: SessionContextCompactionRequest) async throws
        -> ContextCompactionSummaryMetadata {
        ContextCompactionSummaryMetadata(
            summaryMarkdown: "### Compacted Summary\nPreserved architectural invariants.",
            focusInstruction: request.focusInstruction,
            estimatedTokensBefore: StubCompactionMetrics.tokensBefore,
            estimatedTokensAfter: StubCompactionMetrics.tokensAfter,
            compactedTurnCount: request.compactedTurnCount
        )
    }
}

struct StubWorkspaceRevertService: WorkspaceChangesReverting {
    func revertFile(_ fileItem: AgentChangedFileItem, authority: WorkspaceAuthority) -> Bool {
        true
    }

    func revertAllFiles(_ files: [AgentChangedFileItem], authority: WorkspaceAuthority) -> Int {
        files.count
    }
}
