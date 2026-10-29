//
//  SidebarSectionKindTests.swift
//  agentic-factoryTests
//  Features/Sidebar/Models
//  Модульные тесты модели секций сайдбара (SidebarSectionKind)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SidebarSectionKind Tests")
@MainActor
struct SidebarSectionKindTests {

    @Test("Provides expected titles, SF Symbols, and tooltips for all sidebar sections")
    func sectionProperties() {
        #expect(SidebarSectionKind.allCases.count == 2)

        #expect(SidebarSectionKind.projects.id == "projects")
        #expect(SidebarSectionKind.projects.title == AppStrings.projectsSectionTitle)
        #expect(SidebarSectionKind.projects.systemImage == AppSymbols.folder)
        #expect(SidebarSectionKind.projects.tooltip == AppStrings.projectsSectionTitle)

        #expect(SidebarSectionKind.conversations.id == "conversations")
        #expect(SidebarSectionKind.conversations.title == AppStrings.conversationsSectionTitle)
        #expect(SidebarSectionKind.conversations.systemImage == AppSymbols.conversations)
        #expect(SidebarSectionKind.conversations.tooltip == AppStrings.conversationsSectionTitle)
    }
}
