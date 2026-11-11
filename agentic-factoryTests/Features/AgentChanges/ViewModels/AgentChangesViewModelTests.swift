//
//  AgentChangesViewModelTests.swift
//  agentic-factoryTests
//  Features/AgentChanges/ViewModels
//  Модульные тесты изолированной фичи отслеживания изменённых файлов ИИ-агента (AgentChanges): честный пустой рантайм-дефолт (AC-1), сортировка папок и файлов A -> Z, раскрытие папок по умолчанию, иконки статусов в стиле Xcode Source Control (A / M / D), инварианты счётчиков строк (+N/-M), выбор файла (AC-7) и синхронизация рантайма (AC-6)
//

import SwiftUI
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AgentChangesViewModel Tests", .serialized)
@MainActor
struct AgentChangesViewModelTests {
    // MARK: - Тестовые константы (100% Zero Magic Numbers & Strings)

    private static let rawAddedDirectoryPath = " /Features/AgentChanges/Views/ "
    private static let normalizedAddedDirectoryPath = "Features/AgentChanges/Views"
    private static let rawAddedFileName = " AgentChangesView.swift "
    private static let normalizedAddedFileName = "AgentChangesView.swift"
    private static let swiftExtensionWithDot = ".swift"
    private static let addedRelativePath = "Features/AgentChanges/Views/AgentChangesView.swift"
    private static let sampleAddedLines = 64
    private static let ignoredDeletedLines = 99
    private static let expectedFormattedAdded = "+64"

    private static let inspectorViewsDirectoryPath = "Features/Inspector/Views"
    private static let deletedFileName = "ChangesInspectorView.xcstrings"
    private static let xcstringsExtensionWithDot = ".xcstrings"
    private static let ignoredAddedLines = 45
    private static let sampleDeletedLines = 29
    private static let expectedFormattedDeleted = "-29"

    private static let modifiedFileName = "Makefile"
    private static let sampleModifiedAddedLines = 18
    private static let sampleModifiedDeletedLines = 7
    private static let expectedFormattedModifiedAdded = "+18"
    private static let expectedFormattedModifiedDeleted = "-7"
    private static let expectedFormattedModifiedSummary = "+18/-7"

    private static let coreThemeDirectoryPath = "Core/Theme/Models"
    private static let testsViewModelsDirectoryPath = "agentic-factoryTests/Features/AgentChanges/ViewModels"
    private static let domainModelsDirectoryPath = "Domain/Models"
    private static let rawDomainModelsDirectoryPath = "/Domain/Models/"
    private static let domainChangeModelsFileName = "AgentChangeModels.swift"
    private static let secondRuntimeFileName = "RuntimeContracts.swift"
    private static let blankFileName = "   "

    private static let expectedSampleFileCount = 10
    private static let expectedSampleDirectoryCount = 4
    private static let singleFileCount = 1
    private static let upsertInitialAddedLines = 85
    private static let upsertUpdatedAddedLines = 92
    private static let upsertUpdatedDeletedLines = 6
    private static let ignoredBlankAddedLines = 10
    private static let sampleWorkspaceRootPath = "/tmp/mcp-coop-workspace"
    private static let expectedWorkspaceRootFolderName = "mcp-coop-workspace"
    private static let rootReadmeFileName = "README.md"
    private static let firstCommitHash = "cad7456111111111111111111111111111111111"
    private static let firstCommitShortHash = "cad7456"
    private static let firstCommitSubject = "refactor(changes): unify diff line stats"
    private static let secondCommitHash = "eaabeec222222222222222222222222222222222"
    private static let secondCommitSubject = "feat(changes): implement inspector changes"
    private static let expectedTwoCommitsCount = 2
    private static let featuresRootDirectoryPath = "Features"
    private static let relativeAgentChangesViewsTitle = "AgentChanges/Views"
    private static let relativeInspectorViewsTitle = "Inspector/Views"
    private static let featureRootFileName = "FeatureRegistry.swift"
    private static let expectedTopLevelTreeCount = 3
    private static let expectedFeaturesTotalFileCount = 6
    private static let expectedThreeFilesCount = 3

