//
//  InspectorDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Универсальный контракт фильтрации элементов инспектора и доменные категории Changes и Artifacts (Clean Architecture / Sendable)
//

import Foundation

/// Универсальный доменный контракт элемента вкладки инспектора, привязанного к критерию сортировки/фильтрации (DRY / Open-Closed).
/// Позволяет единым обобщённым алгоритмом фильтровать списки логов (`Logs`), изменений (`Changes`) и артефактов (`Artifacts`).
public protocol InspectorCriterionAssociable: Identifiable, Equatable {
    associatedtype Criterion: Equatable
    var criterion: Criterion { get }
}

/// Категории изменений файлов в рабочей области проекта (`Changes`).
public enum WorkspaceChangeKind: String, Sendable, Equatable, CaseIterable, Identifiable {
    /// Новые созданные агентом или пользователем файлы.
    case added
    /// Модифицированные существующие файлы проекта.
    case modified

    public var id: String { rawValue }
}

/// Категории артефактов, создаваемых или используемых ИИ-агентом (`Artifacts`).
public enum AgentArtifactKind: String, Sendable, Equatable, CaseIterable, Identifiable {
    /// Архитектурный план реализации (`Implementation Plan`).
    case plan
    /// Отчёт о проверке и результатах выполнения задачи (`Walkthrough`).
    case walkthrough
    /// Сгенерированные или прикреплённые изображения, скриншоты и схемы.
    case image
    /// Прикреплённые к задаче файлы контекста, патчи и спецификации.
    case attachment

    public var id: String { rawValue }
}
