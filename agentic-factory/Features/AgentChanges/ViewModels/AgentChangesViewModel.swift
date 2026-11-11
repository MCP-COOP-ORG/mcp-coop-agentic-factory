//
//  AgentChangesViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/ViewModels
//  Изолированная ViewModel фичи отслеживания изменённых файлов ИИ-агента (AgentChanges): группировка по папкам, раскрытие папок по умолчанию и фильтрация по 3 статусам (SOLID / SRP / DRY / @Observable)
//

import Foundation
import Observation

/// Изолированная ViewModel фичи отслеживания изменённых файлов ИИ-агента (`Features/AgentChanges`),
/// встраиваемая во вкладку `Changes` панели инспектора (`InspectorView`).
/// Делегирует управление капсульной сортировкой, скролл-маской, потоком файлов и раскрытием папок
/// через `InspectorCollapsibleGroupTabViewModelDelegating` (Zero Boilerplate / 100% DRY).
@Observable
@MainActor
public final class AgentChangesViewModel: InspectorCollapsibleGroupTabViewModelDelegating {
    public typealias Item = AgentChangedFileItem
    public typealias GroupKey = String

    public static var primarySampleIDs: Set<UUID> {
        AgentChangeSampleCatalog.primarySampleIDs
    }

    public static func makeDefaultSampleItems() -> [AgentChangedFileItem] {
        []
    }

    /// Унифицированная модель капсульной сортировки, фильтрации и скролл-маски вкладки (`DRY`).
    public let tabViewModel: InspectorTabFeatureViewModel<AgentChangeKind>

    /// Пользовательский или синхронизированный из рантайма список изменённых файлов.
    /// По умолчанию в рантайме пуст (`makeDefaultSampleItems() == []`, `AC-1`); для `#Preview` и тестов используется `defaultSampleFiles()`.
    public var customItemsStorage: [AgentChangedFileItem]?

    /// Состояние раскрытия/сворачивания папок по ключу `directoryPath` (по умолчанию все папки открыты).
    public var groupExpansionState = InspectorGroupExpansionState<String>()

    /// Колбэк изменения состояния раскрытия/сворачивания папок для сохранения в слепок сессии (`AC-4`).
    public var onGroupExpansionChanged: (() -> Void)?

    /// Идентификатор выбранного пользователем файла (точка расширения для будущего `Diff Viewer Popover` — `AC-7`).
    public private(set) var selectedFileID: UUID?

    /// Колбэк выбора строки изменённого файла для открытия будущего `Diff Viewer Popover` (`AC-7`).
    public var onFileSelected: ((AgentChangedFileItem) -> Void)?

    /// Список незапушенных локальных коммитов Git (`HEAD` сверху) для нижней секции `160pt` (`AC-9`, `AC-10`).
    public private(set) var unpushedCommits: [AgentUnpushedCommitItem]

    /// Выполняется ли в данный момент безопасная отправка незапушенных коммитов (`git push`) в удалённый репозиторий.
    public private(set) var isPushingCommits = false

    /// Колбэк нажатия кнопки `Push` в шапке секции `Unpushed Commits (N)`.
    public var onPushUnpushedCommits: (() -> Void)?

    /// Состояние градиентного затухания краёв скролла для нижней секции незапушенных коммитов (`160pt`).
    public private(set) var unpushedScrollFadeState = ScrollEdgeFadeState()

    /// Отображать ли в верхней области заглушку чистого рабочего дерева (`Working tree clean`), когда все изменения закоммичены, но внизу есть незапушенные коммиты (`AC-10`).
    public var showsWorkingTreeCleanState: Bool {
        filteredDirectoryTree.isEmpty && !unpushedCommits.isEmpty
    }

    public func normalizeGroupKey(_ rawKey: String) -> String {
        InspectorFileSyntaxTokens.normalizeDirectoryPath(rawKey)
    }

    /// Полный упорядоченный список всех отслеживаемых изменённых файлов.
    public var files: [AgentChangedFileItem] {
        streamItems
    }

