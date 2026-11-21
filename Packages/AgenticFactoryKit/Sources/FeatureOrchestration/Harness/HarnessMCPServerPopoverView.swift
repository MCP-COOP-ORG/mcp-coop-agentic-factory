// ABOUTME: FeatureOrchestration/Harness/HarnessMCPServerPopoverView.swift
// ROLE: Нативный .popover-паспорт MCP-сервера (Health Check, Tools RO/Destructive, Resources, Keychain/OAuth, Edit/Delete).
// BOUNDARIES: Чистый SwiftUI View в DSPopoverContainer(surface: .nativeGlass) поверх OrchestrationStore и ModalRouter.
// CONTEXT: Реализует третий уровень Progressive Disclosure для карточек MCP в нижней ленте Harness Control Deck.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Нативный `.popover`-паспорт MCP-сервера с диагностикой, инструментами, ресурсами и авторизацией.
struct HarnessMCPServerPopoverView: View {
    private enum LayoutTokens {
        static let popoverWidth: CGFloat = 360
        static let maxPopoverBodyHeight: CGFloat = 360
    }

    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let snapshot: MCPServerSessionSnapshot
    let isEnabledForAgent: Bool
    let onDismiss: () -> Void

    @State private var secretDraftByKey: [String: String] = [:]
    @State private var bodyContentHeight: CGFloat = 0

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var isCheckingHealth: Bool {
        orchestrationStore.checkingHealthMCPServerIDs.contains(snapshot.serverID)
    }

    private var isAuthenticating: Bool {
        orchestrationStore.authenticatingMCPServerIDs.contains(snapshot.serverID)
    }

