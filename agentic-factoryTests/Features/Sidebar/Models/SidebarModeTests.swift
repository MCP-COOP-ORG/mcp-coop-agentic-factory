//
//  SidebarModeTests.swift
//  agentic-factoryTests
//  Features/Sidebar/Models
//  Модульные тесты доменных моделей режима и стороны размещения сайдбара (SidebarMode / SidebarPlacement)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SidebarMode & SidebarPlacement Tests")
@MainActor
struct SidebarModeTests {

    @Test("SidebarMode toggles between expanded and compact and resolves tooltips")
    func sidebarModeToggleAndTooltips() {
        var mode: SidebarMode = .expanded
        #expect(mode.isCompact == false)
        #expect(mode.toggleTooltip == AppStrings.collapseSidebarTooltip)

        mode.toggle()
        #expect(mode == .compact)
        #expect(mode.isCompact == true)
        #expect(mode.toggleTooltip == AppStrings.expandSidebarTooltip)

        mode.toggle()
        #expect(mode == .expanded)
    }

    @Test("SidebarPlacement toggles between leading and trailing and resolves toolbar symbols/tooltips")
    func sidebarPlacementToggleAndSymbols() {
        var placement: SidebarPlacement = .leading
        #expect(placement.isTrailing == false)
        #expect(placement.toggleSidebarSymbol == AppSymbols.sidebarLeading)
        #expect(placement.moveSidebarSymbol == AppSymbols.moveSidebarToTrailing)
        #expect(placement.moveSidebarTooltip == AppStrings.moveSidebarToRightTooltip)

        placement.toggle()
        #expect(placement == .trailing)
        #expect(placement.isTrailing == true)
        #expect(placement.toggleSidebarSymbol == AppSymbols.sidebarTrailing)
        #expect(placement.moveSidebarSymbol == AppSymbols.moveSidebarToLeading)
        #expect(placement.moveSidebarTooltip == AppStrings.moveSidebarToLeftTooltip)

        placement.toggle()
        #expect(placement == .leading)
    }
}
