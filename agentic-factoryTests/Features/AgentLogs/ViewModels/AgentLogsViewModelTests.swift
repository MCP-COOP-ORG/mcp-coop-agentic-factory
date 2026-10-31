//
//  AgentLogsViewModelTests.swift
//  agentic-factoryTests
//  Features/AgentLogs/ViewModels
//  Модульные тесты изолированной фичи потока логов работы ИИ-агента: бейджи [MA]:/[SA-N]:, фильтрация 14 перемешанных логов по 4 статусам, реактивная локализация EN/RU и скролл-маска (SOLID / SRP)
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AgentLogsViewModel Tests", .serialized)
@MainActor
struct AgentLogsViewModelTests {

    @Test("Formats Main Agent [MA]: and Sub-Agent [SA-N]: badges and full tooltip text")
    func actorBadgeFormattingAndTooltip() {
        #expect(AgentActorTag.mainAgent.code == "MA")
        #expect(AgentActorTag.mainAgent.formattedBadge == "[MA]:")

        #expect(AgentActorTag.subAgent(index: 1).code == "SA-1")
        #expect(AgentActorTag.subAgent(index: 1).formattedBadge == "[SA-1]:")

        #expect(AgentActorTag.subAgent(index: 2).code == "SA-2")
        #expect(AgentActorTag.subAgent(index: 2).formattedBadge == "[SA-2]:")

        // Защита от некорректного индекса <= 0: нормализуется к SA-1
        #expect(AgentActorTag.subAgent(index: 0).formattedBadge == "[SA-1]:")

        let entry = AgentLogEntry(
            level: .info,
            actorTag: .subAgent(index: 1),
            message: "Indexing MCP tools"
        )
        #expect(entry.fullTooltipText == "[SA-1]: Indexing MCP tools")
    }

    @Test("Seeds 14 mixed log entries across all 4 AgentLogLevels in top-to-bottom order and filters by sort criterion")
    func defaultSeedEntriesAndCriterionFiltering() {
        let viewModel = AgentLogsViewModel()

        // На старте в режиме All отображаются все 14 перемешанных демонстрационных логов
        #expect(viewModel.isResetSelected)
        #expect(viewModel.entries.count == 14)
        #expect(viewModel.filteredEntries.count == 14)

        // Первые 4 элемента имеют перемешанный порядок: [.info, .success, .warning, .info], а 5-й — .error
        #expect(Array(viewModel.entries.prefix(5).map(\.level)) == [.info, .success, .warning, .info, .error])

        // Фильтрация по каждому критерию оставляет только записи выбранного уровня, сохраняя их исходные ID
        for level in AgentLogLevel.allCases {
            viewModel.selectCriterion(level)
            #expect(viewModel.activeCriterion == level)
            #expect(!viewModel.filteredEntries.isEmpty)
            #expect(viewModel.filteredEntries.allSatisfy { $0.level == level })
        }

        // Сброс на All возвращает полный список из 14 логов
        viewModel.resetSort()
        #expect(viewModel.isResetSelected)
        #expect(viewModel.filteredEntries.count == 14)
    }

    @Test("Reactively localizes default sample log messages in English and Russian while keeping stable UUIDs")
    func localizedDefaultSampleMessagesAndStableIDs() {
        let shared = LanguageManager.shared
        let previousLanguage = shared.currentLanguage
        defer { shared.currentLanguage = previousLanguage }

        let viewModel = AgentLogsViewModel()

        shared.currentLanguage = .english
        let englishEntries = viewModel.entries
        #expect(englishEntries.count == 14)
        #expect(englishEntries[0].message == AppStrings.agentLogsSampleInfo)
        #expect(englishEntries[1].message == AppStrings.agentLogsSampleSuccess)
        #expect(englishEntries[2].message == AppStrings.agentLogsSampleWarning)
        #expect(englishEntries[4].message == AppStrings.agentLogsSampleError)

        shared.currentLanguage = .russian
        let russianEntries = viewModel.entries
        #expect(russianEntries.count == 14)
        #expect(russianEntries[0].message == AppStrings.agentLogsSampleInfo)
        #expect(russianEntries[1].message == AppStrings.agentLogsSampleSuccess)
        #expect(russianEntries[2].message == AppStrings.agentLogsSampleWarning)
        #expect(russianEntries[4].message == AppStrings.agentLogsSampleError)
        #expect(englishEntries[0].message != russianEntries[0].message)

        // Стабильные UUID не меняются при смене языка и фильтрации, чтобы SwiftUI анимировал только добавляемые/удаляемые строки
        #expect(englishEntries.map(\.id) == russianEntries.map(\.id))
    }

    @Test("Appending new logs, ignoring empty strings, resetting to defaults, and updating scroll fade state")
    func appendEntriesAndScrollFadeManagement() {
        let viewModel = AgentLogsViewModel(initialEntries: [])
        #expect(viewModel.entries.isEmpty)

        // Пустые/пробельные строки игнорируются
        #expect(viewModel.appendEntry(level: .info, actorTag: .mainAgent, message: "   \n ") == nil)
        #expect(viewModel.entries.isEmpty)

        let added = viewModel.appendEntry(
            level: .error,
            actorTag: .subAgent(index: 3),
            message: "  Tool execution failed  "
        )
        #expect(added != nil)
        #expect(viewModel.entries.count == 1)
        #expect(viewModel.entries.first?.message == "Tool execution failed")
        #expect(viewModel.entries.first?.actorTag == .subAgent(index: 3))

        // Проверка маски скролла
        #expect(viewModel.scrollFadeState == .hidden)
        let activeFade = ScrollEdgeFadeState(showTopFade: true, showBottomFade: true)
        viewModel.updateScrollFadeState(activeFade)
        #expect(viewModel.scrollFadeState == activeFade)

        // Возврат к дефолтным демонстрационным записям сбрасывает список к 14 логам и очищает маску скролла
        viewModel.resetToDefaultEntries()
        #expect(viewModel.entries.count == 14)
        #expect(viewModel.scrollFadeState == .hidden)
    }

    @Test("Resolves semantic status colors and symbol colors for AgentLogLevel in WarmGraphiteTheme and LightTheme")
    func logLevelSemanticColorsPerTheme() {
        let darkTheme = WarmGraphiteTheme()
        let lightTheme = LightTheme()
        let viewModel = AgentLogsViewModel()

        #expect(viewModel.sortState.resetOption.symbolColor(in: darkTheme) == nil)
        #expect(AgentLogLevel.success.statusColor(in: darkTheme) == darkTheme.statusSuccess)
        #expect(AgentLogLevel.info.statusColor(in: darkTheme) == darkTheme.statusInfo)
        #expect(AgentLogLevel.warning.statusColor(in: darkTheme) == darkTheme.statusWarning)
        #expect(AgentLogLevel.error.statusColor(in: darkTheme) == darkTheme.statusError)
        #expect(AgentLogLevel.success.symbolColor(in: darkTheme) == darkTheme.statusSuccess)

        #expect(AgentLogLevel.success.statusColor(in: lightTheme) == lightTheme.statusSuccess)
        #expect(AgentLogLevel.info.statusColor(in: lightTheme) == lightTheme.statusInfo)
        #expect(AgentLogLevel.warning.statusColor(in: lightTheme) == lightTheme.statusWarning)
        #expect(AgentLogLevel.error.statusColor(in: lightTheme) == lightTheme.statusError)
        #expect(AgentLogLevel.error.symbolColor(in: lightTheme) == lightTheme.statusError)
    }
}