    @Test("Enforces diff line count invariants for Added (+N only), Modified (+N/-M), and Deleted (-M only) files, extracts file extension with dot, and provides clean tooltips")
    func diffLineCountInvariantsExtensionAndTooltips() {
        let addedFile = AgentChangedFileItem(
            directoryPath: Self.rawAddedDirectoryPath,
            fileName: Self.rawAddedFileName,
            kind: .added,
            addedLines: Self.sampleAddedLines,
            deletedLines: Self.ignoredDeletedLines
        )
        #expect(addedFile.directoryPath == Self.normalizedAddedDirectoryPath)
        #expect(addedFile.fileName == Self.normalizedAddedFileName)
        #expect(addedFile.fileExtensionWithDot == Self.swiftExtensionWithDot)
        #expect(addedFile.relativePath == Self.addedRelativePath)
        #expect(addedFile.addedLines == Self.sampleAddedLines)
        #expect(addedFile.deletedLines == .zero)
        #expect(addedFile.addedStat == .added(Self.sampleAddedLines))
        #expect(addedFile.deletedStat == .deleted(.zero))
        #expect(addedFile.formattedAddedLines == Self.expectedFormattedAdded)
        #expect(addedFile.formattedDeletedLines == nil)
        #expect(!addedFile.showsDiffSeparator)
        #expect(addedFile.formattedDiffSummary == Self.expectedFormattedAdded)
        #expect(addedFile.fullTooltipText == Self.normalizedAddedFileName)

        let deletedFile = AgentChangedFileItem(
            directoryPath: Self.inspectorViewsDirectoryPath,
            fileName: Self.deletedFileName,
            kind: .deleted,
            addedLines: Self.ignoredAddedLines,
            deletedLines: Self.sampleDeletedLines
        )
        #expect(deletedFile.fileExtensionWithDot == Self.xcstringsExtensionWithDot)
        #expect(deletedFile.addedLines == .zero)
        #expect(deletedFile.deletedLines == Self.sampleDeletedLines)
        #expect(deletedFile.addedStat == .added(.zero))
        #expect(deletedFile.deletedStat == .deleted(Self.sampleDeletedLines))
        #expect(deletedFile.formattedAddedLines == nil)
        #expect(deletedFile.formattedDeletedLines == Self.expectedFormattedDeleted)
        #expect(!deletedFile.showsDiffSeparator)
        #expect(deletedFile.formattedDiffSummary == Self.expectedFormattedDeleted)
        #expect(deletedFile.fullTooltipText == Self.deletedFileName)

        let modifiedFile = AgentChangedFileItem(
            directoryPath: Self.inspectorViewsDirectoryPath,
            fileName: Self.modifiedFileName,
            kind: .modified,
            addedLines: Self.sampleModifiedAddedLines,
            deletedLines: Self.sampleModifiedDeletedLines
        )
        #expect(modifiedFile.fileExtensionWithDot == nil)
        #expect(modifiedFile.addedLines == Self.sampleModifiedAddedLines)
        #expect(modifiedFile.deletedLines == Self.sampleModifiedDeletedLines)
        #expect(modifiedFile.addedStat == .added(Self.sampleModifiedAddedLines))
        #expect(modifiedFile.deletedStat == .deleted(Self.sampleModifiedDeletedLines))
        #expect(modifiedFile.formattedAddedLines == Self.expectedFormattedModifiedAdded)
        #expect(modifiedFile.formattedDeletedLines == Self.expectedFormattedModifiedDeleted)
        #expect(modifiedFile.showsDiffSeparator)
        #expect(modifiedFile.formattedDiffSummary == Self.expectedFormattedModifiedSummary)
        #expect(modifiedFile.fullTooltipText == Self.modifiedFileName)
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

    @Test("AC-1: Starts empty by default in runtime, sorts injected sample groups and files alphabetically (A -> Z), opens all directories by default, and filters by status")
    func defaultSampleGroupsExpansionAndCriterionFiltering() {
        // 1. В рантайме по умолчанию вкладка Changes стартует честно пустой без фейковых моков (AC-1)
        let defaultRuntimeViewModel = AgentChangesViewModel()
        #expect(defaultRuntimeViewModel.isResetSelected)
        #expect(defaultRuntimeViewModel.files.isEmpty)
        #expect(defaultRuntimeViewModel.filteredFiles.isEmpty)
        #expect(defaultRuntimeViewModel.filteredGroups.isEmpty)

        // 2. При явной инжекции демонстрационного набора для #Preview/тестов папки и файлы внутри папок сортируются по алфавиту A -> Z
        let viewModel = AgentChangesViewModel(initialFiles: AgentChangesViewModel.defaultSampleFiles())

        #expect(viewModel.isResetSelected)
        #expect(viewModel.files.count == Self.expectedSampleFileCount)
        #expect(viewModel.filteredFiles.count == Self.expectedSampleFileCount)
        #expect(viewModel.filteredGroups.count == Self.expectedSampleDirectoryCount)

        let expectedDirectories = [
            Self.testsViewModelsDirectoryPath,
            Self.coreThemeDirectoryPath,
            Self.normalizedAddedDirectoryPath,
            Self.inspectorViewsDirectoryPath
        ]
        #expect(viewModel.filteredGroups.map(\.directoryPath) == expectedDirectories)

        for group in viewModel.filteredGroups {
            let fileNames = group.files.map(\.fileName)
            let sortedFileNames = fileNames.sorted {
                $0.localizedStandardCompare($1) == .orderedAscending
            }
            #expect(fileNames == sortedFileNames)
        }

        // По умолчанию все папки должны быть раскрыты (isExpanded == true)
        for directory in expectedDirectories {
            #expect(viewModel.isDirectoryExpanded(directory))
        }

        // Сворачивание и разворачивание папки по клику на шапку
        viewModel.toggleDirectory(Self.inspectorViewsDirectoryPath)
        #expect(!viewModel.isDirectoryExpanded(Self.inspectorViewsDirectoryPath))
        #expect(viewModel.isDirectoryExpanded(Self.normalizedAddedDirectoryPath))

        viewModel.toggleDirectory(Self.inspectorViewsDirectoryPath)
        #expect(viewModel.isDirectoryExpanded(Self.inspectorViewsDirectoryPath))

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
        #expect(viewModel.filteredFiles.count == Self.expectedSampleFileCount)
        #expect(viewModel.filteredGroups.count == Self.expectedSampleDirectoryCount)
    }

    @Test("Upserting changed files and resetting to honest empty runtime defaults")
    func upsertFilesAndReset() {
        let viewModel = AgentChangesViewModel(initialFiles: [])
        #expect(viewModel.files.isEmpty)
        #expect(viewModel.filteredGroups.isEmpty)

        // Пустое имя файла игнорируется
        #expect(
            viewModel.upsertFile(
                directoryPath: Self.domainModelsDirectoryPath,
                fileName: Self.blankFileName,
                kind: .added,
                addedLines: Self.ignoredBlankAddedLines
            ) == nil
        )
        #expect(viewModel.files.isEmpty)

        let created = viewModel.upsertFile(
            directoryPath: Self.rawDomainModelsDirectoryPath,
            fileName: Self.domainChangeModelsFileName,
            kind: .added,
            addedLines: Self.upsertInitialAddedLines
        )
        #expect(created != nil)
        #expect(viewModel.files.count == Self.singleFileCount)
        #expect(viewModel.filteredGroups.count == Self.singleFileCount)
        #expect(viewModel.filteredGroups.first?.directoryPath == Self.domainModelsDirectoryPath)

        // Повторный upsert того же файла обновляет запись на месте, сохраняя её UUID
        let updated = viewModel.upsertFile(
            directoryPath: Self.domainModelsDirectoryPath,
            fileName: Self.domainChangeModelsFileName,
            kind: .modified,
            addedLines: Self.upsertUpdatedAddedLines,
            deletedLines: Self.upsertUpdatedDeletedLines
        )
        #expect(updated?.id == created?.id)
        #expect(viewModel.files.count == Self.singleFileCount)
        #expect(viewModel.files.first?.kind == .modified)
        #expect(viewModel.files.first?.addedLines == Self.upsertUpdatedAddedLines)
        #expect(viewModel.files.first?.deletedLines == Self.upsertUpdatedDeletedLines)

        if let updated {
            viewModel.selectFile(updated)
            #expect(viewModel.selectedFileID == updated.id)
        }

        // Сброс к дефолтному состоянию рантайма очищает список файлов ([]), сбрасывает selectedFileID и разворачивает папки
        viewModel.toggleDirectory(Self.domainModelsDirectoryPath)
        viewModel.resetToDefaultFiles()
        #expect(viewModel.files.isEmpty)
        #expect(viewModel.selectedFileID == nil)
        #expect(viewModel.isDirectoryExpanded(Self.domainModelsDirectoryPath))
    }

