// ABOUTME: FeatureSettings/Sections/GeneralAppearanceSectionView.swift
// ROLE: Разделы Appearance (компактная тема, язык, поповер External IDE) и Conversations (очистка scratch-сессий).
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; без прямого доступа к AppKit или UserDefaults.
// CONTEXT: Предоставляет секции конфигурации темы, локализации и диалогов для правой панели SettingsModalWidget.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Компактный раздел настроек внешнего вида: тема, язык и выбор внешней IDE через поповер.
struct GeneralAppearanceSectionView: View {
    private enum LayoutTokens {
        static let maxVisibleIDERows: Int = 6
    }

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var isIDEPopoverPresented = false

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
                systemImage: symbol,
                tooltip: AppStrings.themeTitle(mode, manager: languageManager)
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

    private var displayedIDEs: [ExternalIDESelection] {
        var result = settingsStore.installedIDEs
        if let current = settingsStore.externalIDE,
           !result.contains(where: { $0.id == current.id }) {
            result.append(current)
        }
        return result
    }

    private var currentIDETitle: String {
        settingsStore.externalIDE?.displayName
            ?? AppStrings.Settings.externalIDENone(manager: languageManager)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            SettingsSectionHeader(
                title: AppStrings.Settings.appearanceTitle(manager: languageManager),
                subtitle: AppStrings.Settings.appearanceSubtitle(manager: languageManager)
            )

            DSSurfaceCard {
                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    SettingsCompactRow(title: AppStrings.Settings.themeLabel(manager: languageManager)) {
                        DSSegmentedControl(
                            items: themeItems,
                            selection: themeBinding,
                            size: .compact,
                            accessibilityID: AppAccessibilityIDs.Settings.themeControl
                        )
                    }

                    DSDivider()

                    SettingsCompactRow(title: AppStrings.Settings.languageLabel(manager: languageManager)) {
                        DSSegmentedControl(
                            items: languageItems,
                            selection: languageBinding,
                            size: .compact,
                            accessibilityID: AppAccessibilityIDs.Settings.languageControl
                        )
                    }

                    DSDivider()

                    SettingsCompactRow(title: AppStrings.Settings.externalIDELabel(manager: languageManager)) {
                        externalIDESelectorButton
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var externalIDESelectorButton: some View {
        Button {
            isIDEPopoverPresented.toggle()
        } label: {
            DSButtonLabel(
                currentIDETitle,
                leadingSymbol: settingsStore.externalIDE == nil ? nil : AppSymbols.externalAppPlaceholder,
                trailingSymbol: AppSymbols.chevronDown
            )
        }
        .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.externalIDEPopoverButton)
        .popover(isPresented: $isIDEPopoverPresented, arrowEdge: .bottom) {
            externalIDEPopoverContent
        }
    }

    private var externalIDEPopoverContent: some View {
        DSPopoverContainer(width: DSControlMetrics.popoverDefaultWidth) {
            DSScrollablePopoverList(
                itemCount: displayedIDEs.count + 1,
                maxVisibleItems: LayoutTokens.maxVisibleIDERows
            ) {
                DSPopoverOptionRow(
                    title: AppStrings.Settings.externalIDENone(manager: languageManager),
                    isSelected: settingsStore.externalIDE == nil,
                    accessibilityID: AppAccessibilityIDs.Settings.clearIDEButton
                ) {
                    isIDEPopoverPresented = false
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
                        isIDEPopoverPresented = false
                        Task { await settingsStore.setExternalIDE(ide) }
                    }
                }
            }

            DSDivider()
            idePopoverFooter
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.externalIDEPopover)
    }

    private var idePopoverFooter: some View {
        HStack(spacing: DSSpacing.sm) {
            Button {
                Task { await settingsStore.refreshInstalledIDEs() }
            } label: {
                DSButtonLabel(
                    AppStrings.Settings.refreshIDEsButton(manager: languageManager),
                    leadingSymbol: AppSymbols.refresh
                )
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .m)))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.refreshIDEsButton)

            Spacer(minLength: 0)

            Button {
                isIDEPopoverPresented = false
                Task { await settingsStore.pickAndSelectCustomIDE() }
            } label: {
                DSButtonLabel(
                    AppStrings.Settings.externalIDEChooseApp(manager: languageManager),
                    leadingSymbol: AppSymbols.openExternalApp
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.chooseCustomIDEButton)
        }
    }
}

/// Раздел настроек standalone/scratch-диалогов (группа Not in Project -> Conversations).
struct ConversationsSettingsSectionView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var autoCleanBinding: Binding<Bool> {
        Binding(
            get: { settingsStore.autoCleanEmptyScratchSessions },
            set: { isEnabled in
                Task { await settingsStore.setAutoCleanScratch(isEnabled) }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            SettingsSectionHeader(
                title: AppStrings.Settings.conversationsTabTitle(manager: languageManager),
                subtitle: AppStrings.Settings.conversationsSubtitle(manager: languageManager)
            )

            DSSurfaceCard {
                DSToggle(
                    title: AppStrings.Settings.autoCleanScratchTitle(manager: languageManager),
                    subtitle: AppStrings.Settings.conversationsSubtitle(manager: languageManager),
                    isOn: autoCleanBinding,
                    accessibilityID: AppAccessibilityIDs.Settings.autoCleanScratchToggle
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
