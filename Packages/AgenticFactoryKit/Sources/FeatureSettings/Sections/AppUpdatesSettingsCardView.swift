// ABOUTME: FeatureSettings/Sections/AppUpdatesSettingsCardView.swift
// ROLE: Карточка настроек автообновлений (текущая версия, канал Beta/Stable, фоновая загрузка, ручная проверка и changelog).
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; без импортов AppKit, Sparkle и Engine*.
// CONTEXT: Секция управления версией, каналом доставки и фоновой загрузкой обновлений в окне настроек.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Карточка конфигурации автообновлений `MCP COOP` в окне настроек.
struct AppUpdatesSettingsCardView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private func preferenceBinding<Value>(
        _ keyPath: WritableKeyPath<AppUpdatePreferences, Value>
    ) -> Binding<Value> {
        Binding(
            get: { settingsStore.appUpdatePreferences[keyPath: keyPath] },
            set: { newValue in
                var updated = settingsStore.appUpdatePreferences
                updated[keyPath: keyPath] = newValue
                Task { await settingsStore.setAppUpdatePreferences(updated) }
            }
        )
    }

    private var channelItems: [DSSegmentItem<AppUpdateChannel>] {
        AppUpdateChannel.allCases.map { channel in
            DSSegmentItem(
                id: channel,
                title: AppStrings.Updates.channelTitle(channel, manager: languageManager)
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            SettingsSectionHeader(
                title: AppStrings.Updates.settingsSectionTitle(manager: languageManager),
                subtitle: AppStrings.Updates.settingsSectionSubtitle(manager: languageManager)
            )

            DSSurfaceCard {
                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    SettingsCompactRow(
                        title: AppStrings.Updates.settingsCurrentVersionLabel(manager: languageManager)
                    ) {
                        DSBadge(
                            text: settingsStore.currentAppVersion.displayLabel,
                            tone: .neutral,
                            isMonospaced: true
                        )
                    }

                    DSDivider()

                    SettingsCompactRow(
                        title: AppStrings.Updates.settingsChannelLabel(manager: languageManager)
                    ) {
                        DSSegmentedControl(
                            items: channelItems,
                            selection: preferenceBinding(\.channel),
                            size: .compact,
                            accessibilityID: AppAccessibilityIDs.Settings.updatesChannelControl
                        )
                    }

                    DSDivider()

                    DSToggle(
                        title: AppStrings.Updates.settingsAutoCheckToggle(manager: languageManager),
                        isOn: preferenceBinding(\.automaticallyChecksForUpdates),
                        accessibilityID: AppAccessibilityIDs.Settings.updatesAutoCheckToggle
                    )

                    DSToggle(
                        title: AppStrings.Updates.settingsAutoDownloadToggle(manager: languageManager),
                        isOn: preferenceBinding(\.automaticallyDownloadsUpdates),
                        accessibilityID: AppAccessibilityIDs.Settings.updatesAutoDownloadToggle
                    )

                    DSDivider()

                    actionRow
                    statusNoticeIfNeeded
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: DSSpacing.sm) {
            primaryActionButton

            Button {
                Task { await settingsStore.openAppChangelog() }
            } label: {
                DSButtonLabel(
                    AppStrings.Updates.settingsChangelogAction(manager: languageManager),
                    leadingSymbol: AppSymbols.openExternalApp
                )
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.updatesChangelogButton)

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var primaryActionButton: some View {
        if case .readyToInstall = settingsStore.appUpdateStatus {
            Button {
                Task { await settingsStore.installReadyAppUpdate() }
            } label: {
                DSButtonLabel(
                    AppStrings.Updates.popoverRestartAction(manager: languageManager),
                    leadingSymbol: AppSymbols.updateRestart
                )
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.updatesCheckNowButton)
        } else {
            Button {
                Task { await settingsStore.checkForAppUpdates() }
            } label: {
                DSButtonLabel(
                    settingsStore.appUpdateStatus.isBusy
                        ? AppStrings.Updates.settingsCheckingAction(manager: languageManager)
                        : AppStrings.Updates.settingsCheckNowAction(manager: languageManager),
                    leadingSymbol: AppSymbols.updateAvailable
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .disabled(settingsStore.appUpdateStatus.isBusy)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.updatesCheckNowButton)
        }
    }

    @ViewBuilder
    private var statusNoticeIfNeeded: some View {
        switch settingsStore.appUpdateStatus {
        case .upToDate:
            Text(AppStrings.Updates.settingsUpToDateStatus(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
        case let .readyToInstall(release):
            Text(AppStrings.Updates.settingsReadyStatus(version: release.version, manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.accentPrimary)
        case let .failed(message):
            Text(AppStrings.Updates.settingsFailedStatus(message: message, manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.toneColor(for: .danger))
        default:
            EmptyView()
        }
    }
}
