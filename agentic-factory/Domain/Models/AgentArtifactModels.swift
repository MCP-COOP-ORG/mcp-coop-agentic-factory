//
//  AgentArtifactModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели артефактов ИИ-агента (AgentArtifacts): категории артефактов, запись файла-артефакта и группа категории без зависимости от SwiftUI (Clean Architecture / SOLID / DRY)
//

import Foundation

/// Категория артефакта, сгенерированного или прикреплённого в ходе работы ИИ-агента (Clean Architecture Domain Layer).
/// Порядок кейсов задаёт канонический порядок кнопок в капсуле сортировки после кнопки «Все» (`All`)
/// и порядок групп в списке: `Plans` -> `Walkthroughs` -> `Images` -> `Attached Files`.
nonisolated public enum AgentArtifactKind: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Архитектурный план реализации (`implementation_plan.md` и др.).
    case plan
    /// Отчёт о проделанной работе и верификации (`walkthrough.md` и др.).
    case walkthrough
    /// Сгенерированное изображение, скриншот или UI-мокап (`.png`, `.webp` и др.).
    case image
    /// Прочий прикреплённый или экспортированный файл (`.json`, `.txt`, `.patch` и др.).
    case attachment

    public var id: String { rawValue }
}

/// Неизменяемая доменная модель одного файла-артефакта внутри категории (`Features/AgentArtifacts`).
/// Реализует `InspectorCriterionAssociable` для универсальной фильтрации через `InspectorTabFeatureViewModel`
/// и `InspectorFileNamedItem` для единого выделения расширения `.ext` и тултипа (`100% DRY` с `AgentChangedFileItem`).
public struct AgentArtifactItem: InspectorCriterionAssociable, InspectorFileNamedItem, Sendable, Equatable, Hashable {
    public let id: UUID
    /// Имя файла артефакта с расширением (например, `implementation_plan.md`).
    public let fileName: String
    /// Категория артефакта (`.plan`, `.walkthrough`, `.image`, `.attachment`).
    public let kind: AgentArtifactKind
    /// Временная метка создания/прикрепления артефакта.
    public let timestamp: Date

    /// Соответствие `InspectorCriterionAssociable`: критерием фильтрации файла выступает его категория `kind`.
    public var criterion: AgentArtifactKind { kind }

    public init(
        id: UUID = UUID(),
        fileName: String,
        kind: AgentArtifactKind,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.fileName = InspectorFileSyntaxTokens.normalizeFileName(fileName)
        self.kind = kind
        self.timestamp = timestamp
    }
}

/// Группа файлов-артефактов, объединённых общей категорией сортировки (`kind`).
/// Используется для рендеринга раскрывающихся секций во вкладке `Artifacts`.
public struct AgentArtifactCategoryGroup: InspectorCriterionAssociable, Sendable, Equatable, Hashable {
    /// Стабильный идентификатор группы, совпадающий с категорией артефакта (`kind`).
    public var id: AgentArtifactKind { kind }
    /// Категория артефактов, отображаемая в шапке группы (та же иконка и заголовок, что и в капсуле сортировки).
    public let kind: AgentArtifactKind
    /// Упорядоченный список файлов-артефактов внутри данной категории.
    public let items: [AgentArtifactItem]

    /// Соответствие `InspectorCriterionAssociable` для фильтрации групп по активному критерию сортировки.
    public var criterion: AgentArtifactKind { kind }

    public init(
        kind: AgentArtifactKind,
        items: [AgentArtifactItem]
    ) {
        self.kind = kind
        self.items = items
    }
}
