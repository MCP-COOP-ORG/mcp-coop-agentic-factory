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
    private static let expectedSampleCount = AgentLogSampleCatalog.blueprints.count
    private static let sampleLeadingPrefixCount = 5
    private static let sampleErrorEntryIndex = 4
    private static let subAgentIndex1 = 1
    private static let subAgentIndex2 = 2
    private static let subAgentIndex3 = 3
    private static let invalidSubAgentIndex = 0
    private static let sampleTooltipMessage = "Indexing MCP tools"
    private static let expectedTooltipText = "[SA-1]: Indexing MCP tools"
    private static let whitespaceOnlyMessage = "   \n "
    private static let firstLogMessage = "First log entry"
    private static let secondNewestRawMessage = "  Second newest log entry  "
    private static let secondNewestTrimmedMessage = "Second newest log entry"
    private static let oldestRecordMessage = "Oldest session start"
    private static let middleRecordMessage = "Middle fallback warning"
    private static let newestRecordMessage = "Newest response completed"

    @Test("Formats Main Agent [MA]: and Sub-Agent [SA-N]: badges and full tooltip text")
    func actorBadgeFormattingAndTooltip() {
        #expect(AgentActorTag.mainAgent.code == AgentActorTag.mainAgentCode)
        #expect(AgentActorTag.mainAgent.formattedBadge == "[MA]:")

        #expect(AgentActorTag.subAgent(index: Self.subAgentIndex1).code == "SA-1")
        #expect(AgentActorTag.subAgent(index: Self.subAgentIndex1).formattedBadge == "[SA-1]:")

        #expect(AgentActorTag.subAgent(index: Self.subAgentIndex2).code == "SA-2")
        #expect(AgentActorTag.subAgent(index: Self.subAgentIndex2).formattedBadge == "[SA-2]:")

        // Защита от некорректного индекса <= 0: нормализуется к SA-1
        #expect(AgentActorTag.subAgent(index: Self.invalidSubAgentIndex).formattedBadge == "[SA-1]:")

        let entry = AgentLogEntry(
            level: .info,
            actorTag: .subAgent(index: Self.subAgentIndex1),
            message: Self.sampleTooltipMessage
        )
        #expect(entry.fullTooltipText == Self.expectedTooltipText)
    }

    @Test("Starts empty by default in runtime (no hardcoded sample logs) and filters explicit entries by sort criterion (AC-4)")
    func defaultEmptyEntriesAndCriterionFiltering() {
        let emptyViewModel = AgentLogsViewModel()
        #expect(emptyViewModel.isResetSelected)
        #expect(emptyViewModel.entries.isEmpty)
        #expect(emptyViewModel.filteredEntries.isEmpty)

        let viewModel = AgentLogsViewModel(initialEntries: AgentLogsViewModel.defaultSampleEntries())

        // При передаче эксплицитного набора в режиме All отображаются все 14 записей
        #expect(viewModel.isResetSelected)
        #expect(viewModel.entries.count == Self.expectedSampleCount)
        #expect(viewModel.filteredEntries.count == Self.expectedSampleCount)

        // Первые 4 элемента имеют перемешанный порядок: [.info, .success, .warning, .info], а 5-й — .error
        #expect(Array(viewModel.entries.prefix(Self.sampleLeadingPrefixCount).map(\.level)) == [.info, .success, .warning, .info, .error])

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
        #expect(viewModel.filteredEntries.count == Self.expectedSampleCount)
    }

    @Test("Reactively localizes sample log messages in English and Russian while keeping stable UUIDs")
    func localizedDefaultSampleMessagesAndStableIDs() {
        let shared = LanguageManager.shared
        let previousLanguage = shared.currentLanguage
        defer { shared.currentLanguage = previousLanguage }

        shared.currentLanguage = .english
        let englishEntries = AgentLogsViewModel.defaultSampleEntries()
        #expect(englishEntries.count == Self.expectedSampleCount)
        #expect(englishEntries[0].message == AppStrings.agentLogsSampleInfo)
        #expect(englishEntries[1].message == AppStrings.agentLogsSampleSuccess)
        #expect(englishEntries[2].message == AppStrings.agentLogsSampleWarning)
        #expect(englishEntries[Self.sampleErrorEntryIndex].message == AppStrings.agentLogsSampleError)

        shared.currentLanguage = .russian
        let russianEntries = AgentLogsViewModel.defaultSampleEntries()
        #expect(russianEntries.count == Self.expectedSampleCount)
        #expect(russianEntries[0].message == AppStrings.agentLogsSampleInfo)
        #expect(russianEntries[1].message == AppStrings.agentLogsSampleSuccess)
        #expect(russianEntries[2].message == AppStrings.agentLogsSampleWarning)
        #expect(russianEntries[Self.sampleErrorEntryIndex].message == AppStrings.agentLogsSampleError)
        #expect(englishEntries[0].message != russianEntries[0].message)

        // Стабильные UUID не меняются при смене языка и фильтрации, чтобы SwiftUI анимировал только добавляемые/удаляемые строки
        #expect(englishEntries.map(\.id) == russianEntries.map(\.id))
    }

    @Test("Appending new logs inserts at index 0 (Newest-First), replaceWithRuntimeRecords reverses chronological JSONL logs, and reset clears list (AC-4)")
    func appendEntriesNewestFirstAndRuntimeRecordsReplay() {
        let viewModel = AgentLogsViewModel()
        #expect(viewModel.entries.isEmpty)

        // Пустые/пробельные строки игнорируются
        #expect(viewModel.appendEntry(level: .info, actorTag: .mainAgent, message: Self.whitespaceOnlyMessage) == nil)
        #expect(viewModel.entries.isEmpty)

        let first = viewModel.appendEntry(
            level: .info,
            actorTag: .mainAgent,
            message: Self.firstLogMessage
        )
        let second = viewModel.appendEntry(
            level: .error,
            actorTag: .subAgent(index: Self.subAgentIndex3),
            message: Self.secondNewestRawMessage
        )
        #expect(first != nil)
        #expect(second != nil)
        #expect(viewModel.entries.count == 2)
        // Самая свежая запись всегда на самом верху (index 0)
        #expect(viewModel.entries[0].message == Self.secondNewestTrimmedMessage)
        #expect(viewModel.entries[0].actorTag == .subAgent(index: Self.subAgentIndex3))
        #expect(viewModel.entries[1].message == Self.firstLogMessage)

        // Реплей хронологических записей из JSONL разворачивает их (свежие наверху)
        let chronologicalRecords = [
            AgentRuntimeLogRecord(level: .info, actorTag: .mainAgent, message: Self.oldestRecordMessage),
            AgentRuntimeLogRecord(level: .warning, actorTag: .mainAgent, message: Self.middleRecordMessage),
            AgentRuntimeLogRecord(level: .success, actorTag: .mainAgent, message: Self.newestRecordMessage)
        ]
        viewModel.replaceWithRuntimeRecords(chronologicalRecords)
        #expect(viewModel.entries.map(\.message) == [
            Self.newestRecordMessage,
            Self.middleRecordMessage,
            Self.oldestRecordMessage
        ])

        // Проверка маски скролла
        #expect(viewModel.scrollFadeState == .hidden)
        let activeFade = ScrollEdgeFadeState(showTopFade: true, showBottomFade: true)
        viewModel.updateScrollFadeState(activeFade)
        #expect(viewModel.scrollFadeState == activeFade)

        // Сброс очищает список логов к пустому дефолтному состоянию и сбрасывает маску скролла
        viewModel.resetToDefaultEntries()
        #expect(viewModel.entries.isEmpty)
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
