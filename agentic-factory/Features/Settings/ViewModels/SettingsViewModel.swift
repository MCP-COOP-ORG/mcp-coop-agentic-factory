//
//  SettingsViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/ViewModels
//  Стейт-машина навигации по подгруппам и разделам модального окна настроек (@Observable / Clean Architecture)
//

import SwiftUI

/// Управляет выбранным разделом и структурой подгрупп внутри модального окна `SettingsModalView`.
@MainActor
@Observable
public final class SettingsViewModel {
    /// Активный раздел настроек (по умолчанию `.general` — первый пункт подгруппы `Settings`).
    public var selectedSection: SettingsSection

    /// Упорядоченный список подгрупп бокового меню настроек (`Settings`, `Projects`, `Not in Project`).
    /// Автоматически группирует все разделы по `SettingsSidebarGroupKind.allCases` (Open-Closed Principle).
    public var sidebarGroups: [SettingsSidebarGroup] {
        SettingsSidebarGroupKind.allCases.map { groupKind in
            SettingsSidebarGroup(
                kind: groupKind,
                sections: SettingsSection.allCases.filter { $0.group == groupKind }
            )
        }
    }

    public init(initialSection: SettingsSection = .general) {
        self.selectedSection = initialSection
    }

    /// Переключает активный раздел настроек с плавной анимацией.
    public func selectSection(_ section: SettingsSection) {
        guard selectedSection != section else { return }
        withAnimation(AppAnimations.microInteraction) {
            selectedSection = section
        }
    }
}
