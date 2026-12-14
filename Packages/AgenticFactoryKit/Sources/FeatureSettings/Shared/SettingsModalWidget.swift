// ABOUTME: FeatureSettings/Shared/SettingsModalWidget.swift
// ROLE: Корневой двухколоночный виджет единого окна настроек (сайдбар + правая панель с 6 разделами).
// BOUNDARIES: Pure SwiftUI поверх DesignSystem и @Observable сторов PresentationState; без AppKit и Engine*.
// CONTEXT: Корневой виджет настроек, презентуемый через ModalRouter для глобальной конфигурации всех подсистем приложения.

package import PresentationState
package import SwiftUI
import DesignSystem

package struct SettingsModalWidget: View {
    private let initialSection: SettingsSection

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var selectedSection: SettingsSection

    package init(initialSection: SettingsSection = .general) {
        self.initialSection = initialSection
        _selectedSection = State(initialValue: initialSection)
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        DSModalFrame(
            title: AppStrings.Settings.modalTitle(manager: languageManager),
            systemImage: AppSymbols.settings,
            configuration: DSModalConfiguration(size: .extraLarge, placement: .center, scrollsContent: false),
            onClose: {
                modalRouter.dismissSheet()
            }
        ) {
            HStack(spacing: 0) {
                SettingsSidebarView(
                    selection: $selectedSection,
                    projects: projectsStore.projects
                )

                DSDivider(axis: .vertical)

                detailPane
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Settings.modal)
        .onChange(of: initialSection) { _, updatedSection in
            selectedSection = updatedSection
        }
    }

    private var detailPane: some View {
        VStack(alignment: .leading, spacing: 0) {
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
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.md)
            }

            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    sectionContent(scrollTo: { anchorID in
                        withAnimation(DSAnimation.panelSpring) {
                            proxy.scrollTo(anchorID, anchor: .bottom)
                        }
                    })
                    .padding(DSSpacing.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func sectionContent(scrollTo: @escaping (String) -> Void) -> some View {
        switch selectedSection {
        case .general:
            RuntimeSandboxSectionView()
        case .appearance:
            GeneralAppearanceSectionView()
        case .shortcuts:
            ShortcutsSectionView()
        case let .models(editingModelID):
            ModelsCatalogSectionView(
                initialEditingModelID: editingModelID,
                onScrollToAnchor: scrollTo
            )
        case let .connectors(editingServerKey):
            ConnectorsSectionView(
                initialEditingServerKey: editingServerKey,
                onScrollToAnchor: scrollTo
            )
        case .evalCases:
            EvalCasesSectionView()
        case let .project(projectID, editingServerKey):
            ProjectSettingsSectionView(
                projectID: projectID,
                initialEditingServerKey: editingServerKey,
                onScrollToAnchor: scrollTo
            )
        case .conversations:
            ConversationsSettingsSectionView()
        }
    }
}

#Preview("Settings Modal") {
    SettingsModalWidget()
        .environment(SettingsStore.previewMock())
        .environment(ProjectsStore.previewMock())
        .environment(OrchestrationStore.previewMock())
        .environment(ModalRouter.previewMock())
        .environment(LanguageManager.shared)
        .padding()
}
