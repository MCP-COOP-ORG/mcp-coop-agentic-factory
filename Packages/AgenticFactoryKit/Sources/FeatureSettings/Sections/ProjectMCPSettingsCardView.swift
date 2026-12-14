// ABOUTME: FeatureSettings/Sections/ProjectMCPSettingsCardView.swift
// ROLE: Секция локальных (.mcp.json) и унаследованных глобальных MCP-серверов внутри Настроек конкретного проекта.
// BOUNDARIES: Pure SwiftUI поверх OrchestrationStore и DesignSystem; без карусели пресетов, без импортов Engine* или AppKit.
// CONTEXT: Встраивается в ProjectSettingsSectionView для редактирования .mcp.json проекта и переопределения глобальных серверов.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Блок управления локальными MCP-серверами проекта и просмотра унаследованных глобальных серверов.
struct ProjectMCPSettingsCardView: View {
    private enum AnchorTokens {
        static let projectFormID = "settings.project.mcp.inlineForm"
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore: OrchestrationStore?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let project: ProjectResourceConfig
    let initialEditingServerKey: String?
    let onScrollToAnchor: (String) -> Void

    @State private var isComposerPresented = false
    @State private var editingServer: HarnessMCPServerDescriptor?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var isAddingNew: Bool {
        isComposerPresented && editingServer == nil
    }

    private var settings: ProjectMCPSettingsSnapshot {
        orchestrationStore?.projectMCPSettings(for: project.id)
            ?? ProjectMCPSettingsSnapshot(projectID: project.id)
    }

    var body: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                headerRow

                if !project.isTrusted {
                    DSBanner(
                        tone: .warning,
                        leadingSymbol: AppSymbols.statusWarning,
                        title: AppStrings.Settings.projectMCPUntrustedWarningTitle(manager: languageManager),
                        message: AppStrings.Settings.projectMCPUntrustedWarningBody(manager: languageManager)
                    )
                }

                localServersSection

                if !settings.globalServers.isEmpty {
                    DSDivider()
                    inheritedGlobalServersSection
                }

                if isComposerPresented {
                    VStack(alignment: .leading, spacing: DSSpacing.md) {
                        DSDivider()
                        inlineFormSection
                    }
                    .clipped()
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: project.id) {
            isComposerPresented = false
            editingServer = nil
            await orchestrationStore?.loadProjectMCPSettings(projectID: project.id)
            applyInitialEditingServer(initialEditingServerKey)
        }
        .onChange(of: initialEditingServerKey) { _, updatedKey in
            applyInitialEditingServer(updatedKey)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                Text(AppStrings.Settings.projectMCPSectionTitle(manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                Text(AppStrings.Settings.projectMCPSubtitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: DSSpacing.xs) {
                Button {
                    toggleAddComposer()
                } label: {
                    DSButtonLabel(
                        AppStrings.Settings.connectorsAddButton(manager: languageManager),
                        leadingSymbol: AppSymbols.plus
                    )
                }
                .buttonStyle(.ds(.pill(
                    tone: isAddingNew ? .accent : .neutral,
                    size: .m,
                    behavior: DSButtonBehavior(isActive: isAddingNew)
                )))
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier(AppAccessibilityIDs.Settings.addProjectMCPButton)

                Button {
                    Task { await orchestrationStore?.loadProjectMCPSettings(projectID: project.id) }
                } label: {
                    DSButtonLabel(leadingSymbol: AppSymbols.refresh)
                }
                .buttonStyle(.ds(.bare(
                    tone: .neutral,
                    size: .m,
                    behavior: DSButtonBehavior(
                        tooltip: AppStrings.HarnessDeck.mcpSyncTooltip(manager: languageManager)
                    )
                )))
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    @ViewBuilder
    private var localServersSection: some View {
        if settings.localServers.isEmpty {
            Text(AppStrings.Settings.projectMCPEmpty(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            LazyVStack(alignment: .leading, spacing: DSSpacing.xs) {
                ForEach(settings.localServers) { descriptor in
                    localServerRow(for: descriptor)
                }
            }
        }
    }

    private func localServerRow(for descriptor: HarnessEntityDescriptor) -> some View {
        let snapshot = settings.snapshotsByServerID[descriptor.id]
        let statusTone = snapshot.map { theme.tone(for: $0.status) } ?? .neutral
        let normalizedKey = HarnessCatalogSnapshot.normalizedMCPServerKey(descriptor.title)
        let overridesGlobal = settings.overriddenGlobalKeys.contains(normalizedKey)
        let isEditing = editingServer?.serverKey == descriptor.title

        return SettingsMCPServerRowView(
            title: descriptor.title,
            scope: .local,
            transport: Self.transport(from: descriptor),
            statusTone: statusTone,
            badges: {
                if let pluginName = descriptor.pluginName {
                    DSBadge(text: pluginName, tone: .neutral)
                }
                if overridesGlobal {
                    DSBadge(
                        text: AppStrings.Settings.projectMCPOverridesGlobalBadge(manager: languageManager),
                        tone: .info
                    )
                }
                if let snapshot, !snapshot.discoveredTools.isEmpty {
                    DSBadge(
                        text: AppStrings.Settings.connectorsToolsCountBadge(
                            snapshot.discoveredTools.count,
                            manager: languageManager
                        ),
                        tone: .info,
                        isMonospaced: true
                    )
                }
            },
            actions: {
                localServerActions(for: descriptor)
            }
        )
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .settingsSelectableCard(isSelected: isEditing)
    }

    private func localServerActions(for descriptor: HarnessEntityDescriptor) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Button {
                openComposer(editing: HarnessMCPServerDescriptor(descriptor: descriptor, scope: .local))
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.pencil)
            }
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.Settings.modelEditButton(manager: languageManager)
                )
            )))

            healthCheckLocalServerButton(for: descriptor)

            if descriptor.pluginName == nil {
                deleteLocalServerButton(for: descriptor)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func healthCheckLocalServerButton(for descriptor: HarnessEntityDescriptor) -> some View {
        let isChecking = orchestrationStore?.checkingHealthMCPServerIDs.contains(descriptor.id) ?? false
        return Button {
            Task {
                await orchestrationStore?.checkProjectMCPServerHealth(
                    projectID: project.id,
                    serverID: descriptor.id
                )
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.refresh)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.Settings.connectorsReconnectTooltip(manager: languageManager)
            )
        )))
        .disabled(!project.isTrusted || isChecking)
    }

