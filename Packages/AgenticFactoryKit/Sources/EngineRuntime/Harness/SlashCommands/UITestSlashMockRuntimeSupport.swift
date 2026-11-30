// ABOUTME: EngineRuntime/Harness/SlashCommands/UITestSlashMockRuntimeSupport.swift
// ROLE: Детерминированный офлайн DI-шов поддержки UI-тестов для режимов /grill-me и Sticky Read-Only без сети и Keychain.
// BOUNDARIES: Nonisolated-утилита; запрещены обращения к системному Keychain macOS, живые сетевые сокеты и зависимости от SwiftUI.
// CONTEXT: Подключается в AppComposition при запуске под UI-тестами для воспроизводимой проверки сценариев slash-команд.

package import Domain
package import Foundation
import CommonFoundation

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