    var body: some View {
        DSPopoverContainer(width: LayoutTokens.popoverWidth, surface: .nativeGlass) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                headerSection
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.sm) {
                        statusAndHealthRow
                        authAndSecretsSection
                        toolsSection
                        resourcesSection
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newHeight in
                        if newHeight > 0 {
                            bodyContentHeight = newHeight
                        }
                    }
                }
                .frame(height: bodyContentHeight > 0 ? min(bodyContentHeight, LayoutTokens.maxPopoverBodyHeight) : nil)
                .scrollDisabled(bodyContentHeight <= LayoutTokens.maxPopoverBodyHeight)

                DSDivider()
                footerActions
            }
        }
        .onExitCommand(perform: onDismiss)
        .accessibilityIdentifier(AppAccessibilityIDs.HarnessDeck.mcpPopover)
    }

    private var headerSection: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: AppSymbols.serverRack)
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.foregroundColor(for: theme.tone(for: snapshot.status)))
            Text(snapshot.serverTitle)
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            DSBadge(text: snapshot.transport.shortLabel, tone: .neutral, isMonospaced: true)
            DSBadge(text: snapshot.scope.displayBadgeText, tone: snapshot.scope == .local ? .accent : .neutral)
            Spacer()
            DSIconButton(
                systemImage: AppSymbols.close,
                variant: .chromeless,
                size: .compact,
                action: onDismiss
            )
        }
    }

    private var statusAndHealthRow: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                DSBadge(
                    text: AppStrings.mcpStatusBadge(snapshot.status, manager: languageManager),
                    tone: theme.tone(for: snapshot.status)
                )
                DSBadge(
                    text: isEnabledForAgent
                        ? AppStrings.HarnessDeck.popoverEnabledForAgent(manager: languageManager)
                        : AppStrings.HarnessDeck.popoverDisabledForAgent(manager: languageManager),
                    tone: isEnabledForAgent ? .success : .neutral
                )
                Spacer(minLength: DSSpacing.xs)
                DSButton(
                    title: isCheckingHealth
                        ? AppStrings.HarnessDeck.mcpCheckingHealth(manager: languageManager)
                        : AppStrings.HarnessDeck.mcpHealthCheck(manager: languageManager),
                    leadingSymbol: AppSymbols.lensHealth,
                    variant: .secondary,
                    size: .compact,
                    isDisabled: isCheckingHealth,
                    accessibilityID: AppAccessibilityIDs.HarnessDeck.mcpHealthCheck
                ) {
                    Task {
                        await orchestrationStore.checkMCPServerHealth(snapshot.serverID)
                    }
                }
            }

            if let errorMessage = snapshot.status.errorMessage, !errorMessage.isEmpty {
                Text(errorMessage)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.statusError)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var authAndSecretsSection: some View {
        let configuredKeys = orchestrationStore.configuredMCPSecretKeysByServerID[snapshot.serverID] ?? []
        let supportsOAuth: Bool = {
            if case .streamableHTTP = snapshot.transport {
                return true
            }
            return false
        }()

        if !snapshot.requiredEnvKeys.isEmpty || snapshot.status.requiresAuthentication || supportsOAuth {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: AppSymbols.key)
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.textSecondary)
                    Text(AppStrings.HarnessDeck.mcpSecretsTitle(manager: languageManager))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    if supportsOAuth {
                        DSButton(
                            title: isAuthenticating
                                ? AppStrings.HarnessDeck.mcpAuthenticating(manager: languageManager)
                                : AppStrings.HarnessDeck.mcpOAuthSignIn(manager: languageManager),
                            leadingSymbol: AppSymbols.link,
                            variant: .primary,
                            size: .compact,
                            isDisabled: isAuthenticating,
                            accessibilityID: AppAccessibilityIDs.HarnessDeck.mcpOAuth
                        ) {
                            Task {
                                await orchestrationStore.authenticateMCPServerOAuth(snapshot.serverID)
                            }
                        }
                    }
                }

                ForEach(snapshot.requiredEnvKeys, id: \.self) { envKey in
                    secretRow(envKey: envKey, isSaved: configuredKeys.contains(envKey))
                }
            }
        }
    }

    private func secretRow(envKey: String, isSaved: Bool) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Text(envKey)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            DSBadge(
                text: isSaved
                    ? AppStrings.HarnessDeck.mcpSecretSaved(manager: languageManager)
                    : AppStrings.HarnessDeck.mcpSecretMissing(manager: languageManager),
                tone: isSaved ? .success : .warning
            )

            Spacer(minLength: DSSpacing.xxs)

            if isSaved {
                DSIconButton(
                    systemImage: AppSymbols.trash,
                    tooltip: AppStrings.HarnessDeck.mcpDeleteSecret(manager: languageManager),
                    variant: .chromeless,
                    size: .compact,
                    tone: .danger
                ) {
                    Task {
                        await orchestrationStore.deleteMCPSecret(serverID: snapshot.serverID, envKey: envKey)
                    }
                }
            } else {
                SecureField(
                    AppStrings.HarnessDeck.mcpSecretValuePlaceholder(manager: languageManager),
                    text: Binding(
                        get: { secretDraftByKey[envKey] ?? "" },
                        set: { secretDraftByKey[envKey] = $0 }
                    )
                )
                .textFieldStyle(.plain)
                .font(DSTypography.monoCaption)
                .padding(.horizontal, DSSpacing.xs)
                .padding(.vertical, DSSpacing.xxs)
                .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous))

                DSButton(
                    title: AppStrings.HarnessDeck.mcpSaveSecret(manager: languageManager),
                    variant: .secondary,
                    size: .compact
                ) {
                    let value = (secretDraftByKey[envKey] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !value.isEmpty else { return }
                    Task {
                        await orchestrationStore.saveMCPSecret(
                            serverID: snapshot.serverID,
                            envKey: envKey,
                            secretValue: value
                        )
                        secretDraftByKey[envKey] = ""
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var toolsSection: some View {
        if !snapshot.discoveredTools.isEmpty {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(
                    "\(AppStrings.HarnessDeck.mcpToolsTitle(manager: languageManager)) (\(snapshot.discoveredTools.count))"
                )
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)

                ForEach(snapshot.discoveredTools) { tool in
                    HStack(spacing: DSSpacing.xs) {
                        Text(tool.toolName)
                            .font(DSTypography.monoCaption)
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: DSSpacing.xxs)
                        if tool.annotations.readOnlyHint {
                            DSBadge(
                                text: AppStrings.HarnessDeck.mcpBadgeReadOnly(manager: languageManager),
                                tone: .info
                            )
                        }
                        if tool.annotations.destructiveHint {
                            DSBadge(
                                text: AppStrings.HarnessDeck.mcpBadgeDestructive(manager: languageManager),
                                tone: .danger
                            )
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var resourcesSection: some View {
        if !snapshot.discoveredResources.isEmpty {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(
                    "\(AppStrings.HarnessDeck.mcpResourcesTitle(manager: languageManager)) (\(snapshot.discoveredResources.count))"
                )
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)

                ForEach(snapshot.discoveredResources) { resource in
                    Text(resource.name)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var footerActions: some View {
        HStack(spacing: DSSpacing.xs) {
            DSButton(
                title: AppStrings.HarnessDeck.mcpDelete(manager: languageManager),
                leadingSymbol: AppSymbols.trash,
                variant: .ghost,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.HarnessDeck.mcpDelete
            ) {
                onDismiss()
                Task {
                    await orchestrationStore.deleteMCPServer(serverID: snapshot.serverID)
                }
            }

            Spacer()

            DSButton(
                title: AppStrings.HarnessDeck.mcpEdit(manager: languageManager),
                leadingSymbol: AppSymbols.pencil,
                variant: .primary,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.HarnessDeck.mcpEdit
            ) {
                let draft = HarnessMCPServerDescriptor(
                    serverKey: snapshot.serverTitle,
                    scope: snapshot.scope,
                    transport: snapshot.transport,
                    envKeyNames: snapshot.requiredEnvKeys
                )
                onDismiss()
                modalRouter.present(.mcpConnectorEditor(draft))
            }
        }
    }
}
