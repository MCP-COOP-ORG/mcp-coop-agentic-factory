//
//  SettingsViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/ViewModels
//  Стейт-машина навигации по подгруппам и разделам модального окна настроек с поддержкой динамических проектов (AC-8 / @Observable / Clean Architecture)
//  Навигация для ИИ (Related Files):
//  - Модели разделов и групп: Features/Settings/Models/SettingsSection.swift
//  - Модальное окно настроек: Features/Settings/Views/SettingsModalView.swift
//

import SwiftUI

/// Управляет выбранным разделом и структурой подгрупп внутри модального окна `SettingsModalView`.
@Observable
@MainActor
public final class SettingsViewModel {
    /// Активный раздел настроек (по умолчанию `.general` — первый пункт подгруппы `Settings`).
    public var selectedSection: SettingsSection

    /// Текущая политика гибридной маршрутизации песочницы (`Seatbelt` vs `Micro-VM` — `AC-7`).
    public var sandboxRoutingPolicy: SandboxRoutingPolicy

    /// Живой статус локального гостевого образа `Micro-VM` (`AC-1`, `AC-7`).
    public var microVMRuntimeStatus: MicroVMRuntimeStatus

    /// Зарегистрированные папки проектов для динамического отображения в подгруппе `Projects` (`AC-8`, `AC-13`).
    public var projects: [ProjectResourceConfig] {
        didSet {
            if case let .project(currentProject) = selectedSection,
               let updatedProject = projects.first(where: { $0.id == currentProject.id }),
               updatedProject != currentProject {
                selectedSection = .project(updatedProject)
            }
        }
    }

    /// Упорядоченный список подгрупп бокового меню настроек (`Settings`, `Projects`, `Not in Project`).
    /// Автоматически группирует все статические и проектные разделы по `SettingsSidebarGroupKind.allCases` (Open-Closed Principle).
    public var sidebarGroups: [SettingsSidebarGroup] {
        let allSections = SettingsSection.allCases + projects.map(SettingsSection.project)
        return SettingsSidebarGroupKind.allCases.map { groupKind in
            SettingsSidebarGroup(
                kind: groupKind,
                sections: allSections.filter { $0.group == groupKind }
            )
        }
    }

    public init(
        initialSection: SettingsSection = .general,
        projects: [ProjectResourceConfig] = [],
        sandboxRoutingPolicy: SandboxRoutingPolicy = .autoHybrid,
        microVMRuntimeStatus: MicroVMRuntimeStatus = .notInstalled
    ) {
        self.selectedSection = initialSection
        self.projects = projects
        self.sandboxRoutingPolicy = sandboxRoutingPolicy
        self.microVMRuntimeStatus = microVMRuntimeStatus
    }

    /// Переключает активный раздел настроек с плавной анимацией.
    public func selectSection(_ section: SettingsSection) {
        guard selectedSection != section else { return }
        withAnimation(AppAnimations.microInteraction) {
            selectedSection = section
        }
    }
}
