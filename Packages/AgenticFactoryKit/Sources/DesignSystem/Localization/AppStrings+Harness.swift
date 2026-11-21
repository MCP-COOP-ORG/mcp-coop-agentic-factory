// ABOUTME: DesignSystem/Localization/AppStrings+Harness.swift
// ROLE: Типизированные локализованные строки EN/RU для 5-зонного пульта Harness Control Deck и редактора пресетов MCP.
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без логики расчётов и импортов Engine*.
// CONTEXT: Обеспечивает 100% EN/RU паритет всех заголовков, статусов, паспортов, тултипов и кнопок пульта Harness.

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
            static let agentSaveDefault = "harness.agent.saveDefault"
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
        }

        package static func zoneAgentsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneAgentsTitle, default: "Agents", manager: manager)
        }

        package static func zoneRulesTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneRulesTitle, default: "Rules", manager: manager)
        }

        package static func zoneSkillsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneSkillsTitle, default: "Skills", manager: manager)
        }

        package static func zoneHooksTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneHooksTitle, default: "Hooks", manager: manager)
        }

        package static func zoneMCPTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.zoneMCPTitle, default: "MCP Servers", manager: manager)
        }

        package static func emptyRules(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptyRules, default: "No Rules discovered (AGENTS.md)", manager: manager)
        }

        package static func emptySkills(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptySkills, default: "No Skills discovered (SKILL.md)", manager: manager)
        }

        package static func emptyHooks(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptyHooks, default: "No Hooks discovered (hooks.json)", manager: manager)
        }

        package static func emptyMCP(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptyMCP, default: "No MCP servers configured", manager: manager)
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
                default: "R:%lld S:%lld H:%lld M:%lld",
                manager: manager,
                rules,
                skills,
                hooks,
                mcp
            )
        }

        package static func agentRuleTokens(_ tokens: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.agentRuleTokensFormat, default: "~%lld tok", manager: manager, tokens)
        }

        package static func agentMCPEager(toolsCount: Int, limit: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                Keys.agentMCPEagerFormat,
                default: "Eager %lld/%lld",
                manager: manager,
                toolsCount,
                limit
            )
        }

        package static func agentMCPLazy(toolsCount: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.agentMCPLazyFormat, default: "Lazy %lld", manager: manager, toolsCount)
        }

        package static func agentWriteAllowed(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentWriteAllowed, default: "Write", manager: manager)
        }

        package static func agentReadOnly(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentReadOnly, default: "RO", manager: manager)
        }

        package static func agentOverrideBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentOverrideBadge, default: "Override", manager: manager)
        }

        package static func agentSaveDefault(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentSaveDefault, default: "Save Default", manager: manager)
        }

        package static func agentResetDefault(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentResetDefault, default: "Reset", manager: manager)
        }

        package static func agentPinTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentPinTooltip, default: "Pin", manager: manager)
        }

        package static func agentPinnedLockedTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.agentPinnedLockedTooltip, default: "Main agent is always pinned", manager: manager)
        }

        package static func scopeLocal(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.scopeLocal, default: "Local", manager: manager)
        }

        package static func scopeGlobal(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.scopeGlobal, default: "Global", manager: manager)
        }

        package static func tokensShort(_ tokens: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.tokensShortFormat, default: "~%lldt", manager: manager, tokens)
        }

        package static func sectionsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.sectionsCountFormat, default: "%lld sec", manager: manager, count)
        }

        package static func scriptsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.scriptsCountFormat, default: "%lld scripts", manager: manager, count)
        }

        package static func referencesCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.referencesCountFormat, default: "%lld refs", manager: manager, count)
        }

        package static func commandsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.commandsCountFormat, default: "%lld cmd", manager: manager, count)
        }

        package static func toolsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.toolsCountFormat, default: "%lld tools", manager: manager, count)
        }

        package static func resourcesCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.resourcesCountFormat, default: "%lld res", manager: manager, count)
        }

        package static func popoverOpenFile(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverOpenFile, default: "Open File", manager: manager)
        }

        package static func popoverOpenHooksFile(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverOpenHooksFile, default: "Open hooks.json", manager: manager)
        }

        package static func popoverMention(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverMention, default: "@Mention", manager: manager)
        }

        package static func popoverHeadingsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverHeadingsTitle, default: "Sections", manager: manager)
        }

        package static func popoverAllowedToolsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverAllowedToolsTitle, default: "Allowed Tools", manager: manager)
        }

        package static func popoverScriptsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverScriptsTitle, default: "Scripts", manager: manager)
        }

        package static func popoverReferencesTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverReferencesTitle, default: "References", manager: manager)
        }

        package static func popoverCommandsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverCommandsTitle, default: "Commands", manager: manager)
        }

        package static func popoverMatchersTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverMatchersTitle, default: "Matchers", manager: manager)
        }

        package static func popoverInvocationPolicy(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverInvocationPolicy, default: "Invocation Policy", manager: manager)
        }

        package static func popoverHookTrustHint(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                Keys.popoverHookTrustHint,
                default: "External hook scripts require SHA-256 verification before execution.",
                manager: manager
            )
        }

        package static func popoverEnabledForAgent(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverEnabledForAgent, default: "Enabled for Agent", manager: manager)
        }

        package static func popoverDisabledForAgent(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.popoverDisabledForAgent, default: "Disabled for Agent", manager: manager)
        }

        package static func mcpAddServer(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpAddServer, default: "Add", manager: manager)
        }

        package static func mcpSyncTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSyncTooltip, default: "Sync MCP servers", manager: manager)
        }

        package static func mcpHealthCheck(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpHealthCheck, default: "Health Check", manager: manager)
        }

        package static func mcpCheckingHealth(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpCheckingHealth, default: "Checking...", manager: manager)
        }

        package static func mcpOAuthSignIn(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpOAuthSignIn, default: "OAuth 2.1 Sign In", manager: manager)
        }

        package static func mcpAuthenticating(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpAuthenticating, default: "Signing in...", manager: manager)
        }

        package static func mcpToolsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpToolsTitle, default: "Tools", manager: manager)
        }

        package static func mcpResourcesTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpResourcesTitle, default: "Resources", manager: manager)
        }

        package static func mcpSecretsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSecretsTitle, default: "Keychain Secrets", manager: manager)
        }

        package static func mcpSecretSaved(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSecretSaved, default: "Saved in Keychain", manager: manager)
        }

        package static func mcpSecretMissing(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSecretMissing, default: "Missing", manager: manager)
        }

        package static func mcpSaveSecret(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSaveSecret, default: "Save", manager: manager)
        }

        package static func mcpDeleteSecret(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpDeleteSecret, default: "Remove from Keychain", manager: manager)
        }

        package static func mcpBadgeReadOnly(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpBadgeReadOnly, default: "RO", manager: manager)
        }

        package static func mcpBadgeDestructive(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpBadgeDestructive, default: "Destructive", manager: manager)
        }

        package static func mcpEdit(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpEdit, default: "Edit", manager: manager)
        }

        package static func mcpDelete(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpDelete, default: "Delete", manager: manager)
        }

        package static func mcpPresetsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpPresetsTitle, default: "Presets", manager: manager)
        }

        package static func mcpAddEnvKey(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpAddEnvKey, default: "Add Variable", manager: manager)
        }

        package static func mcpEnvKeyPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpEnvKeyPlaceholder, default: "ENV_VAR_NAME", manager: manager)
        }

        package static func mcpSecretValuePlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.mcpSecretValuePlaceholder, default: "Secret value", manager: manager)
        }

        package static func skillInvocationPolicySummary(
            userInvocable: Bool,
            modelEnabled: Bool,
            manager: LanguageManager? = nil
        ) -> String {
            let onText = AppStrings.tr(Keys.skillPolicyStateOn, default: "on", manager: manager)
            let offText = AppStrings.tr(Keys.skillPolicyStateOff, default: "off", manager: manager)
            return AppStrings.trFormat(
                Keys.skillPolicySummary,
                default: "AAIF · user:%@ · model:%@",
                manager: manager,
                userInvocable ? onText : offText,
                modelEnabled ? onText : offText
            )
        }

        package static func hookTimeoutShort(_ seconds: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(Keys.hookTimeoutShort, default: "%ds", manager: manager, seconds)
        }
    }
}
