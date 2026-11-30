// ABOUTME: DesignSystemTests/ChatDesignPrimitivesTests.swift
// ROLE: Тесты локализованного форматтера времени DSRelativeTimeFormatter и новых ключей локализации чата.
// BOUNDARIES: Проверяет только DesignSystem без UI-рендера и файлового ввода-вывода.
// CONTEXT: Покрывает EN/RU паритет форматирования времени, длительностей и строк групповой ленты.

@testable import DesignSystem
import Domain
import Foundation
import Testing

@MainActor
@Suite("Chat Design Primitives & Relative Time Formatting")
struct ChatDesignPrimitivesTests {
    @Test
    func `DSRelativeTimeFormatter formats just now, minutes, and hours in EN and RU`() {
        let now = Date(timeIntervalSince1970: 1_700_010_000)
        let enManager = LanguageManager(defaultLanguage: .english)
        let ruManager = LanguageManager(defaultLanguage: .russian)

        let justNowDate = now.addingTimeInterval(-15)
        #expect(DSRelativeTimeFormatter
            .relativeTime(from: justNowDate, relativeTo: now, manager: enManager) == "Just now")
        #expect(DSRelativeTimeFormatter
            .relativeTime(from: justNowDate, relativeTo: now, manager: ruManager) == "Только что")

        let fiveMinAgo = now.addingTimeInterval(-300)
        #expect(DSRelativeTimeFormatter.relativeTime(from: fiveMinAgo, relativeTo: now, manager: enManager) == "5m ago")
        #expect(DSRelativeTimeFormatter
            .relativeTime(from: fiveMinAgo, relativeTo: now, manager: ruManager) == "5 мин назад")

        let twoHoursAgo = now.addingTimeInterval(-7200)
        #expect(DSRelativeTimeFormatter
            .relativeTime(from: twoHoursAgo, relativeTo: now, manager: enManager) == "2h ago")
        #expect(DSRelativeTimeFormatter
            .relativeTime(from: twoHoursAgo, relativeTo: now, manager: ruManager) == "2 ч назад")
    }

    @Test
    func `DSRelativeTimeFormatter formats durations across ms, seconds, and minutes`() {
        #expect(DSRelativeTimeFormatter.duration(milliseconds: 420) == "420ms")
        #expect(DSRelativeTimeFormatter.duration(milliseconds: 3200) == "3.2s")
        #expect(DSRelativeTimeFormatter.duration(milliseconds: 72000) == "1m 12s")
    }

    @Test
    func `AppStrings.Chat returns non-empty EN/RU strings for operations summary and outcomes`() {
        let enManager = LanguageManager(defaultLanguage: .english)
        let ruManager = LanguageManager(defaultLanguage: .russian)

        #expect(AppStrings.Chat
            .operationsSummary(count: 3, duration: "1.4s", manager: enManager) == "3 operations · 1.4s")
        #expect(AppStrings.Chat.operationsSummary(count: 3, duration: "1.4s", manager: ruManager) == "3 опер. · 1.4s")
        #expect(!AppStrings.Chat.outcomePlanConfirmed(manager: enManager).isEmpty)
        #expect(!AppStrings.Chat.outcomePlanConfirmed(manager: ruManager).isEmpty)
    }

    @Test
    func `DSMarkdownBlockCache evicts least-recently-used entries beyond cap and caches highlighted prompts`() {
        let cache = DSMarkdownBlockCache(maxEntries: 2)
        _ = cache.blocks(for: "# Alpha")
        _ = cache.blocks(for: "# Beta")
        _ = cache.blocks(for: "# Alpha")
        _ = cache.blocks(for: "# Gamma")

        #expect(cache.hasCachedBlocks(for: "# Alpha"))
        #expect(!cache.hasCachedBlocks(for: "# Beta"))
        #expect(cache.hasCachedBlocks(for: "# Gamma"))

        let messageID = UUID()
        let firstHighlight = cache.highlightedPrompt(
            messageID: messageID,
            text: "Inspect @src/App.swift",
            mentionTokens: ["@src/App.swift"],
            theme: .light
        )
        let secondHighlight = cache.highlightedPrompt(
            messageID: messageID,
            text: "Inspect @src/App.swift",
            mentionTokens: ["@src/App.swift"],
            theme: .light
        )
        #expect(firstHighlight == secondHighlight)
    }
}
