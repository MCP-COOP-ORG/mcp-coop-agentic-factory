//
//  GeneralSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Контент вкладки настроек «General» (шапка рендерится централизованно в SettingsModalView)
//

import SwiftUI

/// Представление контента раздела настроек «General».
/// Заголовок и подзаголовок рендерятся централизованно через `SettingsPageHeaderView` в `SettingsModalView`.
struct GeneralSettingsView: View {
    var body: some View {
        EmptyView()
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
        SettingsPageHeaderView(section: .general)
        GeneralSettingsView()
    }
    .padding(theme.dimensions.settingsContentPadding)
    .frame(width: theme.dimensions.settingsMinWidth, alignment: .leading)
    .background(theme.surfaceContent)
    .appTheme(theme)
}