    @Test("AC-6 & AC-7: Selects file with callback for Diff Viewer Popover readiness and preserves UUIDs during replaceWithRuntimeChanges")
    func fileSelectionCallbackAndRuntimeChangesReplacement() {
        let viewModel = AgentChangesViewModel()
        var selectedCallbackItems: [AgentChangedFileItem] = []
        viewModel.onFileSelected = { item in
            selectedCallbackItems.append(item)
        }

        let initialItem = AgentChangedFileItem(
            directoryPath: Self.domainModelsDirectoryPath,
            fileName: Self.domainChangeModelsFileName,
            kind: .added,
            addedLines: Self.upsertInitialAddedLines,
            actorTag: .mainAgent,
            workspaceRootPath: Self.sampleWorkspaceRootPath
        )
        viewModel.replaceWithRuntimeChanges([initialItem])
        #expect(viewModel.files.count == Self.singleFileCount)

        // 1. Клик по строке файла фиксирует selectedFileID и вызывает onFileSelected (AC-7)
        viewModel.selectFile(initialItem)
        #expect(viewModel.selectedFileID == initialItem.id)
        #expect(selectedCallbackItems == [initialItem])

        // 2. Повторная синхронизация того же relativePath с новым UUID сохраняет прежний UUID и выделение строки (AC-6)
        let rescannedSamePathItem = AgentChangedFileItem(
            directoryPath: Self.domainModelsDirectoryPath,
            fileName: Self.domainChangeModelsFileName,
            kind: .modified,
            addedLines: Self.upsertUpdatedAddedLines,
            deletedLines: Self.upsertUpdatedDeletedLines,
            actorTag: .mainAgent,
            workspaceRootPath: Self.sampleWorkspaceRootPath
        )
        #expect(rescannedSamePathItem.id != initialItem.id)

        viewModel.replaceWithRuntimeChanges([rescannedSamePathItem])
        #expect(viewModel.files.first?.id == initialItem.id)
        #expect(viewModel.files.first?.kind == .modified)
        #expect(viewModel.files.first?.addedLines == Self.upsertUpdatedAddedLines)
        #expect(viewModel.files.first?.deletedLines == Self.upsertUpdatedDeletedLines)
        #expect(viewModel.selectedFileID == initialItem.id)

        // 3. Если выбранный файл исчез из результатов сканирования, selectedFileID автоматически сбрасывается в nil
        let otherItem = AgentChangedFileItem(
            directoryPath: Self.domainModelsDirectoryPath,
            fileName: Self.secondRuntimeFileName,
            kind: .added,
            addedLines: Self.sampleModifiedAddedLines
        )
        viewModel.replaceWithRuntimeChanges([otherItem])
        #expect(viewModel.files.map(\.fileName) == [Self.secondRuntimeFileName])
        #expect(viewModel.selectedFileID == nil)

        // 4. Для файла в корне репозитория (directoryPath == ".") заголовок группы displayTitle возвращает имя корневой папки вместо точки
        let rootReadmeItem = AgentChangedFileItem(
            directoryPath: InspectorFileSyntaxTokens.rootDirectoryFallback,
            fileName: Self.rootReadmeFileName,
            kind: .modified,
            addedLines: Self.sampleModifiedAddedLines,
            deletedLines: Self.sampleModifiedDeletedLines,
            workspaceRootPath: Self.sampleWorkspaceRootPath
        )
        viewModel.replaceWithRuntimeChanges([rootReadmeItem])
        #expect(viewModel.filteredGroups.first?.directoryPath == InspectorFileSyntaxTokens.rootDirectoryFallback)
        #expect(viewModel.filteredGroups.first?.displayTitle == Self.expectedWorkspaceRootFolderName)
        #expect(rootReadmeItem.relativePath == Self.rootReadmeFileName)
    }

