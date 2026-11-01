//
//  InfoTileDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели и стейт-машина универсальной информационной плитки (Agents, Hooks, Skills, MCP, Models, Context): синтаксические токены, режим закрепления (Pin), верхний/нижний слоты, текстовые теги с тултипами и динамическая сортировка с заморозкой при Drag-and-Drop без зависимости от SwiftUI (Clean Architecture / SOLID / DRY / Zero Magic)
//

import Foundation

// MARK: - Синтаксические токены форматирования плитки (Single Source of Truth)
/// Единые синтаксические токены форматирования кода сущности, текстовых тегов и списков в тултипе (Zero Magic Strings в Domain и Core).
nonisolated public enum InfoTileSyntaxTokens: Sendable {
    public static let codeOpeningBracket = "["
    public static let codeClosingBracket = "]"
    public static let tagCountOpeningParenthesis = "("
    public static let tagCountClosingParenthesis = ")"
    public static let tagValueColon = ":"
    public static let tagSeparator = "·"
    public static let tooltipBulletPrefix = "• "
    public static let tooltipLineSeparator = "\n"

    /// Нормализует короткий код сущности в формат `[CODE]` (`MA` -> `[MA]`, `[MCP]` -> `[MCP]`).
    public static func formatBracketedCode(_ rawCode: String) -> String {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ""
        }
        let withoutLeading = trimmed.hasPrefix(codeOpeningBracket)
            ? String(trimmed.dropFirst(codeOpeningBracket.count))
            : trimmed
        let core = withoutLeading.hasSuffix(codeClosingBracket)
            ? String(withoutLeading.dropLast(codeClosingBracket.count))
            : withoutLeading
        let cleanCore = core.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanCore.isEmpty else {
            return ""
        }
        return "\(codeOpeningBracket)\(cleanCore)\(codeClosingBracket)"
    }

    /// Форматирует чисто текстовый тег второй строки: `"Skills (3)"`, `"Tokens: 128K"` или `"Flutter"`.
    public static func formatTagText(
        label: String,
        count: Int? = nil,
        valueText: String? = nil
    ) -> String {
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if let valueText {
            let cleanValue = valueText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanValue.isEmpty {
                return "\(cleanLabel)\(tagValueColon) \(cleanValue)"
            }
        }
        if let count {
            return "\(cleanLabel) \(tagCountOpeningParenthesis)\(max(0, count))\(tagCountClosingParenthesis)"
        }
        return cleanLabel
    }

    /// Формирует многострочный текст нативного тултипа из списка элементов тега (`• Item 1\n• Item 2`).
    public static func formatTooltipList(_ items: [String]) -> String? {
        let nonEmpty = items
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else {
            return nil
        }
        return nonEmpty
            .map { "\(tooltipBulletPrefix)\($0)" }
            .joined(separator: tooltipLineSeparator)
    }
}

// MARK: - Режим закрепления плитки в списке (Pin Mode - AC-5)
/// Режим управления булавкой закрепления (`Pin`) в левой рельсе плитки.
nonisolated public enum InfoTilePinMode: Sendable, Equatable, Hashable {
    /// Плитка не использует булавку (только точки захвата Drag-and-Drop).
    case none
    /// Жёстко закреплённая наверху плитка с заблокированной булавкой (например, `[MA]` Main Agent всегда первый в списке `Agents`).
    case pinnedLocked
    /// Пользовательская булавка, которую можно включать и выключать кликом.
    case configurable(isPinned: Bool)

    /// Признак того, что плитка в данный момент закреплена в верхней зоне списка.
    public var isPinned: Bool {
        switch self {
        case .none:
            return false
        case .pinnedLocked:
            return true
        case let .configurable(isPinned):
            return isPinned
        }
    }

    /// Признак жёсткой блокировки позиции (нельзя открепить и нельзя сдвинуть ниже через Drag-and-Drop).
    public var isLocked: Bool {
        if case .pinnedLocked = self {
            return true
        }
        return false
    }

    /// Признак того, что пользователь может кликнуть по булавке для переключения `isPinned`.
    public var isInteractive: Bool {
        if case .configurable = self {
            return true
        }
        return false
    }

    /// Отображается ли иконка булавки в левой рельсе управления.
    public var showsPinControl: Bool {
        switch self {
        case .none:
            return false
        case .pinnedLocked, .configurable:
            return true
        }
    }

    /// Переключает состояние булавки, если режим `.configurable`; для `.pinnedLocked` и `.none` возвращает текущее состояние.
    public func toggled() -> InfoTilePinMode {
        switch self {
        case .none, .pinnedLocked:
            return self
        case let .configurable(isPinned):
            return .configurable(isPinned: !isPinned)
        }
    }
}

