//
//  AgentArtifactsViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/AgentArtifacts/ViewModels
//  Изолированная ViewModel вкладки артефактов ИИ-агента: хранение, фильтрация по категориям и группировка (Clean Architecture / @Observable / SOLID / DRY)
//

import Foundation
import Observation

/// Изолированная ViewModel фичи `Features/AgentArtifacts`.
/// Управляет потоком файлов-артефактов, делегирует сортировку/фильтрацию и скролл-маску в `InspectorTabFeatureViewModel<AgentArtifactKind>`
/// через `InspectorTabViewModelDelegating` и хранит состояние раскрытия групп категорий через общий `InspectorGroupExpansionState<AgentArtifactKind>` (`100% DRY`).
@Observable
@MainActor
public final class AgentArtifactsViewModel: InspectorTabViewModelDelegating {
    // MARK: - Стабильные идентификаторы демонстрационных артефактов (8 файлов по всем 4 категориям)
    private enum DefaultSampleIDs {
        static let planPrimary = UUID(uuidString: "00000000-0000-0000-0003-000000000001") ?? UUID()
        static let planSecondary = UUID(uuidString: "00000000-0000-0000-0003-000000000002") ?? UUID()
        static let walkthroughPrimary = UUID(uuidString: "00000000-0000-0000-0003-000000000003") ?? UUID()
        static let walkthroughSecondary = UUID(uuidString: "00000000-0000-0000-0003-000000000004") ?? UUID()
        static let imagePrimary = UUID(uuidString: "00000000-0000-0000-0003-000000000005") ?? UUID()
        static let imageSecondary = UUID(uuidString: "00000000-0000-0000-0003-000000000006") ?? UUID()
        static let attachmentPrimary = UUID(uuidString: "00000000-0000-0000-0003-000000000007") ?? UUID()
        static let attachmentSecondary = UUID(uuidString: "00000000-0000-0000-0003-000000000008") ?? UUID()

        static let primarySampleIDs: Set<UUID> = [
            planPrimary,
            walkthroughPrimary,
            imagePrimary,
            attachmentPrimary
        ]
    }

    /// Демонстрационный набор из 8 файлов-артефактов (по 2 в каждой из 4 категорий: `Plans`, `Walkthroughs`, `Images`, `Attached Files`).
    private static let defaultSampleBlueprints: [AgentArtifactItem] = [
        AgentArtifactItem(
            id: DefaultSampleIDs.planPrimary,
            fileName: "implementation_plan.md",
            kind: .plan
        ),
        AgentArtifactItem(
            id: DefaultSampleIDs.planSecondary,
            fileName: "inspector_architecture_spec.md",
            kind: .plan
        ),
        AgentArtifactItem(
            id: DefaultSampleIDs.walkthroughPrimary,
            fileName: "walkthrough.md",
            kind: .walkthrough
        ),
        AgentArtifactItem(
            id: DefaultSampleIDs.walkthroughSecondary,
            fileName: "verification_report.md",
            kind: .walkthrough
        ),
        AgentArtifactItem(
            id: DefaultSampleIDs.imagePrimary,
            fileName: "inspector_artifacts_mockup.png",
            kind: .image
        ),
        AgentArtifactItem(
            id: DefaultSampleIDs.imageSecondary,
            fileName: "warm_graphite_palette_preview.webp",
            kind: .image
        ),
        AgentArtifactItem(
            id: DefaultSampleIDs.attachmentPrimary,
            fileName: "mcp_server_schema.json",
            kind: .attachment
        ),
        AgentArtifactItem(
            id: DefaultSampleIDs.attachmentSecondary,
            fileName: "session_context_snapshot.patch",
            kind: .attachment
        )
    ]

    /// Базовая обобщённая ViewModel вкладки инспектора (капсула сортировки + `scrollFadeState`).
    public let tabViewModel: InspectorTabFeatureViewModel<AgentArtifactKind>

    /// Пользовательский (переопределённый или динамически накопленный) список артефактов.
    /// Если `nil`, возвращается демонстрационный набор `defaultSampleItems()` (8 файлов в 4 категориях).
    private var customItems: [AgentArtifactItem]?

    /// Полный упорядоченный список всех файлов-артефактов текущей сессии.
    public var items: [AgentArtifactItem] {
        customItems ?? Self.defaultSampleItems()
    }

    /// Состояние раскрытия/сворачивания категорий артефактов (по умолчанию все категории раскрыты).
    private var groupExpansionState = InspectorGroupExpansionState<AgentArtifactKind>()

