// ABOUTME: FeatureSettings/Sections/ProjectSettingsSectionView.swift
// ROLE: Раздел настроек конкретного проекта (Trusted Repository и белый список доменов сети) в едином окне настроек.
// BOUNDARIES: Pure SwiftUI поверх ProjectsStore и DesignSystem; без импортов Engine* или AppKit.
// CONTEXT: Встраивается в SettingsModalWidget для управления правами доступа и сетевым белым списком активного проекта.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Раздел настроек проекта: статус доверия и разрешённые исходящие домены.
struct ProjectSettingsSectionView: View {
    private enum LayoutTokens {
        static let domainListMaxHeight: CGFloat = 180
    }

    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let projectID: UUID
    let initialEditingServerKey: String?
    let onScrollToAnchor: (String) -> Void

    @State private var newDomainText: String = ""

    init(
        projectID: UUID,
        initialEditingServerKey: String? = nil,
        onScrollToAnchor: @escaping (String) -> Void = { _ in }
    ) {
        self.projectID = projectID
        self.initialEditingServerKey = initialEditingServerKey
        self.onScrollToAnchor = onScrollToAnchor
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var currentProject: ProjectResourceConfig? {
        projectsStore.projects.first(where: { $0.id == projectID })
    }

    var body: some View {
        if let project = currentProject {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                SettingsSectionHeader(title: project.name)

                Text(project.rootDirectoryPath)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                trustCard(for: project)
                delegationDepthCard(for: project)
                ambientRoutineCard(for: project)
                networkDomainsCard(for: project)
                ProjectMCPSettingsCardView(
                    project: project,
                    initialEditingServerKey: initialEditingServerKey,
                    onScrollToAnchor: onScrollToAnchor
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: projectID) { _, _ in
                newDomainText = ""
            }
        } else {
            DSEmptyState(
                systemImage: AppSymbols.folder,
                title: AppStrings.Settings.sidebarEmptyProjectsPlaceholder(manager: languageManager)
            )
        }
    }

    private func trustCard(for project: ProjectResourceConfig) -> some View {
        let trustBinding = Binding(
            get: { project.isTrusted },
            set: { newValue in
                Task { await projectsStore.setProjectTrusted(id: project.id, isTrusted: newValue) }
            }
        )

        return DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(AppStrings.Settings.projectSettingsTrustSectionTitle(manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                DSToggle(
                    title: AppStrings.Projects.projectTrustToggle(manager: languageManager),
                    subtitle: AppStrings.Settings.projectSettingsTrustSubtitle(manager: languageManager),
                    isOn: trustBinding,
                    accessibilityID: AppAccessibilityIDs.Settings.projectTrustToggle
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func delegationDepthCard(for project: ProjectResourceConfig) -> some View {
        let depthRange = AgentToolTokens.minDelegationDepth ... AgentToolTokens.maxConfigurableDelegationDepth
        let depthItems = depthRange.map { depth in
            DSSegmentItem(id: depth, title: "\(depth)")
        }
        let depthBinding = Binding(
            get: { project.maxDelegationDepth },
            set: { newValue in
                Task { await projectsStore.setProjectMaxDelegationDepth(id: project.id, maxDelegationDepth: newValue) }
            }
        )

        return DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(AppStrings.Settings.projectSettingsDelegationDepthSectionTitle(manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                Text(AppStrings.Settings.projectSettingsDelegationDepthSubtitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)

                DSSegmentedControl(
                    items: depthItems,
                    selection: depthBinding,
                    size: .regular,
                    accessibilityID: AppAccessibilityIDs.Settings.projectMaxDelegationDepthControl
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ambientRoutineCard(for project: ProjectResourceConfig) -> some View {
        let cooldownItems = AmbientRoutinePolicy.cooldownPresetsSeconds.map { seconds in
            DSSegmentItem(
                id: seconds,
                title: AppStrings.Settings.projectSettingsAmbientCooldownOption(
                    seconds: seconds,
                    manager: languageManager
                )
            )
        }
        return DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(AppStrings.Settings.projectSettingsAmbientTitle(manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                DSToggle(
                    title: AppStrings.Settings.projectSettingsAmbientToggleTitle(manager: languageManager),
                    subtitle: AppStrings.Settings.projectSettingsAmbientToggleSubtitle(manager: languageManager),
                    isOn: ambientEnabledBinding(for: project),
                    accessibilityID: AppAccessibilityIDs.Settings.projectAmbientRoutineToggle
                )

                Text(AppStrings.Settings.projectSettingsAmbientCooldownLabel(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                DSSegmentedControl(
                    items: cooldownItems,
                    selection: ambientCooldownBinding(for: project),
                    size: .regular,
                    accessibilityID: AppAccessibilityIDs.Settings.projectAmbientCooldownControl
                )
                .disabled(!project.ambientRoutinePolicy.isEnabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ambientEnabledBinding(for project: ProjectResourceConfig) -> Binding<Bool> {
        Binding(
            get: { project.ambientRoutinePolicy.isEnabled },
            set: { isEnabled in
                var updated = project.ambientRoutinePolicy
                updated.isEnabled = isEnabled
                Task { await projectsStore.setProjectAmbientRoutinePolicy(id: project.id, policy: updated) }
            }
        )
    }

    private func ambientCooldownBinding(for project: ProjectResourceConfig) -> Binding<Int> {
        Binding(
            get: {
                let current = project.ambientRoutinePolicy.cooldownSeconds
                return AmbientRoutinePolicy.cooldownPresetsSeconds.contains(current)
                    ? current
                    : AmbientRoutinePolicy.defaultCooldownSeconds
            },
            set: { newSeconds in
                var updated = project.ambientRoutinePolicy
                updated.cooldownSeconds = newSeconds
                Task { await projectsStore.setProjectAmbientRoutinePolicy(id: project.id, policy: updated) }
            }
        )
    }

    private func networkDomainsCard(for project: ProjectResourceConfig) -> some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(AppStrings.Settings.projectSettingsNetworkSectionTitle(manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                Text(AppStrings.Settings.projectSettingsNetworkSubtitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)

                HStack(spacing: DSSpacing.sm) {
                    DSTextField(
                        placeholder: AppStrings.Settings.projectSettingsDomainPlaceholder(manager: languageManager),
                        text: $newDomainText,
                        accessibilityID: AppAccessibilityIDs.Settings.projectAllowedDomainField,
                        onSubmit: { addDomain(projectID: project.id) }
                    )

                    Button {
                        addDomain(projectID: project.id)
                    } label: {
                        DSButtonLabel(AppStrings.Settings.projectSettingsAddDomain(manager: languageManager))
                    }
                    .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                    .disabled(newDomainText.trimmedNonEmpty == nil)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityIdentifier(AppAccessibilityIDs.Settings.projectAddAllowedDomainButton)
                }

                if project.allowedNetworkDomains.isEmpty {
                    Text(AppStrings.Settings.projectSettingsNoDomains(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                        .padding(.vertical, DSSpacing.xs)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: DSSpacing.xs) {
                            ForEach(project.allowedNetworkDomains, id: \.self) { domain in
                                domainRow(domain, projectID: project.id)
                            }
                        }
                    }
                    .frame(maxHeight: LayoutTokens.domainListMaxHeight)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func domainRow(_ domain: String, projectID: UUID) -> some View {
        HStack(spacing: DSSpacing.sm) {
            Image(systemName: AppSymbols.globe)
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)

            Text(domain)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            Button {
                Task { await projectsStore.removeAllowedNetworkDomain(domain, projectID: projectID) }
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.trash)
            }
            .buttonStyle(.ds(.bare(tone: .danger, size: .m)))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.projectRemoveAllowedDomainButton(domain))
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(theme.surfaceInput)
        )
    }

    private func addDomain(projectID: UUID) {
        guard let candidate = newDomainText.trimmedNonEmpty else { return }
        newDomainText = ""
        Task { await projectsStore.addAllowedNetworkDomain(candidate, projectID: projectID) }
    }
}

#Preview("ProjectSettingsSectionView") {
    ProjectSettingsSectionView(projectID: ProjectsCatalogSnapshot.previewSample.projects[0].id)
        .environment(ProjectsStore.previewMock())
        .environment(LanguageManager.shared)
        .environment(\.theme, ThemePalette.warmGraphite)
        .padding()
}
