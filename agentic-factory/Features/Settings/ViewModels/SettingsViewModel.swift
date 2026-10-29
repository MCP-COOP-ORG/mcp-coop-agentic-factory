//
//  SettingsViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/ViewModels
//  Стейт-машина навигации по разделам модального окна настроек (@Observable / Clean Architecture)
//

import SwiftUI

/// Управляет выбранным разделом внутри модального окна `SettingsModalView`.
@MainActor
@Observable
public final class SettingsViewModel {
    /// Активный раздел настроек (по умолчанию `.appearance`).
    public var selectedSection: SettingsSection

    public init(initialSection: SettingsSection = .appearance) {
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
