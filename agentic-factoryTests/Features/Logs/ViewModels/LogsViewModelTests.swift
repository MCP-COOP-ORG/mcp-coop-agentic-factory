//
//  LogsViewModelTests.swift
//  agentic-factoryTests
//  Features/Logs/ViewModels
//  Модульные тесты LogsViewModel (независимая фича «Логи»)
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("LogsViewModel Tests", .serialized)
@MainActor
struct LogsViewModelTests {

    @Test("Resolves localized Logs title in English and Russian")
    func localizedLogsTitle() {
        let languageManager = LanguageManager.shared
        let previousLanguage = languageManager.currentLanguage
        defer { languageManager.currentLanguage = previousLanguage }

        let viewModel = LogsViewModel()

        languageManager.currentLanguage = .english
        #expect(viewModel.title == "Logs")

        languageManager.currentLanguage = .russian
        #expect(viewModel.title == "Логи")
    }
}
