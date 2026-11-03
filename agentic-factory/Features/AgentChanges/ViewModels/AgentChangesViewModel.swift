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
        defaultSampleFiles()
    }

    /// Унифицированная модель капсульной сортировки, фильтрации и скролл-маски вкладки (`DRY`).
    public let tabViewModel: InspectorTabFeatureViewModel<AgentChangeKind>

    /// Пользовательский (переопределённый или динамически накопленный) список изменённых файлов.
    /// Если `nil`, возвращается демонстрационный набор `defaultSampleFiles()` (10 файлов в 4 папках).
    public var customItemsStorage: [AgentChangedFileItem]?

    /// Состояние раскрытия/сворачивания папок по ключу `directoryPath` (по умолчанию все папки открыты).
    public var groupExpansionState = InspectorGroupExpansionState<String>()

    /// Колбэк изменения состояния раскрытия/сворачивания папок для сохранения в слепок сессии (`AC-4`).
    public var onGroupExpansionChanged: (() -> Void)?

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

    /// Сгруппированный по папкам рабочей области список карточек (`AgentChangeDirectoryGroup`) с сохранением порядка первого появления папки.
    /// Папки, в которых после фильтрации по статусу не осталось подходящих файлов, автоматически скрываются.
    public var filteredGroups: [AgentChangeDirectoryGroup] {
        var orderedDirectories: [String] = []
        var filesByDirectory: [String: [AgentChangedFileItem]] = [:]

        for file in filteredFiles {
            if filesByDirectory[file.directoryPath] == nil {
                orderedDirectories.append(file.directoryPath)
                filesByDirectory[file.directoryPath] = [file]
            } else {
                filesByDirectory[file.directoryPath]?.append(file)
            }
        }

        return orderedDirectories.compactMap { directoryPath in
            guard let groupFiles = filesByDirectory[directoryPath], !groupFiles.isEmpty else {
                return nil
            }
            return AgentChangeDirectoryGroup(
                directoryPath: directoryPath,
                files: groupFiles
            )
        }
    }

    public init(
        criteria: [AgentChangeKind] = Array(AgentChangeKind.allCases),
        resetAccessibilityID: String? = nil,
        sortBarAccessibilityID: String? = nil,
        contentAccessibilityID: String? = nil,
        pickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        initialCriterion: AgentChangeKind? = nil,
        initialFiles: [AgentChangedFileItem]? = nil,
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

    // MARK: - Управление потоком изменённых файлов

    /// Заменяет текущий список изменённых файлов новым массивом.
    public func setFiles(_ newFiles: [AgentChangedFileItem]) {
        replaceStreamItems(newFiles)
    }

    /// Добавляет или обновляет запись об изменённом файле в указанной папке рабочей области.
    @discardableResult
    public func upsertFile(
        directoryPath: String,
        fileName: String,
        kind: AgentChangeKind,
        addedLines: Int = 0,
        deletedLines: Int = 0
    ) -> AgentChangedFileItem? {
        let normalizedName = InspectorFileSyntaxTokens.normalizeFileName(fileName)
        guard !normalizedName.isEmpty else {
            return nil
        }

        let normalizedDirectory = InspectorFileSyntaxTokens.normalizeDirectoryPath(directoryPath)
        var current = files

        if let existingIndex = current.firstIndex(where: {
            $0.directoryPath == normalizedDirectory && $0.fileName == normalizedName
        }) {
            let updated = AgentChangedFileItem(
                id: current[existingIndex].id,
                directoryPath: normalizedDirectory,
                fileName: normalizedName,
                kind: kind,
                addedLines: addedLines,
                deletedLines: deletedLines
            )
            current[existingIndex] = updated
            customItemsStorage = current
            return updated
        }

        let created = AgentChangedFileItem(
            directoryPath: normalizedDirectory,
            fileName: normalizedName,
            kind: kind,
            addedLines: addedLines,
            deletedLines: deletedLines
        )
        current.append(created)
        customItemsStorage = current
        return created
    }

    /// Сбрасывает список изменённых файлов и состояние раскрытия папок к значениям по умолчанию.
    public func resetToDefaultFiles() {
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
