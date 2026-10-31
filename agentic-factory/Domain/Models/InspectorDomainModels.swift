//
//  InspectorDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели категорий инспектора: уровни логов, статусы изменений файлов и типы артефактов агента (Clean Architecture / Sendable)
//

import Foundation

/// Категории (уровни важности) записей в потоке логов агента (`Logs`).
/// Чистая доменная модель без привязки к UI-фреймворкам (`SwiftUI` / `AppKit`).
public enum AgentLogLevel: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
    /// Успешно завершённый шаг пайплайна или инструментальная проверка.
    case success
    /// Информационное событие выполнения задачи.
    case info
    /// Некритичное предупреждение, требующее внимания.
    case warning
    /// Ошибка выполнения инструмента, сборки или теста.
    case error

    public var id: String { rawValue }
}

/// Категории изменений файлов в рабочей области проекта (`Changes`).
public enum WorkspaceChangeKind: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
    /// Новые созданные агентом или пользователем файлы.
    case added
    /// Модифицированные существующие файлы проекта.
    case modified

    public var id: String { rawValue }
}

/// Категории артефактов, создаваемых или используемых ИИ-агентом (`Artifacts`).
public enum AgentArtifactKind: String, Sendable, Equatable, Codable, CaseIterable, Identifiable {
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
