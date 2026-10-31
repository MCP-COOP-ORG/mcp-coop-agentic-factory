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
/// Делегирует управление капсульной сортировкой и скролл-маской в `InspectorTabFeatureViewModel<AgentChangeKind>`
/// через `InspectorTabViewModelDelegating` и хранит состояние раскрытия папок через `InspectorGroupExpansionState<String>` (100% DRY).
@Observable
@MainActor
public final class AgentChangesViewModel: InspectorTabViewModelDelegating {
    // MARK: - Стабильные идентификаторы демонстрационных файлов (10 файлов в 4 папках рабочей области)
    private enum DefaultSampleIDs {
        static let firstAdded = UUID(uuidString: "20000000-0000-0000-0000-000000000001") ?? UUID()
        static let firstModified = UUID(uuidString: "20000000-0000-0000-0000-000000000002") ?? UUID()
        static let firstDeleted = UUID(uuidString: "20000000-0000-0000-0000-000000000003") ?? UUID()
        static let extra04 = UUID(uuidString: "20000000-0000-0000-0000-000000000004") ?? UUID()
        static let extra05 = UUID(uuidString: "20000000-0000-0000-0000-000000000005") ?? UUID()
        static let extra06 = UUID(uuidString: "20000000-0000-0000-0000-000000000006") ?? UUID()
        static let extra07 = UUID(uuidString: "20000000-0000-0000-0000-000000000007") ?? UUID()
        static let extra08 = UUID(uuidString: "20000000-0000-0000-0000-000000000008") ?? UUID()
        static let extra09 = UUID(uuidString: "20000000-0000-0000-0000-000000000009") ?? UUID()
        static let extra10 = UUID(uuidString: "20000000-0000-0000-0000-000000000010") ?? UUID()

        static let primarySampleIDs: Set<UUID> = [
            firstAdded,
            firstModified,
            firstDeleted
        ]
    }

    /// Демонстрационный набор из 10 изменённых файлов в 4 реальных папках проекта (покрывает `.added`, `.modified`, `.deleted` и создаёт скролл).
    private static let defaultSampleBlueprints: [AgentChangedFileItem] = [
        AgentChangedFileItem(
            id: DefaultSampleIDs.firstAdded,
            directoryPath: "Features/AgentChanges/Views",
            fileName: "AgentChangesView.swift",
            kind: .added,
            addedLines: 64
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra04,
            directoryPath: "Features/AgentChanges/Views",
            fileName: "AgentChangeDirectoryCardView.swift",
            kind: .added,
            addedLines: 112
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra05,
            directoryPath: "Features/AgentChanges/Views",
            fileName: "AgentChangedFileRowView.swift",
            kind: .added,
            addedLines: 96
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.firstModified,
            directoryPath: "Features/Inspector/Views",
            fileName: "InspectorView.swift",
            kind: .modified,
            addedLines: 18,
            deletedLines: 7
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.firstDeleted,
            directoryPath: "Features/Inspector/Views",
            fileName: "ChangesInspectorView.swift",
            kind: .deleted,
            deletedLines: 29
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra06,
            directoryPath: "Features/Inspector/Views",
            fileName: "InspectorTabScaffoldView.swift",
            kind: .modified,
            addedLines: 14,
            deletedLines: 4
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra07,
            directoryPath: "Core/Theme/Models",
            fileName: "AppDesignTokens.swift",
            kind: .modified,
            addedLines: 32,
            deletedLines: 3
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra08,
            directoryPath: "Core/Theme/Models",
            fileName: "AppAccessibilityIDs.swift",
            kind: .modified,
            addedLines: 21,
            deletedLines: 2
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra09,
            directoryPath: "agentic-factoryTests/Features/AgentChanges/ViewModels",
            fileName: "AgentChangesViewModelTests.swift",
            kind: .added,
            addedLines: 148
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra10,
            directoryPath: "agentic-factoryTests/Features/AgentChanges/ViewModels",
            fileName: "LegacyChangesPlaceholderTests.swift",
            kind: .deleted,
            deletedLines: 41
        )
    ]

