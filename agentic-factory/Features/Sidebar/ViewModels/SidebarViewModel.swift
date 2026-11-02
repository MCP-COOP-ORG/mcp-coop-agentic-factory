//
//  SidebarViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/ViewModels
//  Единая стейт-машина боковой панели (Clean Architecture / @Observable / Без зависимостей от AppKit)
//

import SwiftUI

/// Управляет состоянием боковой панели: режимом ширины (Expanded 300pt / Mini-Rail 52pt),
/// стороной размещения (слева / справа), раскрытием секций и состоянием фокуса и текста поиска.
@Observable
@MainActor
public final class SidebarViewModel: SidebarCommandHandling {
    /// Текущий режим отображения сайдбара (развёрнутый 300pt или узкая полоска 52pt).
    public var mode: SidebarMode = .expanded

    /// Текущая сторона размещения сайдбара (слева `.leading` или справа `.trailing`).
    public var placement: SidebarPlacement = .leading

    /// Состояние раскрытия секции «Projects».
    public var isProjectsExpanded: Bool = true

    /// Состояние раскрытия секции «Conversations».
    public var isConversationsExpanded: Bool = true

    /// Флаг активного фокуса поля поиска (синхронизирован со SwiftUI `@FocusState`).
    public var isSearchFocused: Bool = false

    /// Текст поискового запроса по разговорам и проектам.
    public var searchQuery: String = ""

    /// Колбэк создания новой сессии разговора (`New Conversation ⌘N`), вызываемый в `createNewConversation()`.
    public var onCreateNewConversation: (() -> Void)?

    public init(onCreateNewConversation: (() -> Void)? = nil) {
        self.onCreateNewConversation = onCreateNewConversation
    }

    /// Плавно переключает сайдбар между полным списком (300pt) и узкой полоской с иконками (52pt).
    public func toggleSidebarMode() {
        withAnimation(AppAnimations.sidebarTransition) {
            if mode == .expanded {
                unfocusSearch()
                mode = .compact
            } else {
                mode = .expanded
            }
        }
    }

    /// Плавно меняет сторону размещения сайдбара (слева <-> справа).
    public func toggleSidebarPlacement() {
        withAnimation(AppAnimations.sidebarTransition) {
            placement.toggle()
        }
    }

    /// Ставит фокус в поле поиска (по ⌘F или клику на иконку лупы в свёрнутой полоске).
    /// Если сайдбар был свёрнут в полоску — сначала разворачивает его.
    public func focusSearch() {
        withAnimation(AppAnimations.sidebarTransition) {
            if mode == .compact {
                mode = .expanded
            }
            isSearchFocused = true
        }
    }

    /// Снимает фокус с поля поиска (чистое управление состоянием через связку с `@FocusState`).
    public func unfocusSearch() {
        guard isSearchFocused else { return }
        isSearchFocused = false
    }

    /// Очищает введённый текст внутри инпута поиска.
    public func clearSearchQuery() {
        withAnimation(AppAnimations.microInteraction) {
            searchQuery = ""
        }
    }

    /// Разворачивает сайдбар из компактной полоски и фокусируется на выбранной секции.
    public func expandAndShowSection(_ section: SidebarSectionKind) {
        withAnimation(AppAnimations.sidebarTransition) {
            mode = .expanded
            switch section {
            case .projects:
                isProjectsExpanded = true
            case .conversations:
                isConversationsExpanded = true
            }
        }
    }

    // MARK: - Точки расширения для будущей бизнес-логики

    /// Создание нового разговора (делегирует запуск новой сессии в `WorkspaceRuntimeCoordinator`).
    public func createNewConversation() {
        unfocusSearch()
        onCreateNewConversation?()
    }

    /// Создание нового проекта / папки (UI-хук для будущей логики).
    public func createNewProject() {
        unfocusSearch()
        // Будет подключено на этапе реализации логики проектов
    }

    /// Открытие фильтрации проектов (UI-хук для будущей логики).
    public func toggleProjectFilter() {
        unfocusSearch()
        // Будет подключено на этапе реализации фильтрации
    }
}
