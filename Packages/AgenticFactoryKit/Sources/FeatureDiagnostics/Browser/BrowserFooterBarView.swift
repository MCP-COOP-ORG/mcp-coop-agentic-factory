// ABOUTME: FeatureDiagnostics/Browser/BrowserFooterBarView.swift
// ROLE: Нижняя панель управления XL-окна браузера: переключатель Observe/Takeover, пресеты Desktop/Tablet/Mobile, скриншот, открытие во внешнем браузере, Resume Agent и закрытие сессии.
// BOUNDARIES: Чистый SwiftUI-компонент; делегирует действия в DiagnosticsStore и ModalRouter без WebKit/AppKit.
// CONTEXT: Служит нижней панелью управления BrowserTakeoverModalWidget для ручного вмешательства и смены режимов просмотра.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Нижняя панель управления XL-окна живого браузера песочницы.
struct BrowserFooterBarView: View {
    @Environment(BrowserSessionStore.self) private var browserSession
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var modeBinding: Binding<BrowserInteractionMode> {
        Binding(
            get: { browserSession.browserInteractionMode },
            set: { newMode in
                Task { await browserSession.setBrowserInteractionMode(newMode) }
            }
        )
    }

    private var viewportBinding: Binding<BrowserViewportPreset> {
        Binding(
            get: { browserSession.browserViewportPreset },
            set: { newPreset in
                Task { await browserSession.setBrowserViewportPreset(newPreset) }
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            DSDivider()
            ZStack {
                HStack(spacing: DSSpacing.md) {
                    interactionModeControls
                    Spacer(minLength: 0)
                    actionButtons
                }
                viewportSwitcher
            }
            .padding(.horizontal, DSSpacing.md)
            .padding(.vertical, DSSpacing.sm)
            .background(theme.surfaceElevated)
        }
    }

    private var interactionModeControls: some View {
        DSSegmentedControl(
            items: [
                DSSegmentItem(
                    id: BrowserInteractionMode.observe,
                    title: AppStrings.browserInteractionModeTitle(.observe, manager: languageManager),
                    systemImage: AppSymbols.readOnly
                ),
                DSSegmentItem(
                    id: BrowserInteractionMode.takeover,
                    title: AppStrings.browserInteractionModeTitle(.takeover, manager: languageManager),
                    systemImage: AppSymbols.handRaised
                )
            ],
            selection: modeBinding,
            size: .compact,
            accessibilityID: AppAccessibilityIDs.Diagnostics.browserModeSwitcher
        )
        .help(AppStrings.browserInteractionModeDescription(
            browserSession.browserInteractionMode,
            manager: languageManager
        ))
    }

    private var viewportSwitcher: some View {
        DSSegmentedControl(
            items: [
                DSSegmentItem(
                    id: BrowserViewportPreset.desktop,
                    title: AppStrings.browserViewportPresetTitle(.desktop, manager: languageManager),
                    systemImage: AppSymbols.desktopComputer
                ),
                DSSegmentItem(
                    id: BrowserViewportPreset.tablet,
                    title: AppStrings.browserViewportPresetTitle(.tablet, manager: languageManager),
                    systemImage: AppSymbols.ipad
                ),
                DSSegmentItem(
                    id: BrowserViewportPreset.mobile,
                    title: AppStrings.browserViewportPresetTitle(.mobile, manager: languageManager),
                    systemImage: AppSymbols.iphone
                )
            ],
            selection: viewportBinding,
            size: .compact,
            accessibilityID: AppAccessibilityIDs.Diagnostics.browserViewportSwitcher
        )
    }

    private var actionButtons: some View {
        HStack(spacing: DSSpacing.sm) {
            if browserSession.browserScreenshotSavedBannerVisible {
                DSBadge(
                    text: AppStrings.browserScreenshotSavedBanner(manager: languageManager),
                    tone: .success
                )
            }
            screenshotButton
            openExternalButton
            if browserSession.browserHostFacts?.pendingHandoff != nil {
                resumeAgentButton
            }
            closeSessionButton
        }
    }

    private var screenshotButton: some View {
        Button {
            Task { await browserSession.captureBrowserScreenshot() }
        } label: {
            DSButtonLabel(
                AppStrings.browserScreenshotButton(manager: languageManager),
                leadingSymbol: AppSymbols.camera
            )
        }
        .buttonStyle(.ds(.pill(tone: .neutral, size: .s)))
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserScreenshotButton)
    }

    private var openExternalButton: some View {
        Button {
            Task { await browserSession.openCurrentURLInDefaultBrowser() }
        } label: {
            DSButtonLabel(
                AppStrings.browserOpenExternalButton(manager: languageManager),
                leadingSymbol: AppSymbols.openExternalApp
            )
        }
        .buttonStyle(.ds(.pill(tone: .neutral, size: .s)))
        .disabled(!browserSession.canOpenCurrentURLInDefaultBrowser)
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserOpenExternalButton)
    }

    private var resumeAgentButton: some View {
        Button {
            Task { await browserSession.resumeBrowserFromHandoff() }
        } label: {
            DSButtonLabel(
                AppStrings.browserResumeAgentButton(manager: languageManager),
                leadingSymbol: AppSymbols.playFill
            )
        }
        .buttonStyle(.ds(.pill(tone: .accent, size: .s)))
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserResumeAgentButton)
    }

    private var closeSessionButton: some View {
        Button {
            Task {
                await browserSession.closeBrowserSession()
                modalRouter.dismissSheet()
            }
        } label: {
            DSButtonLabel(
                AppStrings.Diagnostics.browserCloseSessionButton(manager: languageManager),
                leadingSymbol: AppSymbols.stop
            )
        }
        .buttonStyle(.ds(.pill(tone: .danger, size: .s)))
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserCloseSessionButton)
    }
}
