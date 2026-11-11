//
//  SettingsModalView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Адаптивное модальное окно настроек на базе дизайн-токенов ThemePalette (AC-8, AC-10 / Zero Magic)
//

import SwiftUI

/// Модальное окно настроек приложения (20% левая колонка навигации по подгруппам / 80% правая область контента).
struct SettingsModalView: View {
    @Binding var isPresented: Bool
    let parentSize: CGSize
    let initialSection: SettingsSection
    let projects: [ProjectResourceConfig]
    let models: [LLMModelDescriptor]
    let mcpServers: [HarnessEntityDescriptor]
    let mcpSnapshots: [String: MCPServerSessionSnapshot]
    let onSaveModel: ((LLMModelDescriptor, String) -> Void)?
    let onSetDefaultModel: ((UUID) -> Void)?
    let onDeleteModel: ((UUID) -> Void)?
    let onSaveMCPConnector: ((MCPServerConfigurationDraft, [String: String]) -> Void)?
    let onTestMCPConnector: ((HarnessEntityDescriptor) -> Void)?
    let onDeleteMCPConnector: ((HarnessEntityDescriptor) -> Void)?
    let onSetProjectTrust: ((UUID, Bool) -> Void)?
    let onAddProjectAllowedDomain: ((UUID, String) -> Void)?
    let onRemoveProjectAllowedDomain: ((UUID, String) -> Void)?
    let sandboxRoutingPolicy: SandboxRoutingPolicy
    let microVMRuntimeStatus: MicroVMRuntimeStatus
    let onSelectSandboxRoutingPolicy: ((SandboxRoutingPolicy) -> Void)?
    let onDownloadMicroVMRuntime: (() -> Void)?
    let onRemoveMicroVMRuntime: (() -> Void)?
    let themeManager: ThemeManager
    let languageManager: LanguageManager

    @Environment(\.theme) private var theme
    @State private var viewModel: SettingsViewModel

    init(
        isPresented: Binding<Bool>,
        parentSize: CGSize,
        initialSection: SettingsSection = .general,
        projects: [ProjectResourceConfig] = [],
        models: [LLMModelDescriptor] = [],
        mcpServers: [HarnessEntityDescriptor] = [],
        mcpSnapshots: [String: MCPServerSessionSnapshot] = [:],
        onSaveModel: ((LLMModelDescriptor, String) -> Void)? = nil,
        onSetDefaultModel: ((UUID) -> Void)? = nil,
        onDeleteModel: ((UUID) -> Void)? = nil,
        onSaveMCPConnector: ((MCPServerConfigurationDraft, [String: String]) -> Void)? = nil,
        onTestMCPConnector: ((HarnessEntityDescriptor) -> Void)? = nil,
        onDeleteMCPConnector: ((HarnessEntityDescriptor) -> Void)? = nil,
        onSetProjectTrust: ((UUID, Bool) -> Void)? = nil,
        onAddProjectAllowedDomain: ((UUID, String) -> Void)? = nil,
        onRemoveProjectAllowedDomain: ((UUID, String) -> Void)? = nil,
        sandboxRoutingPolicy: SandboxRoutingPolicy = .autoHybrid,
        microVMRuntimeStatus: MicroVMRuntimeStatus = .notInstalled,
        onSelectSandboxRoutingPolicy: ((SandboxRoutingPolicy) -> Void)? = nil,
        onDownloadMicroVMRuntime: (() -> Void)? = nil,
        onRemoveMicroVMRuntime: (() -> Void)? = nil,
        themeManager: ThemeManager? = nil,
        languageManager: LanguageManager? = nil
    ) {
        self._isPresented = isPresented
        self.parentSize = parentSize
        self.initialSection = initialSection
        self.projects = projects
        self.models = models
        self.mcpServers = mcpServers
        self.mcpSnapshots = mcpSnapshots
        self.onSaveModel = onSaveModel
        self.onSetDefaultModel = onSetDefaultModel
        self.onDeleteModel = onDeleteModel
        self.onSaveMCPConnector = onSaveMCPConnector
        self.onTestMCPConnector = onTestMCPConnector
        self.onDeleteMCPConnector = onDeleteMCPConnector
        self.onSetProjectTrust = onSetProjectTrust
        self.onAddProjectAllowedDomain = onAddProjectAllowedDomain
        self.onRemoveProjectAllowedDomain = onRemoveProjectAllowedDomain
        self.sandboxRoutingPolicy = sandboxRoutingPolicy
        self.microVMRuntimeStatus = microVMRuntimeStatus
        self.onSelectSandboxRoutingPolicy = onSelectSandboxRoutingPolicy
        self.onDownloadMicroVMRuntime = onDownloadMicroVMRuntime
        self.onRemoveMicroVMRuntime = onRemoveMicroVMRuntime
        self.themeManager = themeManager ?? .shared
        self.languageManager = languageManager ?? .shared
        self._viewModel = State(
            initialValue: SettingsViewModel(
                initialSection: initialSection,
                projects: projects,
                sandboxRoutingPolicy: sandboxRoutingPolicy,
                microVMRuntimeStatus: microVMRuntimeStatus
            )
        )
    }

    private var targetWidth: CGFloat {
        max(theme.dimensions.settingsMinWidth, parentSize.width * theme.dimensions.settingsParentScale)
    }

