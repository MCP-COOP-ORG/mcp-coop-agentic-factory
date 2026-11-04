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
    private static let rawPlanPathInput = " /artifacts/implementation_plan.md "
    private static let expectedPlanFileName = "implementation_plan.md"
    private static let expectedMarkdownExtension = ".md"
    private static let licenseFileName = "LICENSE"
    private static let whitespaceOnlyFileName = "   "
    private static let rawSystemDesignInput = " /plans/system_design.md "
    private static let systemDesignFileName = "system_design.md"
    private static let systemDesignPathV1 = "/tmp/system_design.md"
    private static let systemDesignPathV2 = "/tmp/system_design_v2.md"
    private static let initialArtifactBytes = 128
    private static let updatedArtifactBytes = 256
    private static let refreshedArtifactBytes = 512
    private static let updatedArtifactEpoch: TimeInterval = 1_750_000_000
    private static let expectedSampleArtifactCount = 8
    private static let expectedSampleCategoryCount = 4
    private static let expectedSingleCount = 1

    @Test("Uses valid macOS SF Symbols for artifact categories (map, text.badge.checkmark, photo.on.rectangle, paperclip) and extracts file extensions")
    func artifactKindSymbolsExtensionAndTooltips() {
        #expect(AgentArtifactKind.plan.systemImage == AppSymbols.artifactPlan)
        #expect(AgentArtifactKind.walkthrough.systemImage == AppSymbols.artifactWalkthrough)
        #expect(AgentArtifactKind.image.systemImage == AppSymbols.artifactImage)
        #expect(AgentArtifactKind.attachment.systemImage == AppSymbols.artifactAttachment)

        for kind in AgentArtifactKind.allCases {
            #expect(NSImage(systemSymbolName: kind.systemImage, accessibilityDescription: nil) != nil)
        }

        let planArtifact = AgentArtifactItem(
            fileName: Self.rawPlanPathInput,
            kind: .plan
        )
        #expect(planArtifact.fileName == Self.expectedPlanFileName)
        #expect(planArtifact.fileExtensionWithDot == Self.expectedMarkdownExtension)
        #expect(planArtifact.fullTooltipText == Self.expectedPlanFileName)

        let licenseArtifact = AgentArtifactItem(
            fileName: Self.licenseFileName,
            kind: .attachment
        )
        #expect(licenseArtifact.fileName == Self.licenseFileName)
        #expect(licenseArtifact.fileExtensionWithDot == nil)
        #expect(licenseArtifact.fullTooltipText == Self.licenseFileName)
    }

    @Test("Starts empty in runtime (AC-1), loads 8 sample artifacts when explicitly injected, sorts A -> Z inside categories, and filters by category")
    func honestEmptyRuntimeAndSampleGroupsFiltering() {
        let runtimeEmptyVM = AgentArtifactsViewModel()
        #expect(runtimeEmptyVM.isResetSelected)
        #expect(runtimeEmptyVM.items.isEmpty)
        #expect(runtimeEmptyVM.filteredGroups.isEmpty)

        let viewModel = AgentArtifactsViewModel(initialItems: AgentArtifactsViewModel.defaultSampleItems())

        #expect(viewModel.isResetSelected)
        #expect(viewModel.items.count == Self.expectedSampleArtifactCount)
        #expect(viewModel.filteredItems.count == Self.expectedSampleArtifactCount)
        #expect(viewModel.filteredGroups.count == Self.expectedSampleCategoryCount)
        #expect(viewModel.filteredGroups.map(\.kind) == [.plan, .walkthrough, .image, .attachment])

        // Внутри каждой категории файлы отсортированы по алфавиту A -> Z
        for group in viewModel.filteredGroups {
            let names = group.items.map(\.fileName)
            let sortedNames = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            #expect(names == sortedNames)
        }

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
            #expect(viewModel.filteredGroups.count == Self.expectedSingleCount)
            #expect(viewModel.filteredGroups.first?.kind == kind)
            #expect(viewModel.filteredItems.allSatisfy { $0.kind == kind })
        }

        // Сброс на All возвращает все 4 категории и 8 файлов
        viewModel.resetSort()
        #expect(viewModel.isResetSelected)
        #expect(viewModel.filteredGroups.count == Self.expectedSampleCategoryCount)
        #expect(viewModel.filteredItems.count == Self.expectedSampleArtifactCount)
    }

    @Test("Upserting artifacts, preserving UUIDs on replaceWithRuntimeArtifacts, selection, and Finder/Pasteboard callbacks")
    func upsertItemsRuntimeSyncSelectionAndActions() {
        let viewModel = AgentArtifactsViewModel()
        #expect(viewModel.items.isEmpty)
        #expect(viewModel.filteredGroups.isEmpty)

        // Пустое имя файла игнорируется
        #expect(viewModel.upsertItem(fileName: Self.whitespaceOnlyFileName, kind: .plan) == nil)
        #expect(viewModel.items.isEmpty)

        let created = viewModel.upsertItem(
            fileName: Self.rawSystemDesignInput,
            kind: .plan,
            artifactFilePath: Self.systemDesignPathV1,
            byteCount: Self.initialArtifactBytes
        )
        #expect(created != nil)
        #expect(viewModel.items.count == Self.expectedSingleCount)
        #expect(viewModel.filteredGroups.count == Self.expectedSingleCount)
        #expect(viewModel.filteredGroups.first?.kind == .plan)
        #expect(viewModel.items.first?.fileName == Self.systemDesignFileName)

        // Повторный upsert того же файла в той же категории обновляет запись на месте, сохраняя её UUID
        let updatedTimestamp = Date(timeIntervalSince1970: Self.updatedArtifactEpoch)
        let updated = viewModel.upsertItem(
            fileName: Self.systemDesignFileName,
            kind: .plan,
            byteCount: Self.updatedArtifactBytes,
            timestamp: updatedTimestamp
        )
        #expect(updated?.id == created?.id)
        #expect(viewModel.items.count == Self.expectedSingleCount)
        #expect(viewModel.items.first?.timestamp == updatedTimestamp)
        #expect(viewModel.items.first?.byteCount == Self.updatedArtifactBytes)

        // Выбор артефакта и проверка сохранения выделения при replaceWithRuntimeArtifacts
        if let selectedItem = viewModel.items.first {
            var revealedPaths: [String] = []
            var copiedPaths: [String] = []
            viewModel.onRevealArtifactInFinder = { revealedPaths.append($0) }
            viewModel.onCopyArtifactPath = { copiedPaths.append($0) }

            viewModel.selectArtifact(selectedItem)
            #expect(viewModel.selectedArtifactID == selectedItem.id)
            viewModel.revealInFinder(selectedItem)
            viewModel.copyPath(selectedItem)
            #expect(revealedPaths == [Self.systemDesignPathV1])
            #expect(copiedPaths == [Self.systemDesignPathV1])

            let refreshedRuntimeItem = AgentArtifactItem(
                fileName: Self.systemDesignFileName,
                kind: .plan,
                artifactFilePath: Self.systemDesignPathV2,
                byteCount: Self.refreshedArtifactBytes
            )
            viewModel.replaceWithRuntimeArtifacts([refreshedRuntimeItem])
            #expect(viewModel.items.first?.id == selectedItem.id)
            #expect(viewModel.selectedArtifactID == selectedItem.id)
            #expect(viewModel.items.first?.artifactFilePath == Self.systemDesignPathV2)
        }

        // Проверка скролл-маски и сброса к дефолтным значениям
        viewModel.toggleCategory(.plan)
        viewModel.updateScrollFadeState(ScrollEdgeFadeState(showTopFade: true, showBottomFade: true))
        #expect(!viewModel.isCategoryExpanded(.plan))
        #expect(viewModel.scrollFadeState != .hidden)

        viewModel.resetToDefaultItems()
        #expect(viewModel.items.isEmpty)
        #expect(viewModel.selectedArtifactID == nil)
        #expect(viewModel.isCategoryExpanded(.plan))
        #expect(viewModel.scrollFadeState == .hidden)

        // Первичные демо-артефакты получают канонические Accessibility ID
        let sampleVM = AgentArtifactsViewModel(initialItems: AgentArtifactsViewModel.defaultSampleItems())
        if let firstPlan = sampleVM.items.first(where: { $0.kind == .plan }) {
            #expect(sampleVM.rowAccessibilityID(for: firstPlan) == AppAccessibilityIDs.inspectorArtifactsRowPlan)
        }
        if let firstGroup = sampleVM.filteredGroups.first {
            #expect(sampleVM.groupHeaderAccessibilityID(for: firstGroup) == AgentArtifactKind.plan.groupHeaderAccessibilityID)
        }
    }
}
