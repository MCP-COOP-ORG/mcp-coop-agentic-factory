//
//  SidebarViewModelTests.swift
//  agentic-factoryTests
//  Features/Sidebar/ViewModels
//  Модульные тесты стейт-машины боковой панели (SidebarViewModel)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SidebarViewModel State Machine Tests")
@MainActor
struct SidebarViewModelTests {

    @Test("Toggles sidebar mode between expanded (300pt) and compact mini-rail (52pt)")
    func toggleSidebarMode() {
        let vm = SidebarViewModel()
        #expect(vm.mode == .expanded)

        vm.focusSearch()
        #expect(vm.isSearchFocused == true)

        // При сворачивании в узкую полоску фокус поиска автоматически снимается
        vm.toggleSidebarMode()
        #expect(vm.mode == .compact)
        #expect(vm.isSearchFocused == false)

        vm.toggleSidebarMode()
        #expect(vm.mode == .expanded)
    }

    @Test("Toggles sidebar placement between leading (left) and trailing (right)")
    func toggleSidebarPlacement() {
        let vm = SidebarViewModel()
        #expect(vm.placement == .leading)

        vm.toggleSidebarPlacement()
        #expect(vm.placement == .trailing)

        vm.toggleSidebarPlacement()
        #expect(vm.placement == .leading)
    }

    @Test("Focusing search from compact mode automatically expands sidebar and clears/unfocuses cleanly")
    func focusAndClearSearch() {
        let vm = SidebarViewModel()
        vm.mode = .compact

        vm.focusSearch()
        #expect(vm.mode == .expanded)
        #expect(vm.isSearchFocused == true)

        vm.searchQuery = "agent"
        vm.clearSearchQuery()
        #expect(vm.searchQuery.isEmpty)

        vm.unfocusSearch()
        #expect(vm.isSearchFocused == false)
    }

    @Test("Clicking section icon in compact mode expands sidebar and target section")
    func expandAndShowSection() {
        let vm = SidebarViewModel()
        vm.mode = .compact
        vm.isProjectsExpanded = false
        vm.isConversationsExpanded = false

        vm.expandAndShowSection(.projects)
        #expect(vm.mode == .expanded)
        #expect(vm.isProjectsExpanded == true)

        vm.mode = .compact
        vm.expandAndShowSection(.conversations)
        #expect(vm.mode == .expanded)
        #expect(vm.isConversationsExpanded == true)
    }

    @Test("Action hooks automatically unfocus active search")
    func actionHooksUnfocusSearch() {
        let vm = SidebarViewModel()

        vm.focusSearch()
        #expect(vm.isSearchFocused == true)
        vm.createNewConversation()
        #expect(vm.isSearchFocused == false)

        vm.focusSearch()
        vm.createNewProject()
        #expect(vm.isSearchFocused == false)

        vm.focusSearch()
        vm.toggleProjectFilter()
        #expect(vm.isSearchFocused == false)
    }
}