    @Test("AC-9 & AC-10: Unpushed commits state, AgentDiffLineMetricsItem formatting, and row accessibility IDs")
    func unpushedCommitsStateAndDiffFormatting() {
        let viewModel = AgentChangesViewModel()
        #expect(viewModel.unpushedCommits.isEmpty)

        let firstCommit = AgentUnpushedCommitItem(
            commitHash: Self.firstCommitHash,
            subject: Self.firstCommitSubject,
            addedLines: Self.sampleModifiedAddedLines,
            deletedLines: Self.sampleModifiedDeletedLines
        )
        let secondCommit = AgentUnpushedCommitItem(
            commitHash: Self.secondCommitHash,
            subject: Self.secondCommitSubject,
            addedLines: Self.sampleAddedLines,
            deletedLines: .zero
        )

        #expect(firstCommit.shortHash == Self.firstCommitShortHash)
        #expect(firstCommit.showsDiffSeparator)
        #expect(firstCommit.formattedDiffSummary == Self.expectedFormattedModifiedSummary)
        #expect(!secondCommit.showsDiffSeparator)
        #expect(secondCommit.formattedDiffSummary == Self.expectedFormattedAdded)

        viewModel.replaceWithRuntimeChanges([], unpushedCommits: [firstCommit, secondCommit])
        #expect(viewModel.files.isEmpty)
        #expect(viewModel.unpushedCommits.count == Self.expectedTwoCommitsCount)
        #expect(viewModel.showsWorkingTreeCleanState)
        #expect(
            viewModel.unpushedRowAccessibilityID(for: firstCommit)
                == AppAccessibilityIDs.inspectorChangesUnpushedRow(commitHash: Self.firstCommitShortHash)
        )

