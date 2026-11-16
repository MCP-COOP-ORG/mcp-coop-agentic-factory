// ABOUTME: FeatureDiagnostics/Browser/BrowserTakeoverModalWidget.swift
// ROLE: Modal widget for inspecting [SA-4] hardened browser host facts, human handoff banners, and interactive takeover.
// BOUNDARIES: Pure SwiftUI view reading DiagnosticsStore and ModalRouter inside DSModalFrame; zero WebKit imports.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Section 4, FeatureDiagnostics)

import DesignSystem
import Domain
package import Foundation
import PresentationState
package import SwiftUI

private enum Symbols {
    static let globe = "globe"
}

/// Modal view for the `.browserTakeover` destination displaying Split-Horizon facts and takeover toggle.
package struct BrowserTakeoverModalWidget: View {
    private let sessionID: UUID

    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    package init(sessionID: UUID) {
        self.sessionID = sessionID
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        DSModalFrame(
            title: AppStrings.Diagnostics.browserModalTitle(manager: languageManager),
            systemImage: Symbols.globe,
            tone: diagnosticsStore.isBrowserTakeoverActive ? .warning : .info,
            closeTooltip: AppStrings.Diagnostics.browserCloseTooltip(manager: languageManager),
            accessibilityID: AppAccessibilityIDs.Diagnostics.browserModal,
            closeAccessibilityID: AppAccessibilityIDs.Diagnostics.browserCloseButton,
            onClose: {
                modalRouter.dismissSheet()
            }
        ) {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                if let facts = diagnosticsStore.browserHostFacts {
                    hostFactsSection(facts)

                    if let handoff = facts.pendingHandoff {
                        DSBanner(
                            tone: .warning,
                            leadingSymbol: AppSymbols.securityShield,
                            title: AppStrings.Diagnostics.browserHandoffBannerTitle(manager: languageManager),
                            message: "\(AppStrings.browserHandoffReasonTitle(handoff.reason, manager: languageManager)) · \(handoff.origin)",
                            accessibilityID: AppAccessibilityIDs.Diagnostics.browserHandoffBanner
                        )
                    }
                } else {
                    DSEmptyState(
                        systemImage: Symbols.globe,
                        title: AppStrings.Diagnostics.browserEmptyTitle(manager: languageManager),
                        subtitle: AppStrings.Diagnostics.browserEmptySubtitle(manager: languageManager)
                    )
                }

                DSDivider()

                DSToggle(
                    title: AppStrings.Diagnostics.browserTakeoverToggle(manager: languageManager),
                    subtitle: AppStrings.Diagnostics.browserTakeoverHint(manager: languageManager),
                    isOn: Binding(
                        get: { diagnosticsStore.isBrowserTakeoverActive },
                        set: { newValue in
                            Task {
                                await diagnosticsStore.setBrowserInteractiveTakeover(newValue)
                            }
                        }
                    ),
                    accessibilityID: AppAccessibilityIDs.Diagnostics.browserTakeoverToggle
                )
            }
            .task(id: sessionID) {
                if diagnosticsStore.activeSessionID != sessionID {
                    await diagnosticsStore.loadDiagnostics(sessionID: sessionID)
                }
            }
        } footer: {
            HStack {
                DSBadge(
                    text: diagnosticsStore.isBrowserTakeoverActive
                        ? AppStrings.Diagnostics.browserInteractiveActiveLabel(manager: languageManager)
                        : AppStrings.Diagnostics.browserReadOnlyShieldLabel(manager: languageManager),
                    tone: diagnosticsStore.isBrowserTakeoverActive ? .warning : .info
                )

                Spacer()

                DSButton(
                    title: AppStrings.Diagnostics.browserCloseSessionButton(manager: languageManager),
                    leadingSymbol: AppSymbols.stop,
                    variant: .destructive,
                    size: .regular,
                    accessibilityID: AppAccessibilityIDs.Diagnostics.browserCloseSessionButton
                ) {
                    Task {
                        await diagnosticsStore.closeBrowserSession()
                        modalRouter.dismissSheet()
                    }
                }
            }
        }
    }

    private func hostFactsSection(_ facts: BrowserHostFactsSnapshot) -> some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                HStack(spacing: DSSpacing.sm) {
                    DSBadge(
                        text: AppStrings.browserHorizonBadge(facts.horizonMode, manager: languageManager),
                        tone: .info
                    )
                    Spacer()
                }

                Text(
                    facts.currentURL
                        ?? AppStrings.Diagnostics.browserAddressPlaceholder(manager: languageManager)
                )
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)
                .textSelection(.enabled)

                HStack(spacing: DSSpacing.sm) {
                    DSChip(
                        text: AppStrings.Diagnostics.browserHostFactsVisited(
                            facts.visitedOrigins.count,
                            manager: languageManager
                        ),
                        tone: .neutral
                    )
                    DSChip(
                        text: AppStrings.Diagnostics.browserHostFactsBlocked(
                            facts.blockedOrigins.count,
                            manager: languageManager
                        ),
                        tone: facts.blockedOrigins.isEmpty ? .neutral : .warning
                    )
                    DSChip(
                        text: AppStrings.Diagnostics.browserHostFactsDownloads(
                            facts.quarantinedDownloadPaths.count,
                            manager: languageManager
                        ),
                        tone: .neutral
                    )
                    DSChip(
                        text: AppStrings.Diagnostics.browserHostFactsInjection(
                            facts.detectedInjectionSignals.count,
                            manager: languageManager
                        ),
                        tone: facts.detectedInjectionSignals.isEmpty ? .neutral : .danger
                    )
                }
            }
        }
    }
}

#Preview("Diagnostics Widgets") {
    let diagnosticsStore = DiagnosticsStore.previewMock()
    let modalRouter = ModalRouter.previewMock()

    TabView {
        DiagnosticsLogsWidget()
            .tabItem { Text("Logs") }
        DiagnosticsArtifactsWidget()
            .tabItem { Text("Artifacts") }
        BrowserTakeoverModalWidget(sessionID: UUID())
            .tabItem { Text("Browser") }
    }
    .frame(width: 680, height: 520)
    .environment(diagnosticsStore)
    .environment(modalRouter)
    .environment(LanguageManager.shared)
    .appAppearanceEnvironment(palette: .light, locale: .current)
}