    /// Отфильтрованный плоский список файлов-артефактов по активному критерию сортировки (`All` либо выбранный `AgentArtifactKind`).
    public var filteredItems: [AgentArtifactItem] {
        tabViewModel.filterItems(items)
    }

    /// Упорядоченный список непустых групп категорий артефактов (`Plans` -> `Walkthroughs` -> `Images` -> `Attached Files`)
    /// с учётом активного фильтра в верхней капсуле сортировки.
    public var filteredGroups: [AgentArtifactCategoryGroup] {
        let groupedByKind = Dictionary(grouping: filteredItems, by: \.kind)
        return AgentArtifactKind.allCases.compactMap { kind in
            guard let kindItems = groupedByKind[kind], !kindItems.isEmpty else {
                return nil
            }
            return AgentArtifactCategoryGroup(kind: kind, items: kindItems)
        }
    }

    public init(
        criteria: [AgentArtifactKind] = Array(AgentArtifactKind.allCases),
        resetAccessibilityID: String? = nil,
        sortBarAccessibilityID: String? = nil,
        contentAccessibilityID: String? = nil,
        pickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        initialCriterion: AgentArtifactKind? = nil,
        initialItems: [AgentArtifactItem]? = nil,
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
        self.customItems = initialItems
    }

    // MARK: - Раскрытие и сворачивание групп категорий

    /// Возвращает `true`, если группа категории `kind` в данный момент раскрыта (по умолчанию все 4 категории открыты).
    public func isCategoryExpanded(_ kind: AgentArtifactKind) -> Bool {
        groupExpansionState.isExpanded(kind)
    }

    /// Переключает состояние раскрытия группы категории `kind` по клику на её шапку.
    public func toggleCategory(_ kind: AgentArtifactKind) {
        groupExpansionState.toggle(kind)
    }

    /// Раскрывает все категории артефактов.
    public func expandAllCategories() {
        groupExpansionState.expandAll()
    }

    // MARK: - Мутации списка артефактов

    /// Полностью заменяет список артефактов.
    public func setItems(_ newItems: [AgentArtifactItem]) {
        customItems = newItems
    }

    /// Добавляет или обновляет файл-артефакт по паре `(kind, fileName)`.
    /// Возвращает созданный/обновлённый элемент или `nil`, если `fileName` после очистки пуст.
    @discardableResult
    public func upsertItem(
        fileName: String,
        kind: AgentArtifactKind,
        timestamp: Date = Date()
    ) -> AgentArtifactItem? {
        let normalizedName = InspectorFileSyntaxTokens.normalizeFileName(fileName)
        guard !normalizedName.isEmpty else {
            return nil
        }

        var current = items
        if let existingIndex = current.firstIndex(where: {
            $0.kind == kind && $0.fileName == normalizedName
        }) {
            let updated = AgentArtifactItem(
                id: current[existingIndex].id,
                fileName: normalizedName,
                kind: kind,
                timestamp: timestamp
            )
            current[existingIndex] = updated
            customItems = current
            return updated
        }

        let created = AgentArtifactItem(
            fileName: normalizedName,
            kind: kind,
            timestamp: timestamp
        )
        current.append(created)
        customItems = current
        return created
    }

    /// Сбрасывает список артефактов к демонстрационному набору по умолчанию и раскрывает все категории.
    public func resetToDefaultItems() {
        customItems = nil
        groupExpansionState.expandAll()
        tabViewModel.resetScrollFadeState()
    }

    // MARK: - Accessibility IDs

    /// Стабильный идентификатор шапки группы категории артефактов.
    public func groupHeaderAccessibilityID(for group: AgentArtifactCategoryGroup) -> String {
        group.kind.groupHeaderAccessibilityID
    }

    /// Стабильный идентификатор строки файла-артефакта: для первичных демо-записей возвращает канонический ID критерия,
    /// для остальных — с префиксом `inspector.artifacts.row.`.
    public func rowAccessibilityID(for item: AgentArtifactItem) -> String {
        resolveRowAccessibilityID(
            for: item,
            primarySampleIDs: DefaultSampleIDs.primarySampleIDs
        )
    }

    /// Возвращает демонстрационный стартовый набор из 8 файлов-артефактов по 4 категориям.
    public static func defaultSampleItems() -> [AgentArtifactItem] {
        defaultSampleBlueprints
    }
}
