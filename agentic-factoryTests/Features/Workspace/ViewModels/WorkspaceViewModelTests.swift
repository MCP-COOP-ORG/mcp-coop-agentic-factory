//
//  WorkspaceViewModelTests.swift
//  agentic-factoryTests
//  Features/Workspace/ViewModels
//  Модульные тесты WorkspaceViewModel: заголовок проекта, горизонтальный сплит 70%/30% и вертикальный 30%/70%
//

import CoreGraphics
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceViewModel Tests", .serialized)
@MainActor
struct WorkspaceViewModelTests {

    @Test("Defaults to localized Project-1 title and supports dynamic project title override")
    func projectTitleAndDynamicOverride() {
        let languageManager = LanguageManager.shared
        let previousLanguage = languageManager.currentLanguage
        defer { languageManager.currentLanguage = previousLanguage }

        let viewModel = WorkspaceViewModel()

        languageManager.currentLanguage = .english
        #expect(viewModel.projectTitle == "Project-1")

        languageManager.currentLanguage = .russian
        #expect(viewModel.projectTitle == "Проект-1")

        viewModel.updateProjectTitle("Custom Agent Project")
        #expect(viewModel.projectTitle == "Custom Agent Project")

        viewModel.updateProjectTitle("   ")
        #expect(viewModel.projectTitle == "Проект-1")
    }

    @Test("Computes 70% / 30% horizontal split on wide widths and enforces 200pt minimum pipeline width on narrow widths")
    func columnWidthProportionsAndMinClamp() {
        let viewModel = WorkspaceViewModel()
        let dimensions = ThemeDimensions.standard

        // При широком окне (totalWidth = 1024, usableWidth = 1000): 70% = 700pt, 30% = 300pt
        let wideTotalWidth: CGFloat = 1000 + dimensions.detailColumnSpacing
        let wideWidths = viewModel.columnWidths(forTotalWidth: wideTotalWidth, dimensions: dimensions)
        #expect(wideWidths.workspaceWidth == 700)
        #expect(wideWidths.pipelineWidth == 300)

        // При узком окне (usableWidth = 500 -> 30% = 150pt < 200pt): пайплайн удерживает minWidth = 200pt, воркспейс = 300pt
        let narrowTotalWidth: CGFloat = 500 + dimensions.detailColumnSpacing
        let narrowWidths = viewModel.columnWidths(forTotalWidth: narrowTotalWidth, dimensions: dimensions)
        #expect(narrowWidths.pipelineWidth == dimensions.detailPipelineMinWidth)
        #expect(narrowWidths.workspaceWidth == 300)
    }

    @Test("Computes 30% / 70% vertical split inside Workspace and enforces 220pt top / 300pt bottom minimum heights")
    func sectionHeightProportionsAndMinClamp() {
        let viewModel = WorkspaceViewModel()
        let dimensions = ThemeDimensions.standard

        // При высокой колонке (usableHeight = 1000): верх 30% = 300pt, низ 70% = 700pt
        let tallAvailableHeight: CGFloat = 1000 + dimensions.dividerThickness
        let tallHeights = viewModel.sectionHeights(forAvailableHeight: tallAvailableHeight, dimensions: dimensions)
        #expect(tallHeights.topHeight == 300)
        #expect(tallHeights.bottomHeight == 700)

        // При средней высоте (usableHeight = 600 -> 30% = 180pt < 220pt): верх удерживает minHeight = 220pt, низ = 380pt
        let mediumAvailableHeight: CGFloat = 600 + dimensions.dividerThickness
        let mediumHeights = viewModel.sectionHeights(forAvailableHeight: mediumAvailableHeight, dimensions: dimensions)
        #expect(mediumHeights.topHeight == dimensions.workspaceTopMinHeight)
        #expect(mediumHeights.bottomHeight == 380)

        // При минимальной высоте (usableHeight = 450 < 220 + 300): верх = 220pt, низ = 300pt
        let compactAvailableHeight: CGFloat = 450 + dimensions.dividerThickness
        let compactHeights = viewModel.sectionHeights(forAvailableHeight: compactAvailableHeight, dimensions: dimensions)
        #expect(compactHeights.topHeight == dimensions.workspaceTopMinHeight)
        #expect(compactHeights.bottomHeight == dimensions.workspaceBottomMinHeight)
    }
}
