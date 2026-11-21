// ABOUTME: FeatureSettings/Sections/RuntimeSandboxSectionView.swift
// ROLE: Agent engineering mode, context graph, rate limit, and sandbox routing settings section.
// BOUNDARIES: Pure SwiftUI view delegating updates to SettingsStore via @Environment.
// CONTEXT: Модуль FeatureSettings (Sections) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct RuntimeSandboxSectionView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var engineeringBinding: Binding<AgentEngineeringMode> {
        Binding(
            get: { settingsStore.engineeringMode },
            set: { mode in
                Task { await settingsStore.setEngineeringMode(mode) }
            }
        )
    }

    private var contextGraphBinding: Binding<AgentContextGraphMode> {
        Binding(
            get: { settingsStore.contextGraphMode },
            set: { mode in
                Task { await settingsStore.setContextGraphMode(mode) }
            }
        )
    }

    private var rateLimitBinding: Binding<AgentAPIRateLimitMode> {
        Binding(
            get: { settingsStore.apiRateLimitMode },
            set: { mode in
                Task { await settingsStore.setAPIRateLimitMode(mode) }
            }
        )
    }

    private var sandboxRoutingBinding: Binding<SandboxRoutingPolicy> {
        Binding(
            get: { settingsStore.sandboxRoutingPolicy },
            set: { policy in
                Task { await settingsStore.setSandboxRoutingPolicy(policy) }
            }
        )
    }

    private var engineeringItems: [DSSegmentItem<AgentEngineeringMode>] {
        AgentEngineeringMode.allCases.map { mode in
            DSSegmentItem(
                id: mode,
                title: AppStrings.engineeringModeTitle(mode, manager: languageManager)
            )
        }
    }

    private var contextGraphItems: [DSSegmentItem<AgentContextGraphMode>] {
        AgentContextGraphMode.allCases.map { mode in
            let title = mode.isEnabled
                ? AppStrings.Settings.contextGraphEnabled(manager: languageManager)
                : AppStrings.Settings.contextGraphDisabled(manager: languageManager)
            return DSSegmentItem(id: mode, title: title)
        }
    }

    private var rateLimitItems: [DSSegmentItem<AgentAPIRateLimitMode>] {
        AgentAPIRateLimitMode.allCases.map { mode in
            DSSegmentItem(
                id: mode,
                title: AppStrings.rateLimitModeTitle(mode, manager: languageManager)
            )
        }
    }

    private var sandboxPolicyItems: [DSSegmentItem<SandboxRoutingPolicy>] {
        SandboxRoutingPolicy.allCases.map { policy in
            DSSegmentItem(
                id: policy,
                title: AppStrings.sandboxRoutingTitle(policy, manager: languageManager)
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            engineeringCard
            sandboxCard
        }
    }

    private var engineeringCard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                engineeringCardHeader
                engineeringModeSection
                DSDivider()
                contextGraphModeSection
                DSDivider()
                rateLimitModeSection
            }
        }
    }

    private var engineeringCardHeader: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(AppStrings.Settings.engineeringSectionTitle(manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
            Text(AppStrings.Settings.generalSubtitle(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
        }
    }

    private var engineeringModeSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Settings.engineeringFieldLabel(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            DSSegmentedControl(
                items: engineeringItems,
                selection: engineeringBinding,
                size: .regular,
                accessibilityID: AppAccessibilityIDs.Settings.engineeringModeControl
            )
            Text(AppStrings.engineeringModeDescription(settingsStore.engineeringMode, manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
        }
    }

    private var contextGraphModeSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Settings.contextGraphFieldLabel(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            DSSegmentedControl(
                items: contextGraphItems,
                selection: contextGraphBinding,
                size: .regular,
                accessibilityID: AppAccessibilityIDs.Settings.contextGraphModeControl
            )
        }
    }

    private var rateLimitModeSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Settings.rateLimitFieldLabel(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            DSSegmentedControl(
                items: rateLimitItems,
                selection: rateLimitBinding,
                size: .regular,
                accessibilityID: AppAccessibilityIDs.Settings.rateLimitModeControl
            )
            Text(AppStrings.rateLimitModeDescription(settingsStore.apiRateLimitMode, manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
        }
    }

    private var sandboxCard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    Text(AppStrings.Settings.sandboxCardTitle(manager: languageManager))
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(AppStrings.Settings.sandboxCardSubtitle(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }

                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(AppStrings.Settings.sandboxRoutingLabel(manager: languageManager))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.textSecondary)
                    DSSegmentedControl(
                        items: sandboxPolicyItems,
                        selection: sandboxRoutingBinding,
                        size: .regular,
                        accessibilityID: AppAccessibilityIDs.Settings.sandboxRoutingPolicyControl
                    )
                    Text(AppStrings.sandboxRoutingDescription(
                        settingsStore.sandboxRoutingPolicy,
                        manager: languageManager
                    ))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                }
            }
        }
    }
}