    private func deleteLocalServerButton(for descriptor: HarnessEntityDescriptor) -> some View {
        Button {
            if editingServer?.serverKey == descriptor.title {
                closeComposer()
            }
            Task {
                await orchestrationStore?.deleteProjectMCPServer(
                    serverKey: descriptor.title,
                    serverID: descriptor.id,
                    projectID: project.id
                )
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.trash)
        }
        .buttonStyle(.ds(.bare(
            tone: .danger,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.Settings.connectorsDeleteTooltip(manager: languageManager)
            )
        )))
    }

    private var inheritedGlobalServersSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Settings.projectMCPInheritedTitle(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            LazyVStack(alignment: .leading, spacing: DSSpacing.xs) {
                ForEach(settings.globalServers) { descriptor in
                    inheritedGlobalRow(for: descriptor)
                }
            }
        }
    }

    private func inheritedGlobalRow(for descriptor: HarnessEntityDescriptor) -> some View {
        let normalizedKey = HarnessCatalogSnapshot.normalizedMCPServerKey(descriptor.title)
        let isOverridden = settings.overriddenGlobalKeys.contains(normalizedKey)

        return SettingsMCPServerRowView(
            title: descriptor.title,
            scope: .global,
            transport: Self.transport(from: descriptor),
            isDimmed: isOverridden,
            badges: {
                if isOverridden {
                    DSBadge(
                        text: AppStrings.Settings.projectMCPOverriddenByProjectBadge(manager: languageManager),
                        tone: .warning
                    )
                }
            },
            actions: {
                if !isOverridden {
                    Button {
                        openComposer(editing: HarnessMCPServerDescriptor(descriptor: descriptor, scope: .local))
                    } label: {
                        DSButtonLabel(AppStrings.Settings.projectMCPOverrideButton(manager: languageManager))
                    }
                    .buttonStyle(.ds(.pill(tone: .neutral, size: .s)))
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        )
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
    }

    private var inlineFormSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            Text(
                editingServer == nil
                    ? AppStrings.Settings.projectMCPAddTitle(manager: languageManager)
                    : AppStrings.Settings.projectMCPEditTitle(manager: languageManager)
            )
            .font(DSTypography.captionMedium)
            .foregroundStyle(theme.textPrimary)

            if let orchestrationStore {
                MCPConnectorFormView(
                    existingServer: editingServer,
                    fixedScope: .local,
                    onSubmit: { draft in
                        await orchestrationStore.saveProjectMCPServer(draft, projectID: project.id)
                    },
                    onCancel: closeComposer,
                    onSaved: closeComposer
                )
            }
        }
        .id(AnchorTokens.projectFormID)
    }

    private func applyInitialEditingServer(_ serverKey: String?) {
        guard let serverKey,
              let matched = settings.localServers.first(where: {
                  $0.id == serverKey || $0.title == serverKey
              }) else {
            return
        }
        openComposer(editing: HarnessMCPServerDescriptor(descriptor: matched, scope: .local))
    }

    private func toggleAddComposer() {
        let shouldOpen = !isAddingNew
        withAnimation(DSAnimation.panelSpring) {
            if shouldOpen {
                editingServer = nil
                isComposerPresented = true
            } else {
                isComposerPresented = false
            }
        }
        if shouldOpen {
            scheduleScrollToComposer()
        }
    }

    private func openComposer(editing server: HarnessMCPServerDescriptor?) {
        withAnimation(DSAnimation.panelSpring) {
            editingServer = server
            isComposerPresented = true
        }
        scheduleScrollToComposer()
    }

    private func scheduleScrollToComposer() {
        Task { @MainActor in
            await Task.yield()
            onScrollToAnchor(AnchorTokens.projectFormID)
        }
    }

    private func closeComposer() {
        withAnimation(DSAnimation.panelSpring) {
            isComposerPresented = false
            editingServer = nil
        }
    }

    private static func transport(from descriptor: HarnessEntityDescriptor) -> HarnessMCPTransportKind? {
        guard case let .mcpServer(transport, _) = descriptor.payload else {
            return nil
        }
        return transport
    }
}