        var pushRequestCount = 0
        viewModel.onPushUnpushedCommits = {
            pushRequestCount += 1
        }
        viewModel.requestPushUnpushedCommits()
        #expect(pushRequestCount == Self.singleFileCount)

        // Пока идёт пуш (isPushingCommits == true), повторные клики игнорируются
        viewModel.setPushingCommits(true)
        #expect(viewModel.isPushingCommits)
        viewModel.requestPushUnpushedCommits()
        #expect(pushRequestCount == Self.singleFileCount)

        viewModel.resetToDefaultFiles()
        #expect(viewModel.unpushedCommits.isEmpty)
        #expect(!viewModel.isPushingCommits)
        #expect(!viewModel.showsWorkingTreeCleanState)
    }

    @Test("Builds compact hierarchical directory tree exclusively for changed directories, branches shared prefixes, compacts single chains on filter switch, and wraps root files")
    func compactHierarchicalDirectoryTreeAndFilterPruning() throws {
        let emptyVM = AgentChangesViewModel()
        #expect(emptyVM.filteredDirectoryTree.isEmpty)

        let sampleVM = AgentChangesViewModel(initialFiles: AgentChangesViewModel.defaultSampleFiles())
        let tree = sampleVM.filteredDirectoryTree
        #expect(tree.count == Self.expectedTopLevelTreeCount)
        #expect(tree.map(\.directoryPath) == [
            Self.testsViewModelsDirectoryPath,
            Self.coreThemeDirectoryPath,
            Self.featuresRootDirectoryPath
        ])
        #expect(tree.map(\.displayTitle) == [
            Self.testsViewModelsDirectoryPath,
            Self.coreThemeDirectoryPath,
            Self.featuresRootDirectoryPath
        ])

        // Узел Features разветвляется на AgentChanges/Views и Inspector/Views без собственных файлов в Features
        let featuresNode = try #require(tree.last)
        #expect(featuresNode.files.isEmpty)
        #expect(featuresNode.totalFileCount == Self.expectedFeaturesTotalFileCount)
        #expect(featuresNode.children.map(\.directoryPath) == [
            Self.normalizedAddedDirectoryPath,
            Self.inspectorViewsDirectoryPath
        ])
        #expect(featuresNode.children.map(\.displayTitle) == [
            Self.relativeAgentChangesViewsTitle,
            Self.relativeInspectorViewsTitle
        ])

        // Независимое сворачивание родительского и дочернего узлов дерева
        sampleVM.toggleDirectory(Self.featuresRootDirectoryPath)
        #expect(!sampleVM.isDirectoryExpanded(Self.featuresRootDirectoryPath))
        #expect(sampleVM.isDirectoryExpanded(Self.normalizedAddedDirectoryPath))

        // При фильтрации по .added папка Features/Inspector/Views и Core/Theme/Models исчезают (0 пустых папок),
        // а одиночная ветка внутри Features компактно склеивается в Features/AgentChanges/Views
        sampleVM.selectCriterion(.added)
        let addedTree = sampleVM.filteredDirectoryTree
        #expect(addedTree.map(\.directoryPath) == [
            Self.testsViewModelsDirectoryPath,
            Self.normalizedAddedDirectoryPath
        ])
        #expect(addedTree.map(\.displayTitle) == [
            Self.testsViewModelsDirectoryPath,
            Self.normalizedAddedDirectoryPath
        ])
        #expect(addedTree.allSatisfy { $0.children.isEmpty && !$0.files.isEmpty })

        // Смешанный сценарий: файл в корне (.) + файл непосредственно в Features + файл во вложенной Features/Inspector/Views
        let mixedVM = AgentChangesViewModel(initialFiles: [
            AgentChangedFileItem(
                directoryPath: InspectorFileSyntaxTokens.rootDirectoryFallback,
                fileName: Self.rootReadmeFileName,
                kind: .modified,
                addedLines: Self.sampleModifiedAddedLines,
                deletedLines: Self.sampleModifiedDeletedLines,
                workspaceRootPath: Self.sampleWorkspaceRootPath
            ),
            AgentChangedFileItem(
                directoryPath: Self.featuresRootDirectoryPath,
                fileName: Self.featureRootFileName,
                kind: .added,
                addedLines: Self.sampleAddedLines,
                workspaceRootPath: Self.sampleWorkspaceRootPath
            ),
            AgentChangedFileItem(
                directoryPath: Self.inspectorViewsDirectoryPath,
                fileName: Self.modifiedFileName,
                kind: .modified,
                addedLines: Self.sampleModifiedAddedLines,
                deletedLines: Self.sampleModifiedDeletedLines,
                workspaceRootPath: Self.sampleWorkspaceRootPath
            )
        ])
        let mixedTree = mixedVM.filteredDirectoryTree
        #expect(mixedTree.count == Self.singleFileCount)

        let workspaceRootNode = try #require(mixedTree.first)
        #expect(workspaceRootNode.directoryPath == InspectorFileSyntaxTokens.rootDirectoryFallback)
        #expect(workspaceRootNode.displayTitle == Self.expectedWorkspaceRootFolderName)
        #expect(workspaceRootNode.totalFileCount == Self.expectedThreeFilesCount)
        #expect(workspaceRootNode.files.map(\.fileName) == [Self.rootReadmeFileName])
        #expect(workspaceRootNode.children.count == Self.singleFileCount)

        // Так как в самой папке Features лежит собственный изменённый файл FeatureRegistry.swift, она не склеивается с Inspector/Views
        let nestedFeaturesNode = try #require(workspaceRootNode.children.first)
        #expect(nestedFeaturesNode.directoryPath == Self.featuresRootDirectoryPath)
        #expect(nestedFeaturesNode.displayTitle == Self.featuresRootDirectoryPath)
        #expect(nestedFeaturesNode.files.map(\.fileName) == [Self.featureRootFileName])
        #expect(nestedFeaturesNode.children.map(\.directoryPath) == [Self.inspectorViewsDirectoryPath])
        #expect(nestedFeaturesNode.children.map(\.displayTitle) == [Self.relativeInspectorViewsTitle])
    }
}
