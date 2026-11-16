// ABOUTME: FeatureSettings/SettingsModalWidget.swift
// ROLE: Root modal widget for application preferences, runtime/sandbox policies, and LLM models.
// BOUNDARIES: Pure SwiftUI view reading SettingsStore and ModalRouter via @Environment.
// CONTEXT: spec/swift6-modular-architecture-sdd.md

package import SwiftUI
import DesignSystem
import PresentationState

package struct SettingsModalWidget: View {
    private enum LayoutTokens {
        static let modalWidth: CGFloat = 680
        static let contentMaxHeight: CGFloat = 480
    }

    private enum Symbols {
        static let sliders = "slider.horizontal.3"
        static let shield = "shield.lefthalf.filled"
        static let cpu = "cpu"
    }

    private enum SectionTab: String, CaseIterable, Identifiable, Sendable {
        case general
        case runtime
        case models

        var id: String { rawValue }
    }

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var selectedTab: SectionTab = .general

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var tabItems: [DSSegmentItem<SectionTab>] {
        [
            DSSegmentItem(
                id: .general,
                title: AppStrings.Settings.generalTabTitle(manager: languageManager),
                systemImage: Symbols.sliders,
                accessibilityID: AppAccessibilityIDs.Settings.generalTab
            ),
            DSSegmentItem(
                id: .runtime,
                title: AppStrings.Settings.runtimeTabTitle(manager: languageManager),
                systemImage: Symbols.shield,
                accessibilityID: AppAccessibilityIDs.Settings.runtimeTab
            ),
            DSSegmentItem(
                id: .models,
                title: AppStrings.Settings.modelsTabTitle(manager: languageManager),
                systemImage: Symbols.cpu,
                accessibilityID: AppAccessibilityIDs.Settings.modelsTab
            )
        ]
    }

    package var body: some View {
        DSModalFrame(
            title: AppStrings.Settings.modalTitle(manager: languageManager),
            systemImage: AppSymbols.settings,
            width: LayoutTokens.modalWidth,
            closeTooltip: AppStrings.Settings.closeTooltip(manager: languageManager),
            accessibilityID: AppAccessibilityIDs.Settings.modal,
            closeAccessibilityID: AppAccessibilityIDs.Settings.closeButton,
            onClose: {
                modalRouter.dismissSheet()
            }
        ) {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSSegmentedControl(
                    items: tabItems,
                    selection: $selectedTab,
                    size: .regular,
                    accessibilityID: AppAccessibilityIDs.Settings.sectionControl
                )

                if let errorMessage = settingsStore.lastErrorMessage {
                    DSBanner(
                        tone: .danger,
                        leadingSymbol: AppSymbols.statusError,
                        title: AppStrings.Settings.errorBannerTitle(manager: languageManager),
                        message: errorMessage,
                        accessibilityID: AppAccessibilityIDs.Settings.errorBanner,
                        onDismiss: {
                            settingsStore.dismissError()
                        }
                    )
                }

                ScrollView {
                    sectionContent
                        .padding(.vertical, DSSpacing.xs)
                }
                .frame(maxHeight: LayoutTokens.contentMaxHeight)
            }
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch selectedTab {
        case .general:
            GeneralAppearanceSectionView()
        case .runtime:
            RuntimeSandboxSectionView()
        case .models:
            ModelsCatalogSectionView()
        }
    }
}

#Preview("Settings Modal") {
    SettingsModalWidget()
        .environment(SettingsStore.previewMock())
        .environment(ModalRouter.previewMock())
        .environment(LanguageManager.shared)
        .padding()
}