    private var targetHeight: CGFloat {
        max(theme.dimensions.settingsMinHeight, parentSize.height * theme.dimensions.settingsParentScale)
    }

    var body: some View {
        GeometryReader { modalGeo in
            let totalWidth = modalGeo.size.width
            let leftWidth = totalWidth * theme.dimensions.settingsLeftColumnRatio
            let rightWidth = totalWidth - leftWidth

            HStack(spacing: .zero) {
                settingsSidebar(width: leftWidth)
                AppDivider(.vertical)
                settingsDetailColumn(width: rightWidth)
            }
        }
        .frame(width: targetWidth, height: targetHeight)
        .background(theme.surfaceContent)
        .clipShape(RoundedRectangle(cornerRadius: theme.dimensions.settingsCornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: theme.dimensions.settingsCornerRadius, style: .continuous).stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsModal)
        .onChange(of: projects) { _, newProjects in viewModel.projects = newProjects }
        .onChange(of: initialSection) { _, newSection in viewModel.selectSection(newSection) }
        .onChange(of: sandboxRoutingPolicy) { _, newPolicy in viewModel.sandboxRoutingPolicy = newPolicy }
        .onChange(of: microVMRuntimeStatus) { _, newStatus in viewModel.microVMRuntimeStatus = newStatus }
    }

    private func settingsSidebar(width: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.dimensions.settingsSidebarGroupSpacing) {
                ForEach(viewModel.sidebarGroups) { group in settingsSidebarGroupView(group) }
            }
            .padding(.horizontal, theme.dimensions.sidebarHorizontalPadding)
            .padding(.top, theme.dimensions.settingsHeaderTopPadding)
            .padding(.bottom, theme.dimensions.settingsHeaderBottomPadding)
        }
        .frame(width: width)
        .background(theme.surfaceSidebar)
    }

    private func settingsSidebarGroupView(_ group: SettingsSidebarGroup) -> some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsSidebarGroupHeaderBottomPadding) {
            Text(group.kind.title)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.textMuted)
                .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
                .accessibilityIdentifier(group.kind.headerAccessibilityID)

            VStack(alignment: .leading, spacing: theme.dimensions.settingsSidebarItemSpacing) {
                if group.sections.isEmpty {
                    Text(AppStrings.emptyGroupPlaceholder)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.textMuted)
                        .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
                        .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsGroupEmptyPlaceholder)
                } else {
                    ForEach(group.sections) { section in
                        SidebarActionRowButton(
                            title: section.title,
                            tooltip: section.title,
                            isSelected: viewModel.selectedSection == section,
                            action: { viewModel.selectSection(section) }
                        )
                        .accessibilityIdentifier(section.navigationAccessibilityID)
                    }
                }
            }
            .padding(.leading, theme.dimensions.settingsSidebarGroupItemsLeadingIndent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func settingsDetailColumn(width: CGFloat) -> some View {
        VStack(spacing: .zero) {
            HStack {
                Spacer()
                AppIconButton(
                    systemImage: AppSymbols.close,
                    tooltip: AppStrings.closeModalTooltip,
                    controlSize: .regular,
                    imageScale: .medium,
                    action: { isPresented = false }
                )
                .accessibilityIdentifier(AppAccessibilityIDs.settingsCloseButton)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, theme.dimensions.settingsHeaderHorizontalPadding)
            .padding(.top, theme.dimensions.settingsHeaderTopPadding)
            .padding(.bottom, theme.dimensions.settingsHeaderBottomPadding)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
                    SettingsPageHeaderView(section: viewModel.selectedSection)
                    sectionContentView
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, theme.dimensions.settingsContentPadding)
                .padding(.bottom, theme.dimensions.settingsContentPadding)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: width)
        .background(theme.surfaceContent)
    }

    @ViewBuilder
    private var sectionContentView: some View {
        switch viewModel.selectedSection {
        case .general:
            GeneralSettingsView(
                routingPolicy: viewModel.sandboxRoutingPolicy,
                microVMStatus: viewModel.microVMRuntimeStatus,
                onSelectRoutingPolicy: { policy in
                    viewModel.sandboxRoutingPolicy = policy
                    onSelectSandboxRoutingPolicy?(policy)
                },
                onDownloadRuntime: onDownloadMicroVMRuntime,
                onRemoveRuntime: onRemoveMicroVMRuntime
            )
        case .conversations:
            EmptyView()
        case let .project(project):
            ProjectSettingsView(
                project: project,
                onSetTrust: { isTrusted in
                    onSetProjectTrust?(project.id, isTrusted)
                },
                onAddAllowedDomain: { domain in
                    onAddProjectAllowedDomain?(project.id, domain)
                },
                onRemoveAllowedDomain: { domain in
                    onRemoveProjectAllowedDomain?(project.id, domain)
                }
            )
        case .appearance:
            AppearanceSettingsView(themeManager: themeManager, languageManager: languageManager)
        case .models:
            ModelsSettingsView(models: models, onSaveModel: onSaveModel, onSetDefaultModel: onSetDefaultModel, onDeleteModel: onDeleteModel)
        case .connectors:
            ConnectorsSettingsView(
                servers: mcpServers,
                snapshots: mcpSnapshots,
                onSaveConnector: onSaveMCPConnector,
                onTestConnector: onTestMCPConnector,
                onDeleteConnector: onDeleteMCPConnector
            )
        }
    }
}