// MARK: - Правый верхний слот плитки (Top-Right Accessory - AC-1, AC-7)
/// Конфигурация правого верхнего слота в первом ряду плитки.
nonisolated public enum InfoTileTopAccessory: Sendable, Equatable, Hashable {
    /// Слот скрыт.
    case none
    /// Индикатор активности: всегда видимый кружок (`AC-7`), вокруг которого при `isSpinning == true` вращается дуга загрузки, а внутри опционально отображается число (например, количество активных саб-агентов у `[MA]`).
    case activityRing(activeCount: Int? = nil, isSpinning: Bool = false)
    /// Произвольная иконка действия или статуса (например, `+`, `checkmark`, `bolt.fill`), задаваемая через имя SF Symbol.
    case icon(systemName: String)
}

// MARK: - Правый нижний слот плитки (Bottom-Right Accessory - AC-8)
/// Конфигурация правого нижнего слота во втором ряду плитки (под верхним индикатором).
nonisolated public enum InfoTileBottomAccessory: Sendable, Equatable, Hashable {
    /// Слот скрыт.
    case none
    /// Кнопка `i` (`info.circle`) для вызова попапа с расширенной информацией о плитке.
    case info
    /// Произвольная кастомная иконка действия во втором ряду.
    case icon(systemName: String)
}

// MARK: - Элемент текстового тега второй строки (Plain-Text Tag Item - AC-8)
/// Чисто текстовый тег второй строки плитки (без рамок и капсул) с индивидуальным нативным тултипом списка входящих элементов.
nonisolated public struct InfoTileTagItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    /// Название категории или технологии (например, `"Skills"`, `"MCP"`, `"Hooks"`, `"Tokens"`).
    public let label: String
    /// Опциональное количество элементов в категории (например, `3` -> `"Skills (3)"`).
    public let count: Int?
    /// Опциональное строковое значение (например, `"128K"` -> `"Tokens: 128K"`).
    public let valueText: String?
    /// Детальный список элементов для отображения в нативном тултипе при наведении курсора на этот тег.
    public let detailItems: [String]

    public init(
        id: String,
        label: String,
        count: Int? = nil,
        valueText: String? = nil,
        detailItems: [String] = []
    ) {
        self.id = id
        self.label = label
        self.count = count.map { max(0, $0) }
        self.valueText = valueText
        self.detailItems = detailItems
    }

    /// Отформатированная строка тега для отображения во втором ряду плитки без внутренних таблеток.
    public var formattedText: String {
        InfoTileSyntaxTokens.formatTagText(
            label: label,
            count: count,
            valueText: valueText
        )
    }

    /// Текст нативного тултипа со списком входящих элементов (например, конкретных скиллов, скриптов хука или команд MCP).
    public var tooltipText: String? {
        InfoTileSyntaxTokens.formatTooltipList(detailItems)
    }
}

// MARK: - Универсальный доменный контракт плитки (InfoTilePresentable)
/// Доменный контракт любой сущности, которая отображается универсальной плиткой и управляется списком `InfoTileListState`.
nonisolated public protocol InfoTilePresentable: Identifiable, Sendable, Equatable where ID: Hashable & Sendable {
    /// Короткий код сущности в квадратных скобках (`[MA]`, `[SA-1]`, `[MCP]`, `[HOOK]`, `[SKILL]`, `[LLM]`).
    var codeBadge: String? { get }
    /// Полное название сущности (`Orchestrator`, `Flutter`, `Claude 3.7 Sonnet`, `Pre-Commit Lint`).
    var title: String { get }
    /// Режим закрепления плитки (`.none`, `.pinnedLocked`, `.configurable(isPinned:)`).
    var pinMode: InfoTilePinMode { get }
    /// Флаг текущей активности сущности в рантайме (при `true` незакреплённая плитка автоматически всплывает наверх незакреплённой зоны).
    var isActive: Bool { get }
    /// Правый верхний слот (кружок загрузки с опциональной цифрой или кастомная иконка).
    var topAccessory: InfoTileTopAccessory { get }
    /// Правый нижний слот под спиннером (кнопка `i` для попапа с инфой или кастомная иконка).
    var bottomAccessory: InfoTileBottomAccessory { get }
    /// Список текстовых тегов второй строки (от 1 до бесконечности, с авто-переносом и тултипами).
    var tags: [InfoTileTagItem] { get }

    /// Возвращает копию сущности с обновлённым режимом закрепления (`pinMode`).
    func withPinMode(_ newPinMode: InfoTilePinMode) -> Self
    /// Возвращает копию сущности с обновлённым статусом активности и верхним слотом.
    func withActivity(isActive: Bool, topAccessory: InfoTileTopAccessory?) -> Self
}

