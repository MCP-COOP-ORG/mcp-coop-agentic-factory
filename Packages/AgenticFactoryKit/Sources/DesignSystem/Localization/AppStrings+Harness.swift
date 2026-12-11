// ABOUTME: DesignSystem/Localization/AppStrings+Harness.swift
// ROLE: Типизированные локализованные строки EN/RU для 5-зонного пульта Harness Control Deck и редактора пресетов MCP.
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без логики расчётов и импортов Engine*.
// CONTEXT: Обеспечивает 100% EN/RU паритет всех заголовков, статусов, паспортов, тултипов и кнопок пульта Harness.

package import Domain
import Foundation

package extension AppStrings {
    /// Локализованные строки для 5-зонного пульта конфигурации агента (`Harness Control Deck`).
    enum HarnessDeck {
        private enum Keys {
            static let zoneAgentsTitle = "harness.zone.agents.title"
            static let zoneRulesTitle = "harness.zone.rules.title"
            static let zoneSkillsTitle = "harness.zone.skills.title"
            static let zoneHooksTitle = "harness.zone.hooks.title"
            static let zoneMCPTitle = "harness.zone.mcp.title"

            static let emptyRules = "harness.empty.rules"
            static let emptySkills = "harness.empty.skills"
            static let emptyHooks = "harness.empty.hooks"
            static let emptyMCP = "harness.empty.mcp"

            static let agentSummaryCountersFormat = "harness.agent.summaryCounters"
            static let agentRuleTokensFormat = "harness.agent.ruleTokens"
            static let agentMCPEagerFormat = "harness.agent.mcpEager"
            static let agentMCPLazyFormat = "harness.agent.mcpLazy"
            static let agentWriteAllowed = "harness.agent.writeAllowed"
            static let agentReadOnly = "harness.agent.readOnly"
            static let agentOverrideBadge = "harness.agent.overrideBadge"
            static let agentSavePreset = "harness.agent.savePreset"
            static let agentResetDefault = "harness.agent.resetDefault"
            static let agentPinTooltip = "harness.agent.pinTooltip"
            static let agentPinnedLockedTooltip = "harness.agent.pinnedLockedTooltip"

            static let scopeLocal = "harness.scope.local"
            static let scopeGlobal = "harness.scope.global"
            static let tokensShortFormat = "harness.tokens.short"
            static let sectionsCountFormat = "harness.sections.count"
            static let scriptsCountFormat = "harness.scripts.count"
            static let referencesCountFormat = "harness.references.count"
            static let commandsCountFormat = "harness.commands.count"
            static let toolsCountFormat = "harness.tools.count"
            static let resourcesCountFormat = "harness.resources.count"

            static let popoverOpenFile = "harness.popover.openFile"
            static let popoverOpenHooksFile = "harness.popover.openHooksFile"
            static let popoverMention = "harness.popover.mention"
            static let popoverHeadingsTitle = "harness.popover.headingsTitle"
            static let popoverAllowedToolsTitle = "harness.popover.allowedToolsTitle"
            static let popoverScriptsTitle = "harness.popover.scriptsTitle"
            static let popoverReferencesTitle = "harness.popover.referencesTitle"
            static let popoverCommandsTitle = "harness.popover.commandsTitle"
            static let popoverMatchersTitle = "harness.popover.matchersTitle"
            static let popoverInvocationPolicy = "harness.popover.invocationPolicy"
            static let popoverHookTrustHint = "harness.popover.hookTrustHint"
            static let popoverEnabledForAgent = "harness.popover.enabledForAgent"
            static let popoverDisabledForAgent = "harness.popover.disabledForAgent"

            static let mcpAddServer = "harness.mcp.addServer"
            static let mcpSyncTooltip = "harness.mcp.syncTooltip"
            static let mcpHealthCheck = "harness.mcp.healthCheck"
            static let mcpCheckingHealth = "harness.mcp.checkingHealth"
            static let mcpOAuthSignIn = "harness.mcp.oauthSignIn"
            static let mcpAuthenticating = "harness.mcp.authenticating"
            static let mcpToolsTitle = "harness.mcp.toolsTitle"
            static let mcpResourcesTitle = "harness.mcp.resourcesTitle"
            static let mcpSecretsTitle = "harness.mcp.secretsTitle"
            static let mcpSecretSaved = "harness.mcp.secretSaved"
            static let mcpSecretMissing = "harness.mcp.secretMissing"
            static let mcpSaveSecret = "harness.mcp.saveSecret"
            static let mcpDeleteSecret = "harness.mcp.deleteSecret"
            static let mcpBadgeReadOnly = "harness.mcp.badgeReadOnly"
            static let mcpBadgeDestructive = "harness.mcp.badgeDestructive"
            static let mcpEdit = "harness.mcp.edit"
            static let mcpDelete = "harness.mcp.delete"
            static let mcpPresetsTitle = "harness.mcp.presetsTitle"
            static let mcpAddEnvKey = "harness.mcp.addEnvKey"
            static let mcpEnvKeyPlaceholder = "harness.mcp.envKeyPlaceholder"
            static let mcpSecretValuePlaceholder = "harness.mcp.secretValuePlaceholder"
            static let skillPolicyStateOn = "harness.skill.policyOn"
            static let skillPolicyStateOff = "harness.skill.policyOff"
            static let skillPolicySummary = "harness.skill.policySummary"
            static let hookTimeoutShort = "harness.hook.timeoutShort"

            static let learnedGuardrailsTitle = "harness.lessons.title"
            static let learnedGuardrailsDescription = "harness.lessons.description"
            static let learnedGuardrailsEmpty = "harness.lessons.empty"
            static let learnedGuardrailsPendingBadgeFormat = "harness.lessons.pendingBadge"
            static let learnedGuardrailsActiveBadgeFormat = "harness.lessons.activeBadge"
            static let learnedGuardrailsApprove = "harness.lessons.approve"
            static let learnedGuardrailsDismiss = "harness.lessons.dismiss"
            static let learnedGuardrailsDelete = "harness.lessons.delete"
            static let learnedGuardrailsSourceForeman = "harness.lessons.sourceForeman"
            static let learnedGuardrailsSourceVerifier = "harness.lessons.sourceVerifier"
            static let learnedGuardrailsSourceUserFlagged = "harness.lessons.sourceUserFlagged"
            static let learnedGuardrailsAutoInject = "harness.lessons.autoInject"
            static let learnedGuardrailsAutoInjectEnabledTooltip = "harness.lessons.autoInjectEnabledTooltip"
            static let learnedGuardrailsAutoInjectDisabledTooltip = "harness.lessons.autoInjectDisabledTooltip"
            static let learnedGuardrailsDismissedBadge = "harness.lessons.dismissedBadge"
            static let learnedGuardrailsRestore = "harness.lessons.restore"
        }

        package static func zoneAgentsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneAgentsTitle, manager: manager)
        }

        package static func zoneRulesTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneRulesTitle, manager: manager)
        }

        package static func zoneSkillsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneSkillsTitle, manager: manager)
        }

        package static func zoneHooksTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneHooksTitle, manager: manager)
        }

        package static func zoneMCPTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneMCPTitle, manager: manager)
        }

        package static func emptyRules(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptyRules, manager: manager)
        }

        package static func emptySkills(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptySkills, manager: manager)
        }

        package static func emptyHooks(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptyHooks, manager: manager)
        }

        package static func emptyMCP(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptyMCP, manager: manager)
        }

        package static func agentSummaryCounters(
            rules: Int,
            skills: Int,
            hooks: Int,
            mcp: Int,
            manager: LanguageManager? = nil
        ) -> String {
            AppStrings.trFormat(
                Keys.agentSummaryCountersFormat,
                manager: manager,
                rules,
                skills,
                hooks,
                mcp
            )
        }

        package static func agentRuleTokens(_ tokens: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.agentRuleTokensFormat, manager: manager, tokens)
        }

        package static func agentMCPEager(toolsCount: Int, limit: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                Keys.agentMCPEagerFormat,
                manager: manager,
                toolsCount,
                limit
            )
        }

        package static func agentMCPLazy(toolsCount: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.agentMCPLazyFormat, manager: manager, toolsCount)
        }

        package static func agentWriteAllowed(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentWriteAllowed, manager: manager)
        }

        package static func agentReadOnly(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentReadOnly, manager: manager)
        }

        package static func agentOverrideBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentOverrideBadge, manager: manager)
        }

        package static func agentSavePreset(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentSavePreset, manager: manager)
        }

        package static func agentResetDefault(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentResetDefault, manager: manager)
        }

        package static func agentPinTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentPinTooltip, manager: manager)
        }

        package static func agentPinnedLockedTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentPinnedLockedTooltip, manager: manager)
        }

        package static func scopeLocal(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.scopeLocal, manager: manager)
        }

        package static func scopeGlobal(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.scopeGlobal, manager: manager)
        }

        package static func tokensShort(_ tokens: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.tokensShortFormat, manager: manager, tokens)
        }

        package static func sectionsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.sectionsCountFormat, manager: manager, count)
        }

        package static func scriptsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.scriptsCountFormat, manager: manager, count)
        }

        package static func referencesCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.referencesCountFormat, manager: manager, count)
        }

        package static func commandsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.commandsCountFormat, manager: manager, count)
        }

        package static func toolsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.toolsCountFormat, manager: manager, count)
        }

        package static func resourcesCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.resourcesCountFormat, manager: manager, count)
        }

        package static func popoverOpenFile(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverOpenFile, manager: manager)
        }

        package static func popoverOpenHooksFile(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverOpenHooksFile, manager: manager)
        }

        package static func popoverMention(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverMention, manager: manager)
        }

        package static func popoverHeadingsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverHeadingsTitle, manager: manager)
        }

        package static func popoverAllowedToolsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverAllowedToolsTitle, manager: manager)
        }

        package static func popoverScriptsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverScriptsTitle, manager: manager)
        }

        package static func popoverReferencesTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverReferencesTitle, manager: manager)
        }

        package static func popoverCommandsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverCommandsTitle, manager: manager)
        }

        package static func popoverMatchersTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverMatchersTitle, manager: manager)
        }

        package static func popoverInvocationPolicy(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverInvocationPolicy, manager: manager)
        }

        package static func popoverHookTrustHint(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.popoverHookTrustHint,
                manager: manager
            )
        }

        package static func popoverEnabledForAgent(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverEnabledForAgent, manager: manager)
        }

        package static func popoverDisabledForAgent(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverDisabledForAgent, manager: manager)
        }

        package static func mcpAddServer(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpAddServer, manager: manager)
        }

        package static func mcpSyncTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSyncTooltip, manager: manager)
        }

        package static func mcpHealthCheck(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpHealthCheck, manager: manager)
        }

        package static func mcpCheckingHealth(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpCheckingHealth, manager: manager)
        }

        package static func mcpOAuthSignIn(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpOAuthSignIn, manager: manager)
        }

        package static func mcpAuthenticating(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpAuthenticating, manager: manager)
        }

        package static func mcpToolsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpToolsTitle, manager: manager)
        }

        package static func mcpResourcesTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpResourcesTitle, manager: manager)
        }

        package static func mcpSecretsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSecretsTitle, manager: manager)
        }

        package static func mcpSecretSaved(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSecretSaved, manager: manager)
        }

        package static func mcpSecretMissing(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSecretMissing, manager: manager)
        }

        package static func mcpSaveSecret(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSaveSecret, manager: manager)
        }

        package static func mcpDeleteSecret(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpDeleteSecret, manager: manager)
        }

        package static func mcpBadgeReadOnly(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpBadgeReadOnly, manager: manager)
        }

        package static func mcpBadgeDestructive(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpBadgeDestructive, manager: manager)
        }

        package static func mcpEdit(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpEdit, manager: manager)
        }

        package static func mcpDelete(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpDelete, manager: manager)
        }

        package static func mcpPresetsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpPresetsTitle, manager: manager)
        }

        package static func mcpAddEnvKey(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpAddEnvKey, manager: manager)
        }

        package static func mcpEnvKeyPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpEnvKeyPlaceholder, manager: manager)
        }

        package static func mcpSecretValuePlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSecretValuePlaceholder, manager: manager)
        }

        package static func skillInvocationPolicySummary(
            userInvocable: Bool,
            modelEnabled: Bool,
            manager: LanguageManager? = nil
        ) -> String {
            let onText = AppStrings.tr(Keys.skillPolicyStateOn, manager: manager)
            let offText = AppStrings.tr(Keys.skillPolicyStateOff, manager: manager)
            return AppStrings.trFormat(
                Keys.skillPolicySummary,
                manager: manager,
                userInvocable ? onText : offText,
                modelEnabled ? onText : offText
            )
        }

        package static func hookTimeoutShort(_ seconds: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.hookTimeoutShort, manager: manager, seconds)
        }

        package static func learnedGuardrailsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.learnedGuardrailsTitle, manager: manager)
        }

        package static func learnedGuardrailsDescription(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.learnedGuardrailsDescription, manager: manager)
        }

        package static func learnedGuardrailsEmpty(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.learnedGuardrailsEmpty, manager: manager)
        }

        package static func learnedGuardrailsPendingBadge(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.learnedGuardrailsPendingBadgeFormat, manager: manager, count)
        }

        package static func learnedGuardrailsActiveBadge(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.learnedGuardrailsActiveBadgeFormat, manager: manager, count)
        }

        package static func learnedGuardrailsApprove(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.learnedGuardrailsApprove, manager: manager)
        }

        package static func learnedGuardrailsDismiss(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.learnedGuardrailsDismiss, manager: manager)
        }

        package static func learnedGuardrailsDelete(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.learnedGuardrailsDelete, manager: manager)
        }

        package static func learnedGuardrailsSourceTitle(
            _ source: LessonSourceKind,
            manager: LanguageManager? = nil
        ) -> String {
            switch source {
            case .foremanAbort:
                AppStrings.tr(Keys.learnedGuardrailsSourceForeman, manager: manager)
            case .verifierReject:
                AppStrings.tr(Keys.learnedGuardrailsSourceVerifier, manager: manager)
            case .userFlagged:
                AppStrings.tr(Keys.learnedGuardrailsSourceUserFlagged, manager: manager)
            }
        }

        package static func learnedGuardrailsAutoInject(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.learnedGuardrailsAutoInject, manager: manager)
        }

        package static func learnedGuardrailsAutoInjectTooltip(
            isEnabled: Bool,
            manager: LanguageManager? = nil
        ) -> String {
            AppStrings.tr(
                isEnabled
                    ? Keys.learnedGuardrailsAutoInjectEnabledTooltip
                    : Keys.learnedGuardrailsAutoInjectDisabledTooltip,
                manager: manager
            )
        }

        package static func learnedGuardrailsDismissedBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.learnedGuardrailsDismissedBadge, manager: manager)
        }

        package static func learnedGuardrailsRestore(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.learnedGuardrailsRestore, manager: manager)
        }
    }
}
