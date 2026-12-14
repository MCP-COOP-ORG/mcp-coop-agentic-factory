// ABOUTME: FeatureSettings/Sections/ConnectorsSectionView.swift
// ROLE: Раздел Connectors единого окна настроек: настроенные MCP-серверы, горизонтальный каталог пресетов и инлайн-форма.
// BOUNDARIES: Pure SwiftUI поверх OrchestrationStore и DesignSystem; 0 секретов в JSON, без импортов Engine* или AppKit.
// CONTEXT: Размещается во вкладке Connectors виджета SettingsModalWidget для настройки внешних интеграций и MCP-инструментов.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct ConnectorsSectionView: View {
    private enum LayoutTokens {
        static let presetCardWidth: CGFloat = 176
        static let presetCardHeight: CGFloat = 104
        static let presetSummaryLineLimit: Int = 2
        static let presetIconSize: CGFloat = 13
    }

    private enum AnchorTokens {
        static let connectorFormID = "settings.connectors.inlineForm"
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let initialEditingServerKey: String?
    let onScrollToAnchor: (String) -> Void

    @State private var isComposerPresented = false
    @State private var editingServer: HarnessMCPServerDescriptor?
    @State private var appliedPreset: MCPConnectorPresetDescriptor?

    init(
        initialEditingServerKey: String? = nil,
        onScrollToAnchor: @escaping (String) -> Void = { _ in }
    ) {
        self.initialEditingServerKey = initialEditingServerKey
        self.onScrollToAnchor = onScrollToAnchor
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var configuredSnapshots: [MCPServerSessionSnapshot] {
        orchestrationStore.globalMCPSnapshots
    }

    private var isAddingNew: Bool {
        isComposerPresented && editingServer == nil && appliedPreset == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            SettingsSectionHeader(
                title: AppStrings.Settings.connectorsTabTitle(manager: languageManager),
                subtitle: AppStrings.Settings.connectorsSubtitle(manager: languageManager)
            )

            configuredServersSection

            if !orchestrationStore.mcpConnectorPresets.isEmpty {
                popularPresetsSection
            }

            if isComposerPresented {
                inlineFormCard
                    .clipped()
                    .transition(.opacity)
            }
        }
        .task {
            await orchestrationStore.loadGlobalMCPSettings()
            applyInitialEditingServer(initialEditingServerKey)
        }
        .onAppear {
            applyInitialEditingServer(initialEditingServerKey)
        }
        .onChange(of: initialEditingServerKey) { _, updatedKey in
            applyInitialEditingServer(updatedKey)
        }
    }

    private var configuredServersSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            configuredServersHeaderRow

            if configuredSnapshots.isEmpty {
                DSSurfaceCard(padding: DSSpacing.md) {
                    Text(AppStrings.Settings.connectorsEmptyPlaceholder(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                LazyVStack(alignment: .leading, spacing: DSSpacing.xs) {
                    ForEach(configuredSnapshots) { snapshot in
                        connectorRow(for: snapshot)
                    }
                }
            }
        }
    }

    private var configuredServersHeaderRow: some View {
        HStack(alignment: .center, spacing: DSSpacing.sm) {
            Text(AppStrings.Settings.connectorsConfiguredTitle(manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)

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
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.addConnectorButton)

            Button {
                Task { await orchestrationStore.loadGlobalMCPSettings() }
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.refresh)
            }
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    isActive: orchestrationStore.isLoading,
                    tooltip: AppStrings.HarnessDeck.mcpSyncTooltip(manager: languageManager)
                )
            )))
            .disabled(orchestrationStore.isLoading)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.refreshConnectorsButton)
        }
    }

    private var popularPresetsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            Text(AppStrings.Settings.connectorsPopularTitle(manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: DSSpacing.sm) {
                    ForEach(orchestrationStore.mcpConnectorPresets) { preset in
                        presetCard(for: preset)
                    }
                }
                .padding(.vertical, DSSpacing.xxs)
            }
        }
    }

    private var inlineFormCard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                Text(
                    editingServer == nil
                        ? AppStrings.Settings.connectorsAddOrUpdateTitle(manager: languageManager)
                        : AppStrings.Settings.connectorsEditTitle(manager: languageManager)
                )
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)

                MCPConnectorFormView(
                    existingServer: editingServer,
                    appliedPreset: appliedPreset,
                    fixedScope: .global,
                    onSubmit: { draft in
                        await orchestrationStore.saveGlobalMCPServer(draft)
                    },
                    onCancel: clearFormSelection,
                    onSaved: clearFormSelection
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(AnchorTokens.connectorFormID)
    }

    private func connectorRow(for snapshot: MCPServerSessionSnapshot) -> some View {
        let isEditing = editingServer?.serverKey == snapshot.serverTitle

        return SettingsMCPServerRowView(
            title: snapshot.serverTitle,
            scope: snapshot.scope,
            transport: snapshot.transport,
            statusTone: theme.tone(for: snapshot.status),
            badges: {
                if !snapshot.discoveredTools.isEmpty {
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
                connectorActionsRow(for: snapshot)
            }
        )
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.sm)
        .settingsSelectableCard(isSelected: isEditing)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.connectorRow(snapshot.serverID))
    }

    private func connectorActionsRow(for snapshot: MCPServerSessionSnapshot) -> some View {
        let isChecking = orchestrationStore.checkingHealthMCPServerIDs.contains(snapshot.serverID)

        return HStack(spacing: DSSpacing.xs) {
            Button {
                openComposer(editing: HarnessMCPServerDescriptor(snapshot: snapshot))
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
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.editConnectorButton(snapshot.serverID))

            Button {
                Task { await orchestrationStore.checkMCPServerHealth(snapshot.serverID) }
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
            .disabled(isChecking)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.reconnectConnectorButton(snapshot.serverID))

            Button {
                if editingServer?.serverKey == snapshot.serverTitle {
                    clearFormSelection()
                }
                Task { await orchestrationStore.deleteGlobalMCPServer(serverID: snapshot.serverID) }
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
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.deleteConnectorButton(snapshot.serverID))
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func presetCard(for preset: MCPConnectorPresetDescriptor) -> some View {
        let isSelected = appliedPreset?.id == preset.id

        return Button {
            openComposer(preset: preset)
        } label: {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: preset.symbolName)
                        .font(.system(size: LayoutTokens.presetIconSize, weight: .semibold))
                        .foregroundStyle(isSelected ? theme.accentPrimary : theme.textSecondary)

                    Text(preset.title)
                        .font(DSTypography.callout.weight(.medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Text(preset.summary)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(LayoutTokens.presetSummaryLineLimit)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)

                DSBadge(
                    text: AppStrings.mcpTransportBadge(preset.defaultTransport, manager: languageManager),
                    tone: isSelected ? .accent : .neutral
                )
            }
            .padding(DSSpacing.md)
            .frame(width: LayoutTokens.presetCardWidth, height: LayoutTokens.presetCardHeight, alignment: .topLeading)
            .settingsSelectableCard(isSelected: isSelected)
            .contentShape(.rect(cornerRadius: DSRadius.md))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.connectorPresetCard(preset.id))
    }

    private func applyInitialEditingServer(_ serverKey: String?) {
        guard let serverKey,
              let matched = configuredSnapshots.first(where: {
                  $0.serverID == serverKey || $0.serverTitle == serverKey
              }) else {
            return
        }
        openComposer(editing: HarnessMCPServerDescriptor(snapshot: matched))
    }

    private func toggleAddComposer() {
        let shouldOpen = !isAddingNew
        withAnimation(DSAnimation.panelSpring) {
            if shouldOpen {
                editingServer = nil
                appliedPreset = nil
                isComposerPresented = true
            } else {
                isComposerPresented = false
            }
        }
        if shouldOpen {
            scheduleScrollToComposer()
        }
    }

    private func openComposer(
        editing server: HarnessMCPServerDescriptor? = nil,
        preset: MCPConnectorPresetDescriptor? = nil
    ) {
        withAnimation(DSAnimation.panelSpring) {
            editingServer = server
            appliedPreset = preset
            isComposerPresented = true
        }
        scheduleScrollToComposer()
    }

    private func scheduleScrollToComposer() {
        Task { @MainActor in
            await Task.yield()
            onScrollToAnchor(AnchorTokens.connectorFormID)
        }
    }

    private func clearFormSelection() {
        withAnimation(DSAnimation.panelSpring) {
            isComposerPresented = false
            editingServer = nil
            appliedPreset = nil
        }
    }
}
