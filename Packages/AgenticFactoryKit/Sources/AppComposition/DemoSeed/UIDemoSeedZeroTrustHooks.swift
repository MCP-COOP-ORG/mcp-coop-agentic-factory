// ABOUTME: AppComposition/DemoSeed/UIDemoSeedZeroTrustHooks.swift
// ROLE: Фабрика тестовых эскалаций и модальных окон Zero-Trust для UI-тестов при MCP_COOP_UI_DEMO_SEED=1.
// BOUNDARIES: Внутренние хелперы без публичных типов вне AppComposition; компилируются только в DEBUG.
// CONTEXT: Предоставляет детерминированные триггеры для проверки диалогов эскалаций безопасности.

#if DEBUG
    import Domain
    import Foundation
    import PresentationState

    /// Хелперы триггеров Zero-Trust модальных окон и контролируемых эскалаций для UI-тестов.
    enum UIDemoSeedZeroTrustHooks {
        /// Диспетчеризует триггер модального окна по ключу из окружения или slash-команды.
        @MainActor
        static func triggerByKey(_ key: String, on modalRouter: ModalRouter, sessionID: UUID) {
            switch key.lowercased() {
            case "dry-run", UIDemoSeedTokens.slashDemoDryRun:
                triggerShadowDryRunReview(on: modalRouter, sessionID: sessionID)
            case "browser", UIDemoSeedTokens.slashDemoBrowser:
                triggerBrowserTakeover(on: modalRouter, sessionID: sessionID)
            case "escalate-cmd", UIDemoSeedTokens.slashDemoEscalateCmd:
                enqueueCommandEscalation(on: modalRouter, sessionID: sessionID)
            case "escalate-hook", UIDemoSeedTokens.slashDemoEscalateHook:
                enqueueUntrustedHookEscalation(on: modalRouter, sessionID: sessionID)
            case "escalate-mcp", UIDemoSeedTokens.slashDemoEscalateMCP:
                enqueueMCPEscalation(on: modalRouter, sessionID: sessionID)
            default:
                break
            }
        }

        @MainActor
        static func triggerShadowDryRunReview(on modalRouter: ModalRouter, sessionID: UUID) {
            modalRouter.present(.shadowDryRunReview(sessionID: sessionID))
        }

        @MainActor
        static func triggerBrowserTakeover(on modalRouter: ModalRouter, sessionID: UUID) {
            modalRouter.present(.browserTakeover(sessionID: sessionID))
        }

        @MainActor
        static func enqueueCommandEscalation(
            on modalRouter: ModalRouter,
            sessionID: UUID,
            command: String = "git push origin main --force"
        ) {
            let request = WorkbenchEscalationRequest(
                kind: .commandPermission(
                    sessionID: sessionID,
                    commandLine: command,
                    verdict: .ask(reason: "Destructive git force push requires manual review")
                )
            )
            modalRouter.enqueueEscalation(request)
        }

        @MainActor
        static func enqueueUntrustedHookEscalation(
            on modalRouter: ModalRouter,
            sessionID: UUID
        ) {
            let hook = AgentHookDescriptor(
                id: "hook-security-check",
                eventKind: .userPromptSubmit,
                title: "Pre-execution Static Guard",
                source: .externalScript(scriptPath: "scripts/guard.sh", expectedSHA256: nil)
            )
            let request = WorkbenchEscalationRequest(
                kind: .untrustedHook(
                    sessionID: sessionID,
                    hook: hook,
                    actualSHA256: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
                )
            )
            modalRouter.enqueueEscalation(request)
        }

        @MainActor
        static func enqueueMCPEscalation(
            on modalRouter: ModalRouter,
            sessionID: UUID
        ) {
            let mcpRequest = MCPUserEscalationRequest(
                sessionID: sessionID,
                serverID: "filesystem-mcp",
                serverTitle: "Local File System",
                kind: .destructiveToolConfirmation(
                    toolName: "delete_file",
                    argumentsSummary: "path: /critical/config.json"
                )
            )
            let request = WorkbenchEscalationRequest(kind: .mcp(mcpRequest))
            modalRouter.enqueueEscalation(request)
        }
    }
#endif
