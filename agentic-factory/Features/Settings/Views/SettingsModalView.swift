//
//  SettingsModalView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Адаптивное модальное окно настроек на базе дизайн-токенов ThemePalette (Zero Magic Numbers / Strings)
//

import SwiftUI

/// Модальное окно настроек приложения (20% левая колонка навигации по подгруппам / 80% правая область контента).
struct SettingsModalView: View {
    @Binding var isPresented: Bool
    let parentSize: CGSize
    var themeManager: ThemeManager = .shared
    var languageManager: LanguageManager = .shared

    @Environment(\.theme) private var theme
    @State private var viewModel = SettingsViewModel()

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

            HStack(spacing: .zero) {
                // Левая колонка навигации по подгруппам (20% — поверхность сайдбара)
                settingsSidebar(width: leftWidth)

                // Вертикальный разделитель
                AppDivider(.vertical)

                // Правая колонка выбранного раздела (80% — основная поверхность контента)
                settingsDetailColumn(width: rightWidth)
            }
        }
        .frame(width: targetWidth, height: targetHeight)
        .background(theme.surfaceContent)
        .clipShape(RoundedRectangle(cornerRadius: theme.dimensions.settingsCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: theme.dimensions.settingsCornerRadius, style: .continuous)
                .stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsModal)
    }

    // MARK: - Левая колонка подгрупп навигации

    private func settingsSidebar(width: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.dimensions.settingsSidebarGroupSpacing) {
                ForEach(viewModel.sidebarGroups) { group in
                    settingsSidebarGroupView(group)
                }
            }
            .padding(.horizontal, theme.dimensions.sidebarHorizontalPadding)
            .padding(.top, theme.dimensions.settingsHeaderTopPadding)
            .padding(.bottom, theme.dimensions.settingsHeaderBottomPadding)
        }
        .frame(width: width)
        .background(theme.surfaceSidebar)
    }

    private func settingsSidebarGroupView(_ group: SettingsSidebarGroup) -> some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsSidebarGroupHeaderBottomPadding) {
            // Заголовок подгруппы приглушённым семантическим цветом (textMuted) без дополнительного сдвига
            Text(group.kind.title)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.textMuted)
                .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
                .accessibilityIdentifier(group.kind.headerAccessibilityID)

            // Вложенные пункты подгруппы со сдвигом слева (settingsSidebarGroupItemsLeadingIndent = 8pt)
            VStack(alignment: .leading, spacing: theme.dimensions.settingsSidebarItemSpacing) {
                if group.sections.isEmpty {
                    Text(AppStrings.emptyGroupPlaceholder)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.textMuted)
                        .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
                        .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsGroupEmptyPlaceholder)
                } else {
                    ForEach(group.sections) { section in
                        SidebarActionRowButton(
                            title: section.title,
                            tooltip: section.title,
                            isSelected: viewModel.selectedSection == section,
                            action: { viewModel.selectSection(section) }
                        )
                        .accessibilityIdentifier(section.navigationAccessibilityID)
                    }
                }
            }
            .padding(.leading, theme.dimensions.settingsSidebarGroupItemsLeadingIndent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Правая колонка выбранного раздела

    private func settingsDetailColumn(width: CGFloat) -> some View {
        VStack(spacing: .zero) {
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

            // Единый прокручиваемый контейнер выбранного раздела (централизованная шапка + контент секции)
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
                    SettingsPageHeaderView(section: viewModel.selectedSection)
                    sectionContentView
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, theme.dimensions.settingsContentPadding)
                .padding(.bottom, theme.dimensions.settingsContentPadding)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: width)
        .background(theme.surfaceContent)
    }

    @ViewBuilder
    private var sectionContentView: some View {
        switch viewModel.selectedSection {
        case .general, .conversations:
            GeneralSettingsView()
        case .appearance:
            AppearanceSettingsView(
                themeManager: themeManager,
                languageManager: languageManager
            )
        }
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
