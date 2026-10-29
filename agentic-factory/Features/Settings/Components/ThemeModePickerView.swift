//
//  ThemeModePickerView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Components
//  Сегментированный иконочный переключатель темы на базе атома AppIconButton (DRY / Zero Magic Numbers)
//

import SwiftUI

/// Сегментированный переключатель из 3 режимов темы (`System`, `Light`, `Warm Graphite`),
/// переиспользующий атом `AppIconButton` внутри общей капсулы с тонкой рамкой.
struct ThemeModePickerView: View {
    @Binding var selectedTheme: ThemeType
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: theme.dimensions.iconGroupSpacing) {
            ForEach(ThemeType.pickerOrder) { mode in
                AppIconButton(
                    systemImage: mode.symbolName,
                    tooltip: mode.title,
                    variant: .minimal,
                    controlSize: .regular,
                    imageScale: .medium,
                    isActive: selectedTheme == mode,
                    action: {
                        withAnimation(AppAnimations.microInteraction) {
                            selectedTheme = mode
                        }
                    }
                )
                .accessibilityIdentifier(mode.accessibilityID)
            }
        }
        .padding(theme.dimensions.settingsThemePickerPadding)
        .background(
            RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsThemePicker)
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return ThemeModePickerView(selectedTheme: .constant(.system))
        .padding()
        .background(theme.surfaceContent)
        .appTheme(theme)
}
