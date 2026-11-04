//
//  AgentArtifactsViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/AgentArtifacts/ViewModels
//  Изолированная ViewModel вкладки артефактов ИИ-агента: хранение, фильтрация по категориям и группировка (Clean Architecture / @Observable / SOLID / DRY)
//

import Foundation
import Observation

/// Изолированная ViewModel фичи `Features/AgentArtifacts`.
/// Управляет потоком файлов-артефактов, делегирует сортировку/фильтрацию, скролл-маску и раскрытие групп категорий
/// через `InspectorCollapsibleGroupTabViewModelDelegating` (`100% DRY`).
@Observable
@MainActor
public final class AgentArtifactsViewModel: InspectorCollapsibleGroupTabViewModelDelegating {
    public typealias Item = AgentArtifactItem
    public typealias GroupKey = AgentArtifactKind

    public static var primarySampleIDs: Set<UUID> {
        AgentArtifactSampleCatalog.primarySampleIDs
    }

    public static func makeDefaultSampleItems() -> [AgentArtifactItem] {
        []
    }

    /// Базовая обобщённая ViewModel вкладки инспектора (капсула сортировки + `scrollFadeState`).
    public let tabViewModel: InspectorTabFeatureViewModel<AgentArtifactKind>

    /// Пользовательский (переопределённый или динамически накопленный) список артефактов.
    /// По умолчанию в рантайме пуст (`makeDefaultSampleItems() == []`, `AC-1`). Для `#Preview` и тестов используется `defaultSampleItems()`.
    public var customItemsStorage: [AgentArtifactItem]?

    /// Состояние раскрытия/сворачивания категорий артефактов (по умолчанию все категории раскрыты).
    public var groupExpansionState = InspectorGroupExpansionState<AgentArtifactKind>()

    /// Колбэк изменения состояния раскрытия/сворачивания категорий для сохранения в слепок сессии (`AC-4`).
    public var onGroupExpansionChanged: (() -> Void)?

    /// Идентификатор выбранного артефакта для подсветки строки и внешних действий.
    public private(set) var selectedArtifactID: UUID?

    /// Замыкание выбора строки артефакта.
    @ObservationIgnored public var onArtifactSelected: ((AgentArtifactItem) -> Void)?

    /// Замыкание открытия артефакта в Finder.
    @ObservationIgnored public var onRevealArtifactInFinder: ((String) -> Void)?

    /// Замыкание копирования пути к артефакту в буфер обмена.
    @ObservationIgnored public var onCopyArtifactPath: ((String) -> Void)?

    /// Полный упорядоченный список всех файлов-артефактов текущей сессии.
    public var items: [AgentArtifactItem] {
        streamItems
    }

    /// Отфильтрованный плоский список файлов-артефактов по активному критерию сортировки (`All` либо выбранный `AgentArtifactKind`).
    public var filteredItems: [AgentArtifactItem] {
        filteredStreamItems
    }

    /// Упорядоченный список непустых групп категорий артефактов (`Plans` -> `Walkthroughs` -> `Images` -> `Attached Files`)
    /// с алфавитной сортировкой файлов `A -> Z` внутри каждой категории.
    public var filteredGroups: [AgentArtifactCategoryGroup] {
        let groupedByKind = Dictionary(grouping: filteredItems, by: \.kind)
        return AgentArtifactKind.allCases.compactMap { kind in
            guard let kindItems = groupedByKind[kind], !kindItems.isEmpty else {
                return nil
            }
            return AgentArtifactCategoryGroup(
                kind: kind,
                items: AgentArtifactItem.sortDeterministically(kindItems)
            )
        }
    }

    public init(
        criteria: [AgentArtifactKind] = Array(AgentArtifactKind.allCases),
        resetAccessibilityID: String? = nil,
        sortBarAccessibilityID: String? = nil,
        contentAccessibilityID: String? = nil,
        pickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        initialCriterion: AgentArtifactKind? = nil,
        items: [AgentArtifactItem]? = nil,
        onSortChanged: ((AppSortOption<AgentArtifactKind>) -> Void)? = nil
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
        self.customItemsStorage = items
    }

    // MARK: - Раскрытие и сворачивание групп категорий