    /// Отфильтрованный плоский список изменённых файлов согласно активному фильтру в капсуле (`All`, `Added`, `Modified`, `Deleted`).
    public var filteredFiles: [AgentChangedFileItem] {
        filteredStreamItems
    }

    /// Сгруппированный по папкам рабочей области список карточек (`AgentChangeDirectoryGroup`),
    /// детерминированно отсортированный по алфавиту (`A -> Z`) как по путям папок, так и по именам файлов внутри каждой папки (`AC-1`).
    /// Папки, в которых после фильтрации по статусу не осталось подходящих файлов, автоматически скрываются.
    public var filteredGroups: [AgentChangeDirectoryGroup] {
        let filesByDirectory = Dictionary(grouping: filteredFiles, by: \.directoryPath)
        let sortedDirectories = filesByDirectory.keys.sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }

        return sortedDirectories.compactMap { directoryPath in
            guard let groupFiles = filesByDirectory[directoryPath], !groupFiles.isEmpty else {
                return nil
            }
            let sortedFiles = groupFiles.sorted {
                $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending
            }
            return AgentChangeDirectoryGroup(
                directoryPath: directoryPath,
                files: sortedFiles
            )
        }
    }

    /// Иерархическое компактное дерево изменённых папок рабочей области (`AgentChangeDirectoryTreeNode`),
    /// включающее только директории с подходящими под активный фильтр файлами (`Compact Folders` — `AC-1`).
    public var filteredDirectoryTree: [AgentChangeDirectoryTreeNode] {
        AgentChangeDirectoryTreeNode.buildTree(from: filteredFiles)
    }

    public init(
        criteria: [AgentChangeKind] = Array(AgentChangeKind.allCases),
        resetAccessibilityID: String? = nil,
        sortBarAccessibilityID: String? = nil,
        contentAccessibilityID: String? = nil,
        pickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        initialCriterion: AgentChangeKind? = nil,
        initialFiles: [AgentChangedFileItem]? = nil,
        initialUnpushedCommits: [AgentUnpushedCommitItem] = [],
        onSortChanged: ((AppSortOption<AgentChangeKind>) -> Void)? = nil
    ) {
        self.tabViewModel = InspectorTabFeatureViewModel(
            criteria: criteria,
            resetAccessibilityID: resetAccessibilityID,
            sortBarAccessibilityID: sortBarAccessibilityID,
            contentAccessibilityID: contentAccessibilityID,
            pickerConfig: pickerConfig,
            initialCriterion: initialCriterion,
            onSortChanged: onSortChanged
        )
        self.customItemsStorage = initialFiles
        self.unpushedCommits = initialUnpushedCommits
    }

    // MARK: - Управление раскрытием папок (по умолчанию все папки открыты)

    /// Возвращает `true`, если карточка папки `directoryPath` раскрыта (по умолчанию все папки открыты).
    public func isDirectoryExpanded(_ directoryPath: String) -> Bool {
        isGroupExpanded(directoryPath)
    }

    /// Переключает состояние раскрытия/сворачивания папки `directoryPath` при клике по её шапке.
    public func toggleDirectory(_ directoryPath: String) {
        toggleGroup(directoryPath)
    }

    /// Раскрывает все папки рабочей области (возвращает к состоянию по умолчанию).
    public func expandAllDirectories() {
        expandAllGroups()
    }

    // MARK: - Управление потоком изменённых файлов и выбором строки (AC-6, AC-7)

    /// Фиксирует выбранный пользователем файл и вызывает колбэк для открытия будущего `Diff Viewer Popover` (`AC-7`).
    public func selectFile(_ item: AgentChangedFileItem) {
        selectedFileID = item.id
        onFileSelected?(item)
    }

    /// Заменяет текущий список изменённых файлов новым массивом.
    public func setFiles(_ newFiles: [AgentChangedFileItem]) {
        replaceStreamItems(newFiles)
    }

    /// Синхронизирует список изменённых файлов (и опционально список незапушенных коммитов) с результатами сканера рабочей области и журнала `JSONL` (`AC-6`, `AC-9`, `AC-10`),
    /// сохраняя существующие `UUID` для файлов с тем же `directoryPath` и `fileName`, чтобы счётчики `EquatableView` обновлялись без пересоздания строк.
    public func replaceWithRuntimeChanges(
        _ newFiles: [AgentChangedFileItem],
        unpushedCommits newUnpushedCommits: [AgentUnpushedCommitItem]? = nil
    ) {
        replaceWithRuntimeItems(newFiles, selectedItemID: &selectedFileID)
        if let newUnpushedCommits {
            setUnpushedCommits(newUnpushedCommits)
        }
    }

    /// Обновляет список незапушенных локальных коммитов для нижней секции `160pt` (`AC-9`, `AC-10`).
    public func setUnpushedCommits(_ newCommits: [AgentUnpushedCommitItem]) {
        guard unpushedCommits != newCommits else {
            return
        }
        unpushedCommits = newCommits
    }

    /// Обновляет состояние скролл-маски для нижней секции незапушенных коммитов (`160pt`).
    public func updateUnpushedScrollFadeState(_ newState: ScrollEdgeFadeState) {
        guard unpushedScrollFadeState != newState else {
            return
        }
        unpushedScrollFadeState = newState
    }

    /// Обновляет индикатор активности отправки коммитов (`git push`).
    public func setPushingCommits(_ isPushing: Bool) {
        guard isPushingCommits != isPushing else {
            return
        }
        isPushingCommits = isPushing
    }

    /// Инициирует безопасную отправку незапушенных коммитов в удалённый репозиторий по клику на кнопку `Push`.
    public func requestPushUnpushedCommits() {
        guard !isPushingCommits, !unpushedCommits.isEmpty else {
            return
        }
        onPushUnpushedCommits?()
    }

    /// Возвращает стабильный Accessibility ID для строки незапушенного коммита (`AC-10`).
    public func unpushedRowAccessibilityID(for commit: AgentUnpushedCommitItem) -> String {
        AppAccessibilityIDs.inspectorChangesUnpushedRow(commitHash: commit.shortHash)
    }

    /// Добавляет или обновляет запись об изменённом файле в указанной папке рабочей области (`AC-6`, `AC-7`).
    @discardableResult
    public func upsertFile(
        directoryPath: String,
        fileName: String,
        kind: AgentChangeKind,
        addedLines: Int = 0,
        deletedLines: Int = 0,
        actorTag: AgentActorTag = .mainAgent,
        workspaceRootPath: String? = nil
    ) -> AgentChangedFileItem? {
        let normalizedName = InspectorFileSyntaxTokens.normalizeFileName(fileName)
        guard !normalizedName.isEmpty else {
            return nil
        }

        let candidate = AgentChangedFileItem(
            directoryPath: directoryPath,
            fileName: normalizedName,
            kind: kind,
            addedLines: addedLines,
            deletedLines: deletedLines,
            actorTag: actorTag,
            workspaceRootPath: workspaceRootPath
        )

        return upsertRuntimeItem(candidate)
    }

    /// Сбрасывает список изменённых файлов, незапушенных коммитов и состояние раскрытия папок к значениям по умолчанию.
    public func resetToDefaultFiles() {
        selectedFileID = nil
        unpushedCommits = []
        isPushingCommits = false
        unpushedScrollFadeState = ScrollEdgeFadeState()
        resetCollapsibleStreamToDefaults()
    }

    // MARK: - Accessibility IDs для XCUITest

    /// Формирует стабильный идентификатор доступности (`accessibilityIdentifier`) для шапки карточки папки.
    public func directoryHeaderAccessibilityID(for directoryPath: String) -> String {
        let normalized = normalizeGroupKey(directoryPath)
        return "\(AppAccessibilityIDs.inspectorChangesDirectoryHeaderPrefix)\(normalized)"
    }

    /// Возвращает демонстрационный стартовый набор из 10 изменённых файлов в 4 папках рабочей области.
    public static func defaultSampleFiles() -> [AgentChangedFileItem] {
        AgentChangeSampleCatalog.makeDefaultFiles()
    }
}
