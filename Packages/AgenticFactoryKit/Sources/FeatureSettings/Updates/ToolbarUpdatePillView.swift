// ABOUTME: FeatureSettings/Updates/ToolbarUpdatePillView.swift
// ROLE: Компактная пилюля обновлений в правом верхнем тулбаре и нативный поповер с 1-клик перезапуском и ссылкой на changelog.
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; без импортов AppKit, Sparkle и Engine*.
// CONTEXT: Отображает статус фонового обновления в стиле Antigravity/Linear (невидима при актуальной версии).

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

private enum UpdatePillLayoutTokens {
    static let progressBarHeight: CGFloat = 4
    static let summaryMaxLines = 6
}

/// Индикатор доступного или загруженного в фоне обновления в правом слоте `WorkbenchHeaderBar`.
package struct ToolbarUpdatePillView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var isPopoverPresented = false

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        if settingsStore.appUpdateStatus.showsToolbarPill {
            pillButton
                .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
                    updatePopoverContent
                }
        }
    }

    private var pillButton: some View {
        let presentation = pillPresentation
        return Button {
            isPopoverPresented.toggle()
        } label: {
            DSButtonLabel(
                presentation.title,
                leadingSymbol: presentation.symbol
            )
        }
        .buttonStyle(.ds(.pill(tone: presentation.tone, size: .s)))
        .accessibilityIdentifier(AppAccessibilityIDs.Shell.headerUpdatePillButton)
    }

    private var pillPresentation: (title: String, symbol: String, tone: DSTone) {
        switch settingsStore.appUpdateStatus {
        case let .readyToInstall(release):
            (
                AppStrings.Updates.pillReady(version: release.version, manager: languageManager),
                AppSymbols.updateRestart,
                .accent
            )
        case let .available(release):
            (
                AppStrings.Updates.pillAvailable(version: release.version, manager: languageManager),
                AppSymbols.updateAvailable,
                .neutral
            )
        case .downloading, .extracting:
            (
                AppStrings.Updates.pillDownloading(manager: languageManager),
                AppSymbols.updateAvailable,
                .neutral
            )
        case .installing:
            (
                AppStrings.Updates.pillInstalling(manager: languageManager),
                AppSymbols.updateRestart,
                .accent
            )
        case .idle, .checking, .upToDate, .failed:
            ("", AppSymbols.updateAvailable, .neutral)
        }
    }

    private var updatePopoverContent: some View {
        DSPopoverContainer(width: DSControlMetrics.popoverInspectorWidth) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                popoverHeader
                popoverStatusBody
                popoverPrimaryActions
                DSDivider()
                popoverFooterLinks
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Shell.headerUpdatePopover)
    }

    @ViewBuilder
    private var popoverHeader: some View {
        if let release = settingsStore.appUpdateStatus.activeRelease {
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                HStack(spacing: DSSpacing.xs) {
                    Text(AppStrings.Updates.popoverTitle(version: release.version, manager: languageManager))
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)

                    Spacer(minLength: 0)

                    DSBadge(
                        text: AppStrings.Updates.channelTitle(release.channel, manager: languageManager),
                        tone: release.channel == .beta ? .accent : .neutral
                    )
                }

                Text(
                    AppStrings.Updates.popoverVersionArrow(
                        current: settingsStore.currentAppVersion.marketingVersion,
                        target: release.version,
                        manager: languageManager
                    )
                )
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
            }
        }
    }

    private var popoverStatusBody: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(statusSubtitle)
                .font(DSTypography.body)
                .foregroundStyle(theme.textSecondary)

            progressViewIfNeeded

            if let summary = settingsStore.appUpdateStatus.activeRelease?.releaseNotesSummary,
               !summary.isEmpty {
                Text(summary)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(UpdatePillLayoutTokens.summaryMaxLines)
                    .padding(DSSpacing.xs)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        theme.surfaceContent,
                        in: RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    )
            }
        }
    }

    @ViewBuilder
    private var progressViewIfNeeded: some View {
        switch settingsStore.appUpdateStatus {
        case let .downloading(_, progress):
            linearProgressBar(value: progress)
        case let .extracting(_, progress):
            linearProgressBar(value: progress)
        default:
            EmptyView()
        }
    }

    private func linearProgressBar(value: Double?) -> some View {
        Group {
            if let value {
                ProgressView(value: value)
            } else {
                ProgressView()
            }
        }
        .progressViewStyle(.linear)
        .frame(height: UpdatePillLayoutTokens.progressBarHeight)
    }

    private var statusSubtitle: String {
        switch settingsStore.appUpdateStatus {
        case .readyToInstall:
            AppStrings.Updates.popoverReadySubtitle(manager: languageManager)
        case .available:
            AppStrings.Updates.popoverAvailableSubtitle(manager: languageManager)
        case .downloading:
            AppStrings.Updates.popoverDownloadingSubtitle(manager: languageManager)
        case .extracting:
            AppStrings.Updates.popoverExtractingSubtitle(manager: languageManager)
        case .installing:
            AppStrings.Updates.popoverInstallingSubtitle(manager: languageManager)
        case .idle, .checking, .upToDate, .failed:
            ""
        }
    }

    @ViewBuilder
    private var popoverPrimaryActions: some View {
        switch settingsStore.appUpdateStatus {
        case .readyToInstall:
            Button {
                isPopoverPresented = false
                Task { await settingsStore.installReadyAppUpdate() }
            } label: {
                DSButtonLabel(
                    AppStrings.Updates.popoverRestartAction(manager: languageManager),
                    leadingSymbol: AppSymbols.updateRestart
                )
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
            .frame(maxWidth: .infinity, alignment: .leading)

        case .available:
            Button {
                Task { await settingsStore.downloadAvailableAppUpdate() }
            } label: {
                DSButtonLabel(
                    AppStrings.Updates.popoverDownloadAction(manager: languageManager),
                    leadingSymbol: AppSymbols.updateAvailable
                )
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
            .frame(maxWidth: .infinity, alignment: .leading)

        default:
            EmptyView()
        }
    }

    private var popoverFooterLinks: some View {
        HStack(spacing: DSSpacing.xs) {
            Button {
                isPopoverPresented = false
                Task { await settingsStore.openAppChangelog() }
            } label: {
                DSButtonLabel(
                    AppStrings.Updates.popoverChangelogAction(manager: languageManager),
                    leadingSymbol: AppSymbols.openExternalApp
                )
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))

            Spacer(minLength: 0)

            if !settingsStore.appUpdateStatus.isBusy {
                Button {
                    isPopoverPresented = false
                    Task { await settingsStore.skipAppUpdate() }
                } label: {
                    DSButtonLabel(AppStrings.Updates.popoverSkipAction(manager: languageManager))
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))

                Button {
                    isPopoverPresented = false
                    Task { await settingsStore.dismissAppUpdate() }
                } label: {
                    DSButtonLabel(AppStrings.Updates.popoverLaterAction(manager: languageManager))
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
            }
        }
    }
}