    /// Возвращает `true`, если группа категории `kind` в данный момент раскрыта (по умолчанию все 4 категории открыты).
    public func isCategoryExpanded(_ kind: AgentArtifactKind) -> Bool {
        isGroupExpanded(kind)
    }

    /// Переключает состояние раскрытия группы категории `kind` по клику на её шапку.
    public func toggleCategory(_ kind: AgentArtifactKind) {
        toggleGroup(kind)
    }

    /// Раскрывает все категории артефактов.
    public func expandAllCategories() {
        expandAllGroups()
    }

    // MARK: - Выбор и внешние действия над артефактами

    /// Выбирает артефакт в списке и уведомляет внешний координатор.
    public func selectArtifact(_ item: AgentArtifactItem) {
        selectedArtifactID = item.id
        onArtifactSelected?(item)
    }

    /// Открывает файл артефакта в системном Finder (если путь задан).
    public func revealInFinder(_ item: AgentArtifactItem) {
        guard let path = item.artifactFilePath?.trimmedNonEmpty else { return }
        onRevealArtifactInFinder?(path)
    }

    /// Копирует путь к файлу артефакта в системный буфер обмена (если путь задан).
    public func copyPath(_ item: AgentArtifactItem) {
        guard let path = item.artifactFilePath?.trimmedNonEmpty else { return }
        onCopyArtifactPath?(path)
    }

    /// Полностью синхронизирует список артефактов с состоянием активной runtime-сессии,
    /// сохраняя идентификаторы и выделение при совпадении `runtimeIdentityKey`.
    public func replaceWithRuntimeArtifacts(_ runtimeItems: [AgentArtifactItem]) {
        replaceWithRuntimeItems(AgentArtifactItem.sortDeterministically(runtimeItems), selectedItemID: &selectedArtifactID)
    }

    /// Очищает все артефакты текущей сессии и сбрасывает выделение.
    public func clearAll() {
        selectedArtifactID = nil
        customItemsStorage = []
    }

    // MARK: - Мутации списка артефактов

    /// Полностью заменяет список артефактов.
    public func setItems(_ newItems: [AgentArtifactItem]) {
        replaceStreamItems(newItems)
    }

    /// Добавляет или обновляет файл-артефакт по паре `(kind, fileName)`.
    /// Возвращает созданный/обновлённый элемент или `nil`, если `fileName` после очистки пуст.
    @discardableResult
    public func upsertItem(
        fileName: String,
        kind: AgentArtifactKind,
        actorTag: AgentActorTag = .mainAgent,
        artifactFilePath: String? = nil,
        byteCount: Int = 0,
        sha256Hex: String? = nil,
        timestamp: Date = Date()
    ) -> AgentArtifactItem? {
        let normalizedName = InspectorFileSyntaxTokens.normalizeFileName(fileName)
        guard !normalizedName.isEmpty else {
            return nil
        }

        let candidate = AgentArtifactItem(
            fileName: normalizedName,
            kind: kind,
            timestamp: timestamp,
            actorTag: actorTag,
            artifactFilePath: artifactFilePath,
            byteCount: byteCount,
            sha256Hex: sha256Hex
        )

        var current = items
        if let existingIndex = current.firstIndex(where: { $0.runtimeIdentityKey == candidate.runtimeIdentityKey }) {
            let updated = current[existingIndex].mergingRuntimeState(from: candidate)
            current[existingIndex] = updated
            customItemsStorage = current
            return updated
        }

        current.append(candidate)
        customItemsStorage = current
        return candidate
    }

    /// Сбрасывает список артефактов к демонстрационному набору по умолчанию и раскрывает все категории.
    public func resetToDefaultItems() {
        selectedArtifactID = nil
        resetCollapsibleStreamToDefaults()
    }

    // MARK: - Accessibility IDs

    /// Стабильный идентификатор шапки группы категории артефактов.
    public func groupHeaderAccessibilityID(for group: AgentArtifactCategoryGroup) -> String {
        group.kind.groupHeaderAccessibilityID
    }

    /// Возвращает демонстрационный стартовый набор из 8 файлов-артефактов по 4 категориям.
    public static func defaultSampleItems() -> [AgentArtifactItem] {
        AgentArtifactSampleCatalog.makeDefaultItems()
    }
}
