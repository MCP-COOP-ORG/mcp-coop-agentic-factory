//
//  UITestSlashMockRuntimeSupport.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/SlashCommands
//  Детерминированный офлайн DI-шов поддержки XCUITest для проверки режимов Slash-команд (/grill-me и Sticky Read-Only) без живой сети и системной связки ключей macOS (Clean Architecture / DIP / Swift 6 Sendable / Zero Magic)
//

import Foundation
import Synchronization

// MARK: - Канонические константы офлайн UI-Test мока Slash-команд (Zero Magic Strings)

/// Единый реестр идентификаторов и фикстур детерминированного UI-тестового сценария Slash-команд.
nonisolated public enum UITestSlashMockTokens: Sendable {
    public static let mockModelUUIDString = "00000000-0000-4000-8000-0000000051A5"
    public static let mockModelTitle = "UI Test Mock Model"
    public static let mockModelProvider = "OpenRouter"
    public static let mockModelIdentifier = "mcp-coop/uitest-slash-mock"
    public static let mockAPIKey = "uitest-ephemeral-api-key"

    public static let grillInitialExplanation = "Read-Only architecture inspection completed. Select the preferred popover mounting strategy:"
    public static let grillQuestionPrompt = "Where should the floating slash command popover be mounted?"
    public static let grillOptionRecommendedID = "opt_zstack_overlay"
    public static let grillOptionRecommendedTitle = "Mount ZStack Floating Overlay"
    public static let grillOptionRecommendedDescription = "Keeps NSTextView focus intact and floats strictly above the composer card."
    public static let grillOptionAlternativeID = "opt_appkit_panel"
    public static let grillOptionAlternativeTitle = "Use Detached AppKit NSPanel"
    public static let grillOptionAlternativeDescription = "Requires manual window frame synchronization across split resizes."
    public static let grillFollowUpAlignmentSummary = "Architecture aligned on Mount ZStack Floating Overlay. Ready to proceed."
    public static let defaultMockEchoResponse = "Mock runtime response completed."
}

// MARK: - Эфемерное хранилище ключей в памяти для UI-тестов (Zero macOS Keychain Prompts)

/// Потокобезопасная in-memory реализация `LLMKeychainStoring` для изолированных прогонов `XCUITest`.
nonisolated public final class UITestInMemoryLLMKeychainStore: LLMKeychainStoring, Sendable {
    private let keysByModelID: Mutex<[UUID: String]>

    public init(initialKeys: [UUID: String] = [:]) {
        self.keysByModelID = Mutex(initialKeys)
    }

    public func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        keysByModelID.withLock { $0[modelID] = apiKey }
    }

    public func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        keysByModelID.withLock { $0[modelID] }
    }

    public func deleteAPIKey(forModelID modelID: UUID) throws {
        _ = keysByModelID.withLock { $0.removeValue(forKey: modelID) }
    }
}

// MARK: - Детерминированный потоковый клиент LLM для XCUITest

/// Офлайн реализация `LLMStreamingClientProtocol`, мгновенно возвращающая валидный `<grill_me_question>` конверт на первый ход `/grill-me`
/// и подтверждение согласования на следующий ход после клика по карточке варианта.
nonisolated public struct UITestSlashMockLLMStreamingClient: LLMStreamingClientProtocol, Sendable {
    public init() {}

    public func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let responseBody = Self.resolveDeterministicResponse(for: request)
        return AsyncThrowingStream { continuation in
            continuation.yield(responseBody)
            continuation.finish()
        }
    }

    private static func resolveDeterministicResponse(for request: LLMChatRequest) -> String {
        let hasPriorAssistantTurn = request.messages.contains { $0.role == .agent }
        let lastUserText = request.messages.last(where: { $0.role == .user })?.content ?? ""
        let grillMarker = "name=\"\(BuiltInSlashCommandKind.grillMe.rawValue)\""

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
            let jsonText = (try? encoder.encode(payload)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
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

// MARK: - Фабрика предзаполнения каталога моделей для чистого UI-Test профиля

/// Собирает изолированную конфигурацию модели и in-memory ключей при запуске приложения с `MCP_COOP_TEST_SLASH_MOCK_MODE=1`.
nonisolated public enum UITestSlashMockBootstrap: Sendable {
    public static var mockModelID: UUID {
        UUID(uuidString: UITestSlashMockTokens.mockModelUUIDString) ?? UUID()
    }

    public static func makePreseededKeychainStore() -> UITestInMemoryLLMKeychainStore {
        UITestInMemoryLLMKeychainStore(initialKeys: [
            mockModelID: UITestSlashMockTokens.mockAPIKey
        ])
    }

    public static func makeMockModelCatalogConfiguration() -> LLMModelCatalogConfiguration {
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
