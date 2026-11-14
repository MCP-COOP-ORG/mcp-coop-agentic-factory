// ABOUTME: EngineRuntime/Harness/SlashCommands/UITestSlashMockRuntimeSupport.swift
// ROLE: Детерминированный офлайн DI-шов поддержки UI-тестов для режимов `/grill-me` и `Sticky Read-Only` без сети и Keychain.
// BOUNDARIES: Без обращений к системному Keychain macOS, без живых сетевых сокетов и без зависимостей от UI.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (§4 Слайс 2.6b)

import CommonFoundation
package import Domain
package import Foundation

/// Реестр идентификаторов и фикстур детерминированного UI-тестового сценария Slash-команд.
package enum UITestSlashMockTokens: Sendable {
    package static let mockModelUUIDString = "00000000-0000-4000-8000-0000000051A5"
    package static let mockModelTitle = "UI Test Mock Model"
    package static let mockModelProvider = "OpenRouter"
    package static let mockModelIdentifier = "mcp-coop/uitest-slash-mock"
    package static let mockAPIKey = "uitest-ephemeral-api-key"

    package static let grillInitialExplanation =
        "Read-Only architecture inspection completed. Select the preferred popover mounting strategy:"
    package static let grillQuestionPrompt =
        "Where should the floating slash command popover be mounted?"
    package static let grillOptionRecommendedID = "opt_zstack_overlay"
    package static let grillOptionRecommendedTitle = "Mount ZStack Floating Overlay"
    package static let grillOptionRecommendedDescription =
        "Keeps NSTextView focus intact and floats strictly above the composer card."
    package static let grillOptionAlternativeID = "opt_appkit_panel"
    package static let grillOptionAlternativeTitle = "Use Detached AppKit NSPanel"
    package static let grillOptionAlternativeDescription =
        "Requires manual window frame synchronization across split resizes."
    package static let grillFollowUpAlignmentSummary =
        "Architecture aligned on Mount ZStack Floating Overlay. Ready to proceed."
    package static let defaultMockEchoResponse = "Mock runtime response completed."
    package static let directiveNameAttributePrefix = "name=\""
    package static let directiveNameAttributeSuffix = "\""
}

/// Потокобезопасная in-memory реализация `LLMKeychainStoring` для изолированных тестовых прогонов.
package final class UITestInMemoryLLMKeychainStore: LLMKeychainStoring, Sendable {
    private let keysByModelID: MutexBox<[UUID: String]>

    package init(initialKeys: [UUID: String] = [:]) {
        self.keysByModelID = MutexBox(initialKeys)
    }

    package func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        keysByModelID.withLock { $0[modelID] = apiKey }
    }

    package func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        keysByModelID.read { $0[modelID] }
    }

    package func deleteAPIKey(forModelID modelID: UUID) throws {
        _ = keysByModelID.withLock { $0.removeValue(forKey: modelID) }
    }
}

/// Офлайн реализация `LLMStreamingClientProtocol`, возвращающая валидный `<grill_me_question>` на первый ход `/grill-me`.
package struct UITestSlashMockLLMStreamingClient: LLMStreamingClientProtocol, Sendable {
    package init() {}

    package func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let responseBody = Self.resolveDeterministicResponse(for: request)
        return AsyncThrowingStream { continuation in
            continuation.yield(responseBody)
            continuation.finish()
        }
    }

    private static func resolveDeterministicResponse(for request: LLMChatRequest) -> String {
        let hasPriorAssistantTurn = request.messages.contains { $0.role == .agent }
        let lastUserText = request.messages.last(where: { $0.role == .user })?.content ?? ""
        let grillMarker =
            "\(UITestSlashMockTokens.directiveNameAttributePrefix)\(BuiltInSlashCommandKind.grillMe.rawValue)\(UITestSlashMockTokens.directiveNameAttributeSuffix)"

        if !hasPriorAssistantTurn, lastUserText.contains(grillMarker) {
            let payload = InteractiveGrillQuestionPayload(
                question: UITestSlashMockTokens.grillQuestionPrompt,
                options: [
                    InteractiveGrillOption(
                        id: UITestSlashMockTokens.grillOptionRecommendedID,
                        title: UITestSlashMockTokens.grillOptionRecommendedTitle,
                        description: UITestSlashMockTokens.grillOptionRecommendedDescription,
                        isRecommended: true
                    ),
                    InteractiveGrillOption(
                        id: UITestSlashMockTokens.grillOptionAlternativeID,
                        title: UITestSlashMockTokens.grillOptionAlternativeTitle,
                        description: UITestSlashMockTokens.grillOptionAlternativeDescription,
                        isRecommended: false
                    )
                ]
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let jsonText = (try? encoder.encode(payload))
                .flatMap { String(data: $0, encoding: .utf8) }
                ?? AgentToolTokens.emptyJSONObject
            return """
            \(UITestSlashMockTokens.grillInitialExplanation)

            \(SlashCommandTokens.grillQuestionOpenTag)
            \(jsonText)
            \(SlashCommandTokens.grillQuestionCloseTag)
            """
        }

        if hasPriorAssistantTurn, lastUserText.contains(grillMarker) {
            return UITestSlashMockTokens.grillFollowUpAlignmentSummary
        }

        return UITestSlashMockTokens.defaultMockEchoResponse
    }
}

/// Фабрика предзаполнения каталога моделей и ключей для чистого тестового профиля.
package enum UITestSlashMockBootstrap: Sendable {
    package static var mockModelID: UUID {
        UUID(uuidString: UITestSlashMockTokens.mockModelUUIDString) ?? UUID()
    }

    package static func makePreseededKeychainStore() -> UITestInMemoryLLMKeychainStore {
        UITestInMemoryLLMKeychainStore(initialKeys: [
            mockModelID: UITestSlashMockTokens.mockAPIKey
        ])
    }

    package static func makeMockModelCatalogConfiguration() -> LLMModelCatalogConfiguration {
        let descriptor = LLMModelDescriptor(
            id: mockModelID,
            title: UITestSlashMockTokens.mockModelTitle,
            provider: UITestSlashMockTokens.mockModelProvider,
            modelIdentifier: UITestSlashMockTokens.mockModelIdentifier,
            recommendedTag: .thinking,
            isDefault: true
        )
        return LLMModelCatalogConfiguration(models: [descriptor])
    }
}
