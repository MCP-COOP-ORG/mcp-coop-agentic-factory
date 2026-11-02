//
//  SidebarItemModels.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Models
//  Чистые модели представления элементов дерева проектов и списка разговоров сайдбара, состояния сортировки/фильтрации и компактного форматирования относительного времени (AC-3, AC-6, AC-9, AC-10 / Clean Architecture / Sendable / Zero Magic)
//  Навигация для ИИ (Related Files):
//  - Строитель каталога и поиска: Features/Sidebar/Models/SidebarCatalogBuilder.swift
//  - Стейт-машина сайдбара: Features/Sidebar/ViewModels/SidebarViewModel.swift
//

import Foundation

// MARK: - Сортировка и фильтрация секции Projects (AC-9)

/// Режим сортировки папок проектов в секции `Projects` (`AC-9`).
public enum SidebarProjectSortOrder: String, CaseIterable, Identifiable, Sendable {
    case recent
    case name

    public var id: String { rawValue }

    @MainActor
    public var title: String {
        switch self {
        case .recent:
            return AppStrings.sidebarFilterSortByRecent
        case .name:
            return AppStrings.sidebarFilterSortByName
        }
    }
}

/// Состояние фильтрации и сортировки секции `Projects` и списка разговоров (`AC-9`).
public struct SidebarProjectFilterState: Equatable, Sendable {
    public var sortOrder: SidebarProjectSortOrder
    public var showArchived: Bool

    public init(
        sortOrder: SidebarProjectSortOrder = .recent,
        showArchived: Bool = false
    ) {
        self.sortOrder = sortOrder
        self.showArchived = showArchived
    }
}

// MARK: - Модели строк дерева Projects и списка Conversations (AC-3, AC-6, AC-7)

/// Неизменяемая модель строки одного разговора в `Sidebar` (используется единообразно внутри папки проекта и в `Conversations` — `AC-3`, `AC-10`).
public struct SidebarConversationItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let updatedAt: Date
    public let relativeTimeText: String
    public let isPinned: Bool
    public let isArchived: Bool
    public let isUnread: Bool
    public let isSelected: Bool
    public let isScratch: Bool
    public let projectID: UUID?
    public let projectName: String?

    public init(
        id: UUID,
        title: String,
        updatedAt: Date,
        relativeTimeText: String,
        isPinned: Bool = false,
        isArchived: Bool = false,
        isUnread: Bool = false,
        isSelected: Bool = false,
        isScratch: Bool = true,
        projectID: UUID? = nil,
        projectName: String? = nil
    ) {
        self.id = id
        self.title = title
        self.updatedAt = updatedAt
        self.relativeTimeText = relativeTimeText
        self.isPinned = isPinned
        self.isArchived = isArchived
        self.isUnread = isUnread
        self.isSelected = isSelected
        self.isScratch = isScratch
        self.projectID = projectID
        self.projectName = projectName
    }
}

/// Неизменяемая модель строки папки проекта второго уровня с вложенными активными и архивными разговорами (`AC-3`, `AC-8`).
public struct SidebarProjectItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let config: ProjectResourceConfig
    public let isExpanded: Bool
    public let conversations: [SidebarConversationItem]
    public let archivedConversations: [SidebarConversationItem]
    public let isArchivedExpanded: Bool

    public var name: String { config.name }
    public var rootDirectoryPath: String { config.rootDirectoryPath }

    public init(
        id: UUID? = nil,
        config: ProjectResourceConfig,
        isExpanded: Bool,
        conversations: [SidebarConversationItem],
        archivedConversations: [SidebarConversationItem] = [],
        isArchivedExpanded: Bool = false
    ) {
        self.id = id ?? config.id
        self.config = config
        self.isExpanded = isExpanded
        self.conversations = conversations
        self.archivedConversations = archivedConversations
        self.isArchivedExpanded = isArchivedExpanded
    }
}

// MARK: - Компактный форматтер относительного времени (AC-6: now / 11m / 4h / 4d / 2w)

/// Форматирует дату последнего обновления сессии в компактную метку (`now`, `11m`, `4h`, `4d`, `2w` — `AC-6`).
public enum SidebarRelativeTimeFormatter {
    @MainActor
    public static func format(from date: Date, relativeTo referenceDate: Date = Date()) -> String {
        let elapsedSeconds = max(0, Int(referenceDate.timeIntervalSince(date)))
        if elapsedSeconds < SandboxTokens.secondsPerMinute {
            return AppStrings.sidebarTimeJustNow
        }

        let elapsedMinutes = elapsedSeconds / SandboxTokens.secondsPerMinute
        if elapsedMinutes < SandboxTokens.minutesPerHour {
            return "\(elapsedMinutes)\(AppStrings.sidebarTimeMinutesSuffix)"
        }

        let elapsedHours = elapsedMinutes / SandboxTokens.minutesPerHour
        if elapsedHours < SandboxTokens.hoursPerDay {
            return "\(elapsedHours)\(AppStrings.sidebarTimeHoursSuffix)"
        }

        let elapsedDays = elapsedHours / SandboxTokens.hoursPerDay
        if elapsedDays < SandboxTokens.daysPerWeek {
            return "\(elapsedDays)\(AppStrings.sidebarTimeDaysSuffix)"
        }

        let elapsedWeeks = max(1, elapsedDays / SandboxTokens.daysPerWeek)
        return "\(elapsedWeeks)\(AppStrings.sidebarTimeWeeksSuffix)"
    }
}
