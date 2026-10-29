//
//  SidebarSectionKind.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Models
//  Типобезопасное описание секций левого меню (Projects и Conversations)
//

import Foundation

/// Виды секций боковой панели с их системными иконками и заголовками из единого реестра токенов.
public enum SidebarSectionKind: String, CaseIterable, Identifiable, Sendable {
    case projects
    case conversations

    public var id: String { rawValue }

    /// Отображаемое название секции в развёрнутом списке.
    public var title: String {
        switch self {
        case .projects:
            return AppStrings.projectsSectionTitle
        case .conversations:
            return AppStrings.conversationsSectionTitle
        }
    }

    /// Системная иконка SF Symbols для отображения в узкой полоске (Mini-Rail).
    public var systemImage: String {
        switch self {
        case .projects:
            return AppSymbols.folder
        case .conversations:
            return AppSymbols.conversations
        }
    }

    /// Подсказка при наведении курсора в компактном режиме.
    public var tooltip: String {
        title
    }
}
