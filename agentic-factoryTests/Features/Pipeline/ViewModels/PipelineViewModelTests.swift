//
//  PipelineViewModelTests.swift
//  agentic-factoryTests
//  Features/Pipeline/ViewModels
//  Модульные тесты PipelineViewModel: локализованный постоянный заголовок колонки пайплайна
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("PipelineViewModel Tests", .serialized)
@MainActor
struct PipelineViewModelTests {

    @Test("Provides localized persistent Pipeline title in English and Russian")
    func localizedTitle() {
        let languageManager = LanguageManager.shared
        let previousLanguage = languageManager.currentLanguage
        defer { languageManager.currentLanguage = previousLanguage }

        let viewModel = PipelineViewModel()

        languageManager.currentLanguage = .english
        #expect(viewModel.title == "Pipeline")

        languageManager.currentLanguage = .russian
        #expect(viewModel.title == "Пайплайн")
    }
}
