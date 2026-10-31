//
//  AgentChangesViewModelTests.swift
//  agentic-factoryTests
//  Features/AgentChanges/ViewModels
//  Модульные тесты изолированной фичи отслеживания изменённых файлов ИИ-агента (AgentChanges): группировка по папкам рабочей области, раскрытие папок по умолчанию, иконки статусов в стиле Xcode Source Control (A / M / D), выделение расширения файла (.ext), инварианты зелёных и красных счётчиков строк через слеш (+N/-M) и фильтрация по 3 статусам (SOLID / SRP / DRY)
//

import SwiftUI
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AgentChangesViewModel Tests", .serialized)
@MainActor
struct AgentChangesViewModelTests {

    @Test("Enforces diff line count invariants for Added (+N only), Modified (+N/-M), and Deleted (-M only) files, extracts file extension with dot, and provides clean tooltips")
    func diffLineCountInvariantsExtensionAndTooltips() {
        let addedFile = AgentChangedFileItem(
            directoryPath: " /Features/AgentChanges/Views/ ",
            fileName: " AgentChangesView.swift ",
            kind: .added,
            addedLines: 64,
            deletedLines: 99
        )
        #expect(addedFile.directoryPath == "Features/AgentChanges/Views")
        #expect(addedFile.fileName == "AgentChangesView.swift")
        #expect(addedFile.fileExtensionWithDot == ".swift")
        #expect(addedFile.relativePath == "Features/AgentChanges/Views/AgentChangesView.swift")
        #expect(addedFile.addedLines == 64)
        #expect(addedFile.deletedLines == 0)
        #expect(addedFile.addedStat == .added(64))
        #expect(addedFile.deletedStat == .deleted(0))
        #expect(addedFile.formattedAddedLines == "+64")
        #expect(addedFile.formattedDeletedLines == nil)
        #expect(!addedFile.showsDiffSeparator)
        #expect(addedFile.formattedDiffSummary == "+64")
        #expect(addedFile.fullTooltipText == "AgentChangesView.swift")

        let deletedFile = AgentChangedFileItem(
            directoryPath: "Features/Inspector/Views",
            fileName: "ChangesInspectorView.xcstrings",
            kind: .deleted,
            addedLines: 45,
            deletedLines: 29
        )
        #expect(deletedFile.fileExtensionWithDot == ".xcstrings")
        #expect(deletedFile.addedLines == 0)
        #expect(deletedFile.deletedLines == 29)
        #expect(deletedFile.addedStat == .added(0))
        #expect(deletedFile.deletedStat == .deleted(29))
        #expect(deletedFile.formattedAddedLines == nil)
        #expect(deletedFile.formattedDeletedLines == "-29")
        #expect(!deletedFile.showsDiffSeparator)
        #expect(deletedFile.formattedDiffSummary == "-29")
        #expect(deletedFile.fullTooltipText == "ChangesInspectorView.xcstrings")

        let modifiedFile = AgentChangedFileItem(
            directoryPath: "Features/Inspector/Views",
            fileName: "Makefile",
            kind: .modified,
            addedLines: 18,
            deletedLines: 7
        )
        #expect(modifiedFile.fileExtensionWithDot == nil)
        #expect(modifiedFile.addedLines == 18)
        #expect(modifiedFile.deletedLines == 7)
        #expect(modifiedFile.addedStat == .added(18))
        #expect(modifiedFile.deletedStat == .deleted(7))
        #expect(modifiedFile.formattedAddedLines == "+18")
        #expect(modifiedFile.formattedDeletedLines == "-7")
        #expect(modifiedFile.showsDiffSeparator)
        #expect(modifiedFile.formattedDiffSummary == "+18/-7")
        #expect(modifiedFile.fullTooltipText == "Makefile")
    }

    @Test("Uses Xcode Source Control badge symbols (a.square.fill, m.square, d.square.fill), 18pt custom font, and colors (filled green A with white cutout, blue M, filled red D with white cutout)")
    func xcodeSourceControlStatusIconsAndColors() {
        #expect(AgentChangeKind.added.systemImage == AppSymbols.changeAdded)
        #expect(AgentChangeKind.modified.systemImage == AppSymbols.changeModified)
        #expect(AgentChangeKind.deleted.systemImage == AppSymbols.changeDeleted)

        let darkTheme = WarmGraphiteTheme()
        let lightTheme = LightTheme()

        #expect(AgentChangeKind.added.statusColor(in: darkTheme) == darkTheme.statusSuccess)
        #expect(AgentChangeKind.modified.statusColor(in: darkTheme) == darkTheme.statusInfo)
        #expect(AgentChangeKind.deleted.statusColor(in: darkTheme) == darkTheme.statusError)

        #expect(AgentChangeKind.added.symbolColor(in: lightTheme) == lightTheme.statusSuccess)
        #expect(AgentChangeKind.modified.symbolColor(in: lightTheme) == lightTheme.statusInfo)
        #expect(AgentChangeKind.deleted.symbolColor(in: lightTheme) == lightTheme.statusError)

        #expect(AgentChangeKind.added.symbolPrimaryCutoutColor(in: darkTheme) == darkTheme.statusBadgeCutout)
        #expect(AgentChangeKind.modified.symbolPrimaryCutoutColor(in: darkTheme) == nil)
        #expect(AgentChangeKind.deleted.symbolPrimaryCutoutColor(in: darkTheme) == darkTheme.statusBadgeCutout)

        #expect(AgentChangeKind.added.customSymbolFont(in: darkTheme) == darkTheme.typography.changeStatusBadgeIcon)
        #expect(AgentChangeKind.modified.customSymbolFont(in: darkTheme) == darkTheme.typography.changeStatusBadgeIcon)
        #expect(AgentChangeKind.deleted.customSymbolFont(in: darkTheme) == darkTheme.typography.changeStatusBadgeIcon)
    }

