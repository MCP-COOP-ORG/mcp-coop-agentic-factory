//
//  AgentChangesViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/ViewModels
//  Изолированная ViewModel фичи отслеживания изменённых файлов ИИ-агента (AgentChanges): группировка по папкам рабочей области, раскрытие папок по умолчанию, фильтрация по статусам и скролл-маска (SOLID / SRP / DRY / @Observable)
//

import Foundation
import Observation

/// Изолированная ViewModel фичи отслеживания изменённых файлов ИИ-агента (`Features/AgentChanges`),
/// встраиваемая во вкладку `Changes` панели инспектора (`InspectorView`).
/// Делегирует управление капсульной сортировкой и скролл-маской в `InspectorTabFeatureViewModel<AgentChangeKind>`
/// через `InspectorTabViewModelDelegating` (Zero Boilerplate / 100% DRY).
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

    /// Демонстрационный набор из 10 изменённых файлов в 4 папках проекта с разными типами иконок Xcode и статусами (`.added`, `.modified`, `.deleted`).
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
            id: DefaultSampleIDs.extra05,
            directoryPath: "Core/Theme/Models",
            fileName: "AppDesignTokens.swift",
            kind: .modified,
            addedLines: 14,
            deletedLines: 2
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra06,
            directoryPath: "Core/Theme/Models",
            fileName: "Localizable.xcstrings",
            kind: .modified,
            addedLines: 22,
            deletedLines: 4
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra07,
            directoryPath: "Core/Theme/Models",
            fileName: "LegacyDiffPalette.json",
            kind: .deleted,
            deletedLines: 41
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra08,
            directoryPath: "agentic-factoryTests/Features/AgentChanges/ViewModels",
            fileName: "AgentChangesViewModelTests.swift",
            kind: .added,
            addedLines: 148
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra09,
            directoryPath: "agentic-factoryTests/Features/AgentChanges/ViewModels",
            fileName: "mod-feature-agent-changes.md",
            kind: .modified,
            addedLines: 36,
            deletedLines: 5
        ),
        AgentChangedFileItem(
            id: DefaultSampleIDs.extra10,
            directoryPath: "agentic-factoryTests/Features/AgentChanges/ViewModels",
            fileName: "DeprecatedInspectorTests.swift",
            kind: .deleted,
            deletedLines: 53
        )
    ]

    /// Унифицированная модель капсульной сортировки, фильтрации и скролл-маски вкладки (`DRY`).
    public let tabViewModel: InspectorTabFeatureViewModel<AgentChangeKind>

    /// Пользовательский (переопределённый или динамически обновлённый) список изменённых файлов.
    /// Если `nil`, отображается стартовый демонстрационный набор из 10 файлов в 4 папках рабочей области.
    private var customFiles: [AgentChangedFileItem]?

    /// Множество идентификаторов (`directoryPath`) свёрнутых папок.
    /// По умолчанию пустое — все папки открыты на старте (`isDirectoryExpanded == true`).
    private var collapsedDirectoryPaths: Set<String> = []

    /// Полный упорядоченный список изменённых файлов рабочей области.
    public var files: [AgentChangedFileItem] {
        customFiles ?? Self.defaultSampleFiles()
    }

    /// Отфильтрованный список изменённых файлов согласно активному фильтру в верхней капсуле (`All`, `Added`, `Modified`, `Deleted`).
    public var filteredFiles: [AgentChangedFileItem] {
        tabViewModel.filterItems(files)
    }

    /// Сгруппированные по папкам рабочей области карточки изменённых файлов с учётом активного фильтра.
    /// Пустые папки (в которых нет файлов выбранного статуса) автоматически скрываются, порядок папок сохраняется.
    public var filteredGroups: [AgentChangeDirectoryGroup] {
        Self.groupByDirectory(filteredFiles)
    }

    public init(
        criteria: [AgentChangeKind] = Array(AgentChangeKind.allCases),
        resetAccessibilityID: String? = nil,
        sortBarAccessibilityID: String? = nil,
        contentAccessibilityID: String? = nil,
        pickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        initialCriterion: AgentChangeKind? = nil,
        initialFiles: [AgentChangedFileItem]? = nil
    ) {
        self.tabViewModel = InspectorTabFeatureViewModel(
            criteria: criteria,
            resetAccessibilityID: resetAccessibilityID,
            sortBarAccessibilityID: sortBarAccessibilityID,
            contentAccessibilityID: contentAccessibilityID,
            pickerConfig: pickerConfig,
            initialCriterion: initialCriterion
        )
        self.customFiles = initialFiles
    }

    // MARK: - Управление раскрытием папок (по умолчанию все папки открыты)

    /// Проверяет, раскрыта ли указанная папка (`true` по умолчанию для всех папок).
    public func isDirectoryExpanded(_ directoryPath: String) -> Bool {
        let normalized = AgentChangedFileItem.normalizeDirectoryPath(directoryPath)
        return !collapsedDirectoryPaths.contains(normalized)
    }

    /// Переключает состояние свёрнутости/развёрнутости папки по клику на её заголовок.
    public func toggleDirectory(_ directoryPath: String) {
        let normalized = AgentChangedFileItem.normalizeDirectoryPath(directoryPath)
        if collapsedDirectoryPaths.contains(normalized) {
            collapsedDirectoryPaths.remove(normalized)
        } else {
            collapsedDirectoryPaths.insert(normalized)
        }
    }

    /// Разворачивает все папки в списке изменений.
    public func expandAllDirectories() {
        collapsedDirectoryPaths.removeAll()
    }

    // MARK: - Управление потоком изменённых файлов

    /// Заменяет текущий список изменённых файлов на переданный массив.
    public func setFiles(_ newFiles: [AgentChangedFileItem]) {
        customFiles = newFiles
    }

    /// Добавляет или обновляет запись изменённого файла в рабочей области.
    @discardableResult
    public func upsertFile(
        directoryPath: String,
        fileName: String,
        kind: AgentChangeKind,
        addedLines: Int = 0,
        deletedLines: Int = 0
    ) -> AgentChangedFileItem? {
        guard let sanitizedFileName = fileName.trimmedNonEmpty else {
            return nil
        }
        let normalizedDirectory = AgentChangedFileItem.normalizeDirectoryPath(directoryPath)
        var current = files
        if let existingIndex = current.firstIndex(where: {
            $0.directoryPath == normalizedDirectory && $0.fileName == sanitizedFileName
        }) {
            let updated = AgentChangedFileItem(
                id: current[existingIndex].id,
                directoryPath: normalizedDirectory,
                fileName: sanitizedFileName,
                kind: kind,
                addedLines: addedLines,
                deletedLines: deletedLines
            )
            current[existingIndex] = updated
            customFiles = current
            return updated
        } else {
            let item = AgentChangedFileItem(
                directoryPath: normalizedDirectory,
                fileName: sanitizedFileName,
                kind: kind,
                addedLines: addedLines,
                deletedLines: deletedLines
            )
            current.append(item)
            customFiles = current
            return item
        }
    }

    /// Сбрасывает список изменённых файлов к демонстрационному набору по умолчанию и разворачивает все папки.
    public func resetToDefaultFiles() {
        customFiles = nil
        collapsedDirectoryPaths.removeAll()
        tabViewModel.resetScrollFadeState()
    }

    // MARK: - Идентификаторы доступности (Accessibility IDs)

    /// Возвращает стабильный идентификатор доступности заголовка карточки папки.
    public func directoryHeaderAccessibilityID(for directoryPath: String) -> String {
        let normalized = AgentChangedFileItem.normalizeDirectoryPath(directoryPath)
        return AppAccessibilityIDs.inspectorChangesDirectoryHeaderPrefix + normalized
    }

    /// Возвращает стабильный идентификатор доступности строки изменённого файла (`DRY` через `resolveRowAccessibilityID`).
    public func rowAccessibilityID(for item: AgentChangedFileItem) -> String {
        resolveRowAccessibilityID(for: item, primarySampleIDs: DefaultSampleIDs.primarySampleIDs)
    }

    // MARK: - Группировка и демонстрационные данные

    /// Группирует плоский массив изменённых файлов по относительному пути папки с сохранением порядка первого появления папки.
    public static func groupByDirectory(_ items: [AgentChangedFileItem]) -> [AgentChangeDirectoryGroup] {
        var orderedPaths: [String] = []
        var filesByPath: [String: [AgentChangedFileItem]] = [:]

        for item in items {
            if filesByPath[item.directoryPath] == nil {
                orderedPaths.append(item.directoryPath)
                filesByPath[item.directoryPath] = [item]
            } else {
                filesByPath[item.directoryPath]?.append(item)
            }
        }

        return orderedPaths.compactMap { path in
            guard let groupFiles = filesByPath[path], !groupFiles.isEmpty else {
                return nil
            }
            return AgentChangeDirectoryGroup(directoryPath: path, files: groupFiles)
        }
    }

    /// Возвращает стартовый демонстрационный набор из 10 изменённых файлов в 4 папках рабочей области.
    public static func defaultSampleFiles() -> [AgentChangedFileItem] {
        defaultSampleBlueprints
    }
}
