//
//  AgentArtifactsViewModelTests.swift
//  agentic-factoryTests
//  Features/AgentArtifacts/ViewModels
//  Модульные тесты изолированной фичи навигации по артефактам ИИ-агента (AgentArtifacts): индустриальные иконки категорий (map, text.badge.checkmark, photo.on.rectangle, paperclip), выделение расширения файла (.ext), группировка по категориям сортировки, раскрытие по умолчанию и фильтрация (SOLID / SRP / DRY)
//

import AppKit
import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AgentArtifactsViewModel Tests", .serialized)
@MainActor
struct AgentArtifactsViewModelTests {

    @Test("Uses valid macOS SF Symbols for artifact categories (map, text.badge.checkmark, photo.on.rectangle, paperclip) and extracts file extensions")
    func artifactKindSymbolsExtensionAndTooltips() {
        #expect(AgentArtifactKind.plan.systemImage == AppSymbols.artifactPlan)
        #expect(AgentArtifactKind.plan.systemImage == "map")

        #expect(AgentArtifactKind.walkthrough.systemImage == AppSymbols.artifactWalkthrough)
        #expect(AgentArtifactKind.walkthrough.systemImage == "text.badge.checkmark")

        #expect(AgentArtifactKind.image.systemImage == AppSymbols.artifactImage)
        #expect(AgentArtifactKind.image.systemImage == "photo.on.rectangle")

        #expect(AgentArtifactKind.attachment.systemImage == AppSymbols.artifactAttachment)
        #expect(AgentArtifactKind.attachment.systemImage == "paperclip")

        for kind in AgentArtifactKind.allCases {
            #expect(NSImage(systemSymbolName: kind.systemImage, accessibilityDescription: nil) != nil)
        }

        let planArtifact = AgentArtifactItem(
            fileName: " /artifacts/implementation_plan.md ",
            kind: .plan
        )
        #expect(planArtifact.fileName == "implementation_plan.md")
        #expect(planArtifact.fileExtensionWithDot == ".md")
        #expect(planArtifact.fullTooltipText == "implementation_plan.md")

        let licenseArtifact = AgentArtifactItem(
            fileName: "LICENSE",
            kind: .attachment
        )
        #expect(licenseArtifact.fileName == "LICENSE")
        #expect(licenseArtifact.fileExtensionWithDot == nil)
        #expect(licenseArtifact.fullTooltipText == "LICENSE")
    }

    @Test("Seeds 8 default sample artifacts across all 4 categories, opens all category groups by default, and filters by category")
    func defaultSampleGroupsExpansionAndCategoryFiltering() {
        let viewModel = AgentArtifactsViewModel()

        #expect(viewModel.isResetSelected)
        #expect(viewModel.items.count == 8)
        #expect(viewModel.filteredItems.count == 8)
        #expect(viewModel.filteredGroups.count == 4)
        #expect(viewModel.filteredGroups.map(\.kind) == [.plan, .walkthrough, .image, .attachment])

        // По умолчанию все 4 категории артефактов открыты (isCategoryExpanded == true)
        for kind in AgentArtifactKind.allCases {
            #expect(viewModel.isCategoryExpanded(kind))
        }

        // Сворачивание и разворачивание категории по клику на шапку
        viewModel.toggleCategory(.plan)
        #expect(!viewModel.isCategoryExpanded(.plan))
        #expect(viewModel.isCategoryExpanded(.walkthrough))

        viewModel.toggleCategory(.plan)
        #expect(viewModel.isCategoryExpanded(.plan))

        // Фильтрация по каждому критерию в капсуле сортировки оставляет только соответствующую категорию
        for kind in AgentArtifactKind.allCases {
            viewModel.selectCriterion(kind)
            #expect(viewModel.activeCriterion == kind)
            #expect(viewModel.filteredGroups.count == 1)
            #expect(viewModel.filteredGroups.first?.kind == kind)
            #expect(viewModel.filteredItems.allSatisfy { $0.kind == kind })
        }

        // Сброс на All возвращает все 4 категории и 8 файлов
        viewModel.resetSort()
        #expect(viewModel.isResetSelected)
        #expect(viewModel.filteredGroups.count == 4)
        #expect(viewModel.filteredItems.count == 8)
    }

    @Test("Upserting artifacts, ignoring empty filenames, resolving accessibility IDs, and resetting to defaults")
    func upsertItemsAccessibilityIDsAndReset() {
        let viewModel = AgentArtifactsViewModel(initialItems: [])
        #expect(viewModel.items.isEmpty)
        #expect(viewModel.filteredGroups.isEmpty)

        // Пустое имя файла игнорируется
        #expect(viewModel.upsertItem(fileName: "   ", kind: .plan) == nil)
        #expect(viewModel.items.isEmpty)

        let created = viewModel.upsertItem(
            fileName: " /plans/system_design.md ",
            kind: .plan
        )
        #expect(created != nil)
        #expect(viewModel.items.count == 1)
        #expect(viewModel.filteredGroups.count == 1)
        #expect(viewModel.filteredGroups.first?.kind == .plan)
        #expect(viewModel.items.first?.fileName == "system_design.md")

        // Повторный upsert того же файла в той же категории обновляет запись на месте, сохраняя её UUID
        let updatedTimestamp = Date(timeIntervalSince1970: 1_750_000_000)
        let updated = viewModel.upsertItem(
            fileName: "system_design.md",
            kind: .plan,
            timestamp: updatedTimestamp
        )
        #expect(updated?.id == created?.id)
        #expect(viewModel.items.count == 1)
        #expect(viewModel.items.first?.timestamp == updatedTimestamp)

        // Проверка скролл-маски и сброса к дефолтным значениям
        viewModel.toggleCategory(.plan)
        viewModel.updateScrollFadeState(ScrollEdgeFadeState(showTopFade: true, showBottomFade: true))
        #expect(!viewModel.isCategoryExpanded(.plan))
        #expect(viewModel.scrollFadeState != .hidden)

        viewModel.resetToDefaultItems()
        #expect(viewModel.items.count == 8)
        #expect(viewModel.isCategoryExpanded(.plan))
        #expect(viewModel.scrollFadeState == .hidden)

        // Первичные демо-артефакты получают канонические Accessibility ID
        if let firstPlan = viewModel.items.first(where: { $0.kind == .plan }) {
            #expect(viewModel.rowAccessibilityID(for: firstPlan) == AppAccessibilityIDs.inspectorArtifactsRowPlan)
        }
        if let firstGroup = viewModel.filteredGroups.first {
            #expect(viewModel.groupHeaderAccessibilityID(for: firstGroup) == "inspector.artifacts.group.plan")
        }
    }
}