    @Test("Seeds 10 default sample files across 4 workspace directories, opens all directories by default, and filters by status")
    func defaultSampleGroupsExpansionAndCriterionFiltering() {
        let viewModel = AgentChangesViewModel()

        #expect(viewModel.isResetSelected)
        #expect(viewModel.files.count == 10)
        #expect(viewModel.filteredFiles.count == 10)
        #expect(viewModel.filteredGroups.count == 4)

        let expectedDirectories = [
            "Features/AgentChanges/Views",
            "Features/Inspector/Views",
            "Core/Theme/Models",
            "agentic-factoryTests/Features/AgentChanges/ViewModels"
        ]
        #expect(viewModel.filteredGroups.map(\.directoryPath) == expectedDirectories)

        // По умолчанию все папки должны быть раскрыты (isExpanded == true)
        for directory in expectedDirectories {
            #expect(viewModel.isDirectoryExpanded(directory))
        }

        // Сворачивание и разворачивание папки по клику на шапку
        viewModel.toggleDirectory("Features/Inspector/Views")
        #expect(!viewModel.isDirectoryExpanded("Features/Inspector/Views"))
        #expect(viewModel.isDirectoryExpanded("Features/AgentChanges/Views"))

        viewModel.toggleDirectory("Features/Inspector/Views")
        #expect(viewModel.isDirectoryExpanded("Features/Inspector/Views"))

        // Фильтрация по каждому статусу (.added, .modified, .deleted) оставляет только непустые папки с подходящими файлами
        for kind in AgentChangeKind.allCases {
            viewModel.selectCriterion(kind)
            #expect(viewModel.activeCriterion == kind)
            #expect(!viewModel.filteredFiles.isEmpty)
            #expect(viewModel.filteredFiles.allSatisfy { $0.kind == kind })
            #expect(viewModel.filteredGroups.allSatisfy { !$0.files.isEmpty && $0.files.allSatisfy { $0.kind == kind } })
        }

        // Сброс на All возвращает все 10 файлов и 4 папки
        viewModel.resetSort()
        #expect(viewModel.isResetSelected)
        #expect(viewModel.filteredFiles.count == 10)
        #expect(viewModel.filteredGroups.count == 4)
    }

    @Test("Upserting changed files and resetting to defaults")
    func upsertFilesAndReset() {
        let viewModel = AgentChangesViewModel(initialFiles: [])
        #expect(viewModel.files.isEmpty)
        #expect(viewModel.filteredGroups.isEmpty)

        // Пустое имя файла игнорируется
        #expect(viewModel.upsertFile(directoryPath: "Domain/Models", fileName: "   ", kind: .added, addedLines: 10) == nil)
        #expect(viewModel.files.isEmpty)

        let created = viewModel.upsertFile(
            directoryPath: "/Domain/Models/",
            fileName: "AgentChangeModels.swift",
            kind: .added,
            addedLines: 85
        )
        #expect(created != nil)
        #expect(viewModel.files.count == 1)
        #expect(viewModel.filteredGroups.count == 1)
        #expect(viewModel.filteredGroups.first?.directoryPath == "Domain/Models")

        // Повторный upsert того же файла обновляет запись на месте, сохраняя её UUID
        let updated = viewModel.upsertFile(
            directoryPath: "Domain/Models",
            fileName: "AgentChangeModels.swift",
            kind: .modified,
            addedLines: 92,
            deletedLines: 6
        )
        #expect(updated?.id == created?.id)
        #expect(viewModel.files.count == 1)
        #expect(viewModel.files.first?.kind == .modified)
        #expect(viewModel.files.first?.addedLines == 92)
        #expect(viewModel.files.first?.deletedLines == 6)

        // Сброс к дефолтным мокам восстанавливает 10 файлов и разворачивает все папки
        viewModel.toggleDirectory("Domain/Models")
        viewModel.resetToDefaultFiles()
        #expect(viewModel.files.count == 10)
        #expect(viewModel.isDirectoryExpanded("Features/AgentChanges/Views"))
    }
}
