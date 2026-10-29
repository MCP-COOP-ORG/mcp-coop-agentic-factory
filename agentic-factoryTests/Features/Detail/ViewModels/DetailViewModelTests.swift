//
//  DetailViewModelTests.swift
//  agentic-factoryTests
//  Features/Detail/ViewModels
//  Модульные тесты DetailViewModel: динамический заголовок проекта и пропорции 70%/30% (min 200pt)
//

import CoreGraphics
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("DetailViewModel Tests", .serialized)
@MainActor
struct DetailViewModelTests {

    @Test("Defaults to localized Project-1 title and supports dynamic project title override")
    func projectTitleAndDynamicOverride() {
        let languageManager = LanguageManager.shared
        let previousLanguage = languageManager.currentLanguage
        defer { languageManager.currentLanguage = previousLanguage }

        let viewModel = DetailViewModel()

        languageManager.currentLanguage = .english
        #expect(viewModel.projectTitle == "Project-1")

        languageManager.currentLanguage = .russian
        #expect(viewModel.projectTitle == "Проект-1")

        viewModel.updateProjectTitle("Custom Agent Project")
        #expect(viewModel.projectTitle == "Custom Agent Project")

        viewModel.updateProjectTitle("   ")
        #expect(viewModel.projectTitle == "Проект-1")
    }

    @Test("Computes 70% / 30% split on wide widths and enforces 200pt minimum pipeline width on narrow widths")
    func columnWidthProportionsAndMinClamp() {
        let viewModel = DetailViewModel()
        let dimensions = ThemeDimensions.standard

        // При широком окне (например, totalWidth = 1024, usableWidth = 1000): 70% = 700pt, 30% = 300pt
        let wideTotalWidth: CGFloat = 1000 + dimensions.detailColumnSpacing
        let wideWidths = viewModel.columnWidths(forTotalWidth: wideTotalWidth, dimensions: dimensions)
        #expect(wideWidths.projectWidth == 700)
        #expect(wideWidths.pipelineWidth == 300)

        // При узком окне (usableWidth = 500 -> 30% = 150pt < 200pt): пайплайн удерживает minWidth = 200pt, проект = 300pt
        let narrowTotalWidth: CGFloat = 500 + dimensions.detailColumnSpacing
        let narrowWidths = viewModel.columnWidths(forTotalWidth: narrowTotalWidth, dimensions: dimensions)
        #expect(narrowWidths.pipelineWidth == dimensions.detailPipelineMinWidth)
        #expect(narrowWidths.projectWidth == 300)
    }
}