    /// Унифицированная модель капсульной сортировки, фильтрации и скролл-маски вкладки (`DRY`).
    public let tabViewModel: InspectorTabFeatureViewModel<AgentChangeKind>

    /// Пользовательский (переопределённый или динамически накопленный) список изменённых файлов.
    /// Если `nil`, возвращается демонстрационный набор `defaultSampleFiles()` (10 файлов в 4 папках).
    private var customFiles: [AgentChangedFileItem]?

    /// Состояние раскрытия/сворачивания папок по ключу `directoryPath` (по умолчанию все папки открыты).
    private var directoryExpansionState = InspectorGroupExpansionState<String>()

    /// Полный упорядоченный список всех отслеживаемых изменённых файлов.
    public var files: [AgentChangedFileItem] {
        customFiles ?? Self.defaultSampleFiles()
    }

    /// Отфильтрованный плоский список изменённых файлов согласно активному фильтру в капсуле (`All`, `Added`, `Modified`, `Deleted`).
    public var filteredFiles: [AgentChangedFileItem] {
        tabViewModel.filterItems(files)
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
        self.customFiles = initialFiles
    }

    // MARK: - Управление раскрытием папок (по умолчанию все папки открыты)

    /// Возвращает `true`, если карточка папки `directoryPath` раскрыта (по умолчанию все папки открыты).
    public func isDirectoryExpanded(_ directoryPath: String) -> Bool {
        let normalized = InspectorFileSyntaxTokens.normalizeDirectoryPath(directoryPath)
        return directoryExpansionState.isExpanded(normalized)
    }

    /// Переключает состояние раскрытия/сворачивания папки `directoryPath` при клике по её шапке.
    public func toggleDirectory(_ directoryPath: String) {
        let normalized = InspectorFileSyntaxTokens.normalizeDirectoryPath(directoryPath)
        directoryExpansionState.toggle(normalized)
    }

    /// Раскрывает все папки рабочей области (возвращает к состоянию по умолчанию).
    public func expandAllDirectories() {
        directoryExpansionState.expandAll()
    }

    // MARK: - Управление потоком изменённых файлов

    /// Заменяет текущий список изменённых файлов новым массивом.
    public func setFiles(_ newFiles: [AgentChangedFileItem]) {
        customFiles = newFiles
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
            customFiles = current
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
        customFiles = current
        return created
    }

    /// Сбрасывает список изменённых файлов и состояние раскрытия папок к значениям по умолчанию.
    public func resetToDefaultFiles() {
        customFiles = nil
        directoryExpansionState.expandAll()
        tabViewModel.resetScrollFadeState()
    }

    // MARK: - Accessibility IDs для XCUITest

    /// Формирует стабильный идентификатор доступности (`accessibilityIdentifier`) для шапки карточки папки.
    public func directoryHeaderAccessibilityID(for directoryPath: String) -> String {
        let normalized = InspectorFileSyntaxTokens.normalizeDirectoryPath(directoryPath)
        return "\(AppAccessibilityIDs.inspectorChangesDirectoryHeaderPrefix)\(normalized)"
    }

    /// Формирует стабильный идентификатор доступности (`accessibilityIdentifier`) для строки файла (`DRY` через `resolveRowAccessibilityID`).
    public func rowAccessibilityID(for item: AgentChangedFileItem) -> String {
        resolveRowAccessibilityID(for: item, primarySampleIDs: DefaultSampleIDs.primarySampleIDs)
    }

    /// Возвращает демонстрационный стартовый набор из 10 изменённых файлов в 4 папках рабочей области.
    public static func defaultSampleFiles() -> [AgentChangedFileItem] {
        defaultSampleBlueprints
    }
}
