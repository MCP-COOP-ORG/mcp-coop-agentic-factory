// ABOUTME: FeatureSettings/Sections/GeneralAppearanceSectionView.swift
// ROLE: Appearance, language, external IDE, and scratch conversation retention settings section.
// BOUNDARIES: Pure SwiftUI view over SettingsStore; zero direct persistence or AppKit panels.
// CONTEXT: Модуль FeatureSettings (Sections) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct GeneralAppearanceSectionView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var themeBinding: Binding<AppThemeMode> {
        Binding(
            get: { settingsStore.themeMode },
            set: { mode in
                Task { await settingsStore.setThemeMode(mode) }
            }
        )
    }

    private var languageBinding: Binding<AppLanguageCode> {
        Binding(
            get: { settingsStore.languageCode },
            set: { code in
                Task { await settingsStore.setLanguageCode(code) }
            }
        )
    }

    private var autoCleanBinding: Binding<Bool> {
        Binding(
            get: { settingsStore.autoCleanEmptyScratchSessions },
            set: { isEnabled in
                Task { await settingsStore.setAutoCleanScratch(isEnabled) }
            }
        )
    }

    private var themeItems: [DSSegmentItem<AppThemeMode>] {
        AppThemeMode.pickerOrder.map { mode in
            let symbol: String = switch mode {
            case .system:
                AppSymbols.themeSystem
            case .light:
                AppSymbols.themeLight
            case .dark:
                AppSymbols.themeDark
            }
            return DSSegmentItem(
                id: mode,
                title: AppStrings.themeTitle(mode, manager: languageManager),
                systemImage: symbol
            )
        }
    }

    private var languageItems: [DSSegmentItem<AppLanguageCode>] {
        AppLanguageCode.allCases.map { code in
            DSSegmentItem(
                id: code,
                title: AppStrings.languageTitle(code, manager: languageManager)
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            appearanceCard
            externalIDECard
            conversationsCard
        }
    }

    private var appearanceCard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    Text(AppStrings.Settings.appearanceTitle(manager: languageManager))
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(AppStrings.Settings.appearanceSubtitle(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }

                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(AppStrings.Settings.themeLabel(manager: languageManager))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.textSecondary)
                    DSSegmentedControl(
                        items: themeItems,
                        selection: themeBinding,
                        size: .regular,
                        accessibilityID: AppAccessibilityIDs.Settings.themeControl
                    )
                }

                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(AppStrings.Settings.languageLabel(manager: languageManager))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.textSecondary)
                    DSSegmentedControl(
                        items: languageItems,
                        selection: languageBinding,
                        size: .regular,
                        accessibilityID: AppAccessibilityIDs.Settings.languageControl
                    )
                }
            }
        }
    }

    private var externalIDECard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                externalIDEHeader

                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    DSPopoverOptionRow(
                        title: AppStrings.Settings.externalIDENone(manager: languageManager),
                        isSelected: settingsStore.externalIDE == nil,
                        accessibilityID: AppAccessibilityIDs.Settings.clearIDEButton
                    ) {
                        Task { await settingsStore.setExternalIDE(nil) }
                    }

                    ForEach(displayedIDEs) { ide in
                        DSPopoverOptionRow(
                            title: ide.displayName,
                            subtitle: ide.applicationPath,
                            systemImage: AppSymbols.externalAppPlaceholder,
                            isSelected: settingsStore.externalIDE?.id == ide.id,
                            accessibilityID: AppAccessibilityIDs.Settings.ideOption(ide.id)
                        ) {
                            Task { await settingsStore.setExternalIDE(ide) }
                        }
                    }
                }
            }
        }
    }

    private var externalIDEHeader: some View {
        HStack(alignment: .center, spacing: DSSpacing.md) {
            Text(AppStrings.Settings.externalIDELabel(manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
            Spacer()
            Button {
                Task { await settingsStore.refreshInstalledIDEs() }
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.refresh)
            }
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.Settings.refreshIDEsButton(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.refreshIDEsButton)

            Button {
                Task { await settingsStore.pickAndSelectCustomIDE() }
            } label: {
                DSButtonLabel(
                    AppStrings.Settings.externalIDEChooseApp(manager: languageManager),
                    leadingSymbol: AppSymbols.openExternalApp
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.chooseCustomIDEButton)
        }
    }

    private var conversationsCard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    Text(AppStrings.Settings.generalTitle(manager: languageManager))
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(AppStrings.Settings.conversationsSubtitle(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }

                DSToggle(
                    title: AppStrings.Settings.autoCleanScratchTitle(manager: languageManager),
                    isOn: autoCleanBinding,
                    accessibilityID: AppAccessibilityIDs.Settings.autoCleanScratchToggle
                )
            }
        }
    }

    private var displayedIDEs: [ExternalIDESelection] {
        var result = settingsStore.installedIDEs
        if let current = settingsStore.externalIDE,
           !result.contains(where: { $0.id == current.id }) {
            result.append(current)
        }
        return result
    }
}