// MARK: - Универсальная доменная сущность плитки (InfoTileEntity)
/// Готовая универсальная доменная модель плитки для использования в `Agents`, `Hooks`, `Skills`, `MCP`, `Models` и `Context` без дублирования структур (100% DRY).
nonisolated public struct InfoTileEntity: InfoTilePresentable, Hashable {
    public let id: String
    public let codeBadge: String?
    public let title: String
    public let pinMode: InfoTilePinMode
    public let isActive: Bool
    public let topAccessory: InfoTileTopAccessory
    public let bottomAccessory: InfoTileBottomAccessory
    public let tags: [InfoTileTagItem]

    public init(
        id: String,
        codeBadge: String? = nil,
        title: String,
        pinMode: InfoTilePinMode = .configurable(isPinned: false),
        isActive: Bool = false,
        topAccessory: InfoTileTopAccessory = .activityRing(activeCount: nil, isSpinning: false),
        bottomAccessory: InfoTileBottomAccessory = .info,
        tags: [InfoTileTagItem]
    ) {
        self.id = id
        self.codeBadge = codeBadge.map { InfoTileSyntaxTokens.formatBracketedCode($0) }
        self.title = title
        self.pinMode = pinMode
        self.isActive = isActive
        self.topAccessory = topAccessory
        self.bottomAccessory = bottomAccessory
        self.tags = tags
    }

    public func withPinMode(_ newPinMode: InfoTilePinMode) -> InfoTileEntity {
        InfoTileEntity(
            id: id,
            codeBadge: codeBadge,
            title: title,
            pinMode: newPinMode,
            isActive: isActive,
            topAccessory: topAccessory,
            bottomAccessory: bottomAccessory,
            tags: tags
        )
    }

    public func withActivity(
        isActive: Bool,
        topAccessory: InfoTileTopAccessory? = nil
    ) -> InfoTileEntity {
        let resolvedTopAccessory: InfoTileTopAccessory
        if let topAccessory {
            resolvedTopAccessory = topAccessory
        } else if case let .activityRing(activeCount, _) = self.topAccessory {
            resolvedTopAccessory = .activityRing(activeCount: activeCount, isSpinning: isActive)
        } else {
            resolvedTopAccessory = self.topAccessory
        }

        return InfoTileEntity(
            id: id,
            codeBadge: codeBadge,
            title: title,
            pinMode: pinMode,
            isActive: isActive,
            topAccessory: resolvedTopAccessory,
            bottomAccessory: bottomAccessory,
            tags: tags
        )
    }
}

