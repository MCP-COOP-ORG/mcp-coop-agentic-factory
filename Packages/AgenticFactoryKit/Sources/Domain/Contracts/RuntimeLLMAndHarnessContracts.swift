// ABOUTME: Domain/Contracts/RuntimeLLMAndHarnessContracts.swift
// ROLE: Контракты сканера харнесса, Keychain API-ключей, потоковых LLM-клиентов и System One Decisions API.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, реализация процессов POSIX и обращение к AppStrings.
// CONTEXT: Выделенная группа контрактов LLM и харнесса из RuntimeContracts (ISP).

package import Foundation

/// Контракт обнаружения и парсинга глобального и локального харнеса.
package protocol WorkspaceHarnessScanning: Sendable {
    func scanHarness(
        workspaceAuthority: WorkspaceAuthority?,
        homeDirectoryURL: URL
    ) -> HarnessCatalogSnapshot
}

/// Контракт безопасного хранения API-ключей в Keychain.
package protocol LLMKeychainStoring: Sendable {
    func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws
    func loadAPIKey(forModelID modelID: UUID) throws -> String?
    func deleteAPIKey(forModelID modelID: UUID) throws
}

/// Контракт клиента потокового вывода ответов LLM.
package protocol LLMStreamingClientProtocol: Sendable {
    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error>
    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error>
}

package extension LLMStreamingClientProtocol {
    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let baseStream = streamChat(request: request)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await chunk in baseStream {
                        continuation.yield(.textDelta(chunk))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }
}

/// Контракт негенеративного клиента System One Decisions API.
package protocol LLMDecisionsClientProtocol: Sendable {
    func evaluateDecisions(request: LLMDecisionsRequest) async throws -> LLMDecisionsResponse
}
