// ABOUTME: FeatureSettings/Sections/ProjectSettingsModalWidget.swift
// ROLE: Модальное окно настроек конкретного проекта (Trusted Repository и белый список доменов сети).
// BOUNDARIES: Pure SwiftUI поверх ProjectsStore, ModalRouter и DesignSystem; без импортов Engine* или AppKit.
// CONTEXT: Модуль FeatureSettings (Sections) пакета AgenticFactoryKit.

package import DesignSystem
package import Domain
package import SwiftUI
import PresentationState

/// Модальное окно настроек проекта: статус доверия и разрешённые исходящие домены.
package struct ProjectSettingsModalWidget: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private enum LayoutTokens {
        static let domainListMaxHeight: CGFloat = 140
    }

    private let initialProject: ProjectResourceConfig
    @State private var newDomainText: String = ""

    package init(project: ProjectResourceConfig) {
        self.initialProject = project
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var currentProject: ProjectResourceConfig {
        projectsStore.projects.first(where: { $0.id == initialProject.id }) ?? initialProject
    }

    private var trustBinding: Binding<Bool> {
        Binding(
            get: { currentProject.isTrusted },
            set: { newValue in
                Task { await projectsStore.setProjectTrusted(id: currentProject.id, isTrusted: newValue) }
            }
        )
    }

    package var body: some View {
        DSModalFrame(
            title: "\(AppStrings.Settings.projectSettingsTitle(manager: languageManager)) — \(currentProject.name)",
            systemImage: AppSymbols.settings,
            width: DSControlMetrics.modalDefaultWidth,
            closeTooltip: AppStrings.Settings.closeTooltip(manager: languageManager),
            accessibilityID: AppAccessibilityIDs.Settings.projectSettingsModal,
            closeAccessibilityID: AppAccessibilityIDs.Settings.closeButton,
            onClose: { modalRouter.dismissSheet() }
        ) {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                Text(currentProject.rootDirectoryPath)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
                    .textSelection(.enabled)

                trustSection
                networkDomainsSection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var trustSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            Text(AppStrings.Settings.projectSettingsTrustSectionTitle(manager: languageManager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)

            Text(AppStrings.Settings.projectSettingsTrustSubtitle(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)

            Toggle(isOn: trustBinding) {
                Text(AppStrings.Projects.projectTrustToggle(manager: languageManager))
                    .font(DSTypography.callout)
                    .foregroundStyle(theme.textPrimary)
            }
            .toggleStyle(.switch)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.projectTrustToggle)
        }
    }

    private var networkDomainsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            Text(AppStrings.Settings.projectSettingsNetworkSectionTitle(manager: languageManager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)

            Text(AppStrings.Settings.projectSettingsNetworkSubtitle(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: DSSpacing.sm) {
                DSTextField(
                    placeholder: AppStrings.Settings.projectSettingsDomainPlaceholder(manager: languageManager),
                    text: $newDomainText,
                    accessibilityID: AppAccessibilityIDs.Settings.projectAllowedDomainField,
                    onSubmit: addDomain
                )

                DSButton(
                    title: AppStrings.Settings.projectSettingsAddDomain(manager: languageManager),
                    variant: .primary,
                    accessibilityID: AppAccessibilityIDs.Settings.projectAddAllowedDomainButton,
                    action: addDomain
                )
                .disabled(newDomainText.trimmedNonEmpty == nil)
            }

            if currentProject.allowedNetworkDomains.isEmpty {
                Text(AppStrings.Settings.projectSettingsNoDomains(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .padding(.vertical, DSSpacing.xs)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        ForEach(currentProject.allowedNetworkDomains, id: \.self) { domain in
                            domainRow(domain)
                        }
                    }
                }
                .frame(maxHeight: LayoutTokens.domainListMaxHeight)
            }
        }
    }

    private func domainRow(_ domain: String) -> some View {
        HStack {
            Text(domain)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)

            Spacer()

            DSIconButton(
                systemImage: AppSymbols.trash,
                variant: .chromeless,
                size: .compact,
                iconSize: DSControlMetrics.barIconSize,
                accessibilityID: AppAccessibilityIDs.Settings.projectRemoveAllowedDomainButton(domain)
            ) {
                Task { await projectsStore.removeAllowedNetworkDomain(domain, projectID: currentProject.id) }
            }
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(theme.surfaceInput)
        )
    }

    private func addDomain() {
        guard let candidate = newDomainText.trimmedNonEmpty else { return }
        newDomainText = ""
        Task { await projectsStore.addAllowedNetworkDomain(candidate, projectID: currentProject.id) }
    }
}

#Preview("ProjectSettingsModalWidget") {
    ProjectSettingsModalWidget(project: ProjectsCatalogSnapshot.previewSample.projects[0])
        .environment(ProjectsStore.previewMock())
        .environment(ModalRouter.previewMock())
        .environment(LanguageManager.shared)
        .environment(\.theme, ThemePalette.warmGraphite)
}