// MARK: - Доменная стейт-машина перетаскиваемого списка плиток (InfoTileListState - AC-2, AC-3, AC-4, AC-5)
/// Чистая доменная стейт-машина списка информационных плиток, управляющая:
/// 1. Зонами закрепления: `.pinnedLocked` (всегда сверху) -> `.configurable(isPinned: true)` -> незакреплённые элементы.
/// 2. Моментным всплытием по активности (`AC-2`, `AC-4`): когда элемент становится активным (`isActive == true`), он поднимается наверх своей зоны, но пользователь в любой момент может вручную перетащить любую незаблокированную плитку выше или ниже.
/// 3. Заморозкой при Drag-and-Drop (`AC-4`): пока `draggedID != nil`, автоматические перестановки от фоновых событий активности игнорируются, чтобы список не прыгал под курсором.
nonisolated public struct InfoTileListState<Item: InfoTilePresentable>: Sendable, Equatable {
    public private(set) var items: [Item]
    public private(set) var selectedID: Item.ID?
    public private(set) var draggedID: Item.ID?

    public var isDragging: Bool {
        draggedID != nil
    }

    public var selectedItem: Item? {
        guard let selectedID else {
            return nil
        }
        return items.first { $0.id == selectedID }
    }

    public init(
        items: [Item],
        selectedID: Item.ID? = nil
    ) {
        let normalized = Self.normalizeZones(in: items)
        self.items = normalized
        if let selectedID, normalized.contains(where: { $0.id == selectedID }) {
            self.selectedID = selectedID
        } else {
            self.selectedID = normalized.first?.id
        }
        self.draggedID = nil
    }

    /// Выбирает плитку по идентификатору, если она присутствует в списке.
    public mutating func select(_ id: Item.ID) {
        guard items.contains(where: { $0.id == id }) else {
            return
        }
        selectedID = id
    }

    /// Возвращает плитку по её `id`.
    public func item(for id: Item.ID) -> Item? {
        items.first { $0.id == id }
    }

    /// Переключает состояние булавки (`Pin`) у плитки с режимом `.configurable` и плавно перестраивает зоны.
    /// Для `.pinnedLocked` и `.none` ничего не меняет (`AC-5`).
    public mutating func togglePin(for id: Item.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            return
        }
        let current = items[index]
        guard current.pinMode.isInteractive else {
            return
        }
        let updated = current.withPinMode(current.pinMode.toggled())
        items[index] = updated
        items = Self.normalizeZones(in: items)
    }

    /// Обновляет статус активности плитки (`AC-2`, `AC-4`):
    /// - если сейчас идёт ручной Drag-and-Drop (`isDragging == true`), данные плитки обновляются на месте без изменения порядка (заморозка списка под курсором);
    /// - если Drag-and-Drop не активен и плитка только что стала активной (`isActive == true`), она моментно всплывает наверх своей зоны (после закреплённых плиток).
    public mutating func setActivity(
        for id: Item.ID,
        isActive: Bool,
        topAccessory: InfoTileTopAccessory? = nil
    ) {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            return
        }
        let previous = items[index]
        let updated = previous.withActivity(isActive: isActive, topAccessory: topAccessory)
        items[index] = updated

        guard !isDragging else {
            return
        }

        if isActive && !previous.isActive {
            promoteActiveItemToTopOfItsZone(id: id)
        }
    }

    /// Начинает перетаскивание плитки (`Drag-and-Drop`). Жёстко закреплённые плитки (`.pinnedLocked`) перетаскивать нельзя (`AC-5`).
    public mutating func beginDrag(id: Item.ID) -> Bool {
        guard let item = items.first(where: { $0.id == id }),
              !item.pinMode.isLocked else {
            return false
        }
        draggedID = id
        return true
    }

    /// Перемещает перетаскиваемую плитку на позицию целевой плитки (`targetID`) с соблюдением границ зон:
    /// - ни одна плитка не может встать выше `.pinnedLocked` (`[MA]`);
    /// - если перетаскиваемая плитка не закреплена, а её перетаскивают внутри незакреплённой зоны, она свободно меняет порядок (даже обходя активные плитки согласно `AC-4`).
    public mutating func moveDraggedItem(to targetID: Item.ID) -> Bool {
        guard let currentDraggedID = draggedID,
              currentDraggedID != targetID,
              let fromIndex = items.firstIndex(where: { $0.id == currentDraggedID }),
              let rawToIndex = items.firstIndex(where: { $0.id == targetID }) else {
            return false
        }

        let draggedItem = items[fromIndex]
        guard !draggedItem.pinMode.isLocked else {
            return false
        }

        let lockedCount = items.prefix(while: { $0.pinMode.isLocked }).count
        let clampedToIndex = max(lockedCount, rawToIndex)
        guard fromIndex != clampedToIndex else {
            return false
        }

        var reordered = items
        let moved = reordered.remove(at: fromIndex)
        reordered.insert(moved, at: clampedToIndex)
        items = reordered
        return true
    }

    /// Завершает перетаскивание (`Drop`) и снимает заморозку фоновой сортировки.
    public mutating func endDrag() {
        draggedID = nil
    }

    /// Внутренняя моментная перестановка ставшей активной плитки наверх её зоны.
    private mutating func promoteActiveItemToTopOfItsZone(id: Item.ID) {
        guard let currentIndex = items.firstIndex(where: { $0.id == id }) else {
            return
        }
        let item = items[currentIndex]
        guard !item.pinMode.isLocked else {
            return
        }

        let lockedCount = items.prefix(while: { $0.pinMode.isLocked }).count
        let targetIndex: Int
        if item.pinMode.isPinned {
            targetIndex = lockedCount
        } else {
            let firstUnpinnedIndex = items.firstIndex(where: { !$0.pinMode.isPinned }) ?? lockedCount
            targetIndex = max(lockedCount, firstUnpinnedIndex)
        }

        guard currentIndex > targetIndex else {
            return
        }

        var updated = items
        let moved = updated.remove(at: currentIndex)
        updated.insert(moved, at: targetIndex)
        items = updated
    }

    /// Упорядочивает список по трём зонам при инициализации или переключении Pin:
    /// 1) `.pinnedLocked`, 2) `.configurable(isPinned: true)`, 3) незакреплённые (активные выше неактивных).
    private static func normalizeZones(in source: [Item]) -> [Item] {
        let locked = source.filter { $0.pinMode.isLocked }
        let configurablePinned = source.filter { !$0.pinMode.isLocked && $0.pinMode.isPinned }
        let unpinnedActive = source.filter { !$0.pinMode.isPinned && $0.isActive }
        let unpinnedIdle = source.filter { !$0.pinMode.isPinned && !$0.isActive }
        return locked + configurablePinned + unpinnedActive + unpinnedIdle
    }
}
