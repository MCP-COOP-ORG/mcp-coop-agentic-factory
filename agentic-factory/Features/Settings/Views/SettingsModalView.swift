//
//  SettingsModalView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings
//  Адаптивное модальное окно настроек на базе дизайн-токенов ThemePalette (Zero Magic Numbers / Strings)
//

import SwiftUI

/// Модальное окно настроек приложения (20% левая колонка навигации / 80% правая область контента).
struct SettingsModalView: View {
    @Binding var isPresented: Bool
    let parentSize: CGSize
    @Environment(\.theme) private var theme

    private var targetWidth: CGFloat {
        max(theme.dimensions.settingsMinWidth, parentSize.width * theme.dimensions.settingsParentScale)
    }

    private var targetHeight: CGFloat {
        max(theme.dimensions.settingsMinHeight, parentSize.height * theme.dimensions.settingsParentScale)
    }

    var body: some View {
        GeometryReader { modalGeo in
            let totalWidth = modalGeo.size.width
            let leftWidth = totalWidth * theme.dimensions.settingsLeftColumnRatio
            let rightWidth = totalWidth - leftWidth

            HStack(spacing: 0) {
                // Левая колонка (20% — поверхность сайдбара)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(AppStrings.settingsTitle)
                            .font(theme.typography.sectionHeader)
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                    }
                    .padding(.horizontal, theme.dimensions.settingsHeaderHorizontalPadding)
                    .padding(.top, theme.dimensions.settingsHeaderTopPadding)
                    .padding(.bottom, theme.dimensions.settingsHeaderBottomPadding)

                    Spacer()
                }
                .frame(width: leftWidth)
                .background(theme.surfaceSidebar)

                // Вертикальный разделитель
                AppDivider(.vertical)

                // Правая колонка (80% — основная поверхность контента)
                VStack(spacing: 0) {
                    // Верхний бар с унифицированной нативной кнопкой закрытия
                    HStack {
                        Spacer()
                        AppIconButton(
                            systemImage: AppSymbols.close,
                            tooltip: AppStrings.closeModalTooltip,
                            controlSize: .regular,
                            imageScale: .medium,
                            action: { isPresented = false }
                        )
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsCloseButton)
                        .keyboardShortcut(.cancelAction)
                    }
                    .padding(.horizontal, theme.dimensions.settingsHeaderHorizontalPadding)
                    .padding(.top, theme.dimensions.settingsHeaderTopPadding)
                    .padding(.bottom, theme.dimensions.settingsHeaderBottomPadding)

                    // Прокручиваемый контейнер настроек
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
                            Color.clear
                                .frame(height: theme.dimensions.dividerThickness)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, theme.dimensions.settingsContentPadding)
                        .padding(.bottom, theme.dimensions.settingsContentPadding)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: rightWidth)
                .background(theme.surfaceContent)
            }
        }
        .frame(width: targetWidth, height: targetHeight)
        .background(theme.surfaceContent)
        .clipShape(RoundedRectangle(cornerRadius: theme.dimensions.settingsCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: theme.dimensions.settingsCornerRadius, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return SettingsModalView(
        isPresented: .constant(true),
        parentSize: theme.dimensions.previewParentWindowSize
    )
    .appTheme(theme)
}
