// ABOUTME: AppComposition/DemoSeed/UIDemoSeedOfflineTurnMock.swift
// ROLE: Офлайн-обработчик хода агента для UI-демо режима без сетевого доступа и LLM API ключей.
// BOUNDARIES: Внутренний хелпер AppComposition; вызывается строго при MCP_COOP_UI_DEMO_SEED=1; только DEBUG.
// CONTEXT: Записывает детерминированный ответ агента, шаги или триггеры Zero-Trust модалок в sessionEventStore.

#if DEBUG
    import Domain
    import Foundation
    import PresentationState

    enum UIDemoSeedOfflineTurnMock {
        private static let mockReplyDelaySeconds: TimeInterval = 0.2
        private static let demoSlashCommands: Set<String> = [
            UIDemoSeedTokens.slashDemoDryRun,
            UIDemoSeedTokens.slashDemoBrowser,
            UIDemoSeedTokens.slashDemoEscalateCmd,
            UIDemoSeedTokens.slashDemoEscalateHook,
            UIDemoSeedTokens.slashDemoEscalateMCP
        ]

        /// Проверяет, включен ли демо-режим, и при наличии флага обрабатывает ход агента локально.
        static func handleDemoTurnIfNeeded(
            services: RuntimeServiceGraph,
            coordinator: WorkbenchCoordinatorBox,
            sessionID: UUID,
            submission: PromptTurnSubmission
        ) async throws -> ChatTimelineSnapshot? {
            guard UIDemoSeedBootstrapper.isDemoSeedEnabled else { return nil }

            let trimmedPrompt = submission.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if demoSlashCommands.contains(trimmedPrompt.lowercased()),
               let modalRouter = coordinator.workbench?.modalRouter {
                UIDemoSeedZeroTrustHooks.triggerByKey(trimmedPrompt, on: modalRouter, sessionID: sessionID)
            }

            let userPromptEvent = AgentSessionEvent(
                sessionID: sessionID,
                actorTag: submission.actorTag,
                timestamp: Date(),
                payload: .userPromptSubmitted(
                    promptPreview: submission.prompt,
                    blobReference: nil,
                    attachments: [],
                    slashCommandSlug: submission.invokedSlashCommand?.explicitDescriptor?.slug,
                    mentions: submission.resolvedMentions
                )
            )
            try await services.sessionEventStore.appendEvent(userPromptEvent)

            let mockReplyText = UIDemoSeedTokens.mockReplyStreamPrefix + submission.prompt
            let agentResponseEvent = AgentSessionEvent(
                sessionID: sessionID,
                actorTag: submission.actorTag,
                timestamp: Date().addingTimeInterval(mockReplyDelaySeconds),
                payload: .agentResponseEmitted(
                    responsePreview: mockReplyText,
                    blobReference: nil,
                    steps: [
                        ConversationAgentStepItem(
                            kind: .custom("Mock Tool"),
                            title: "Mock Tool Execution",
                            status: .succeeded,
                            actorTag: submission.actorTag
                        )
                    ]
                )
            )
            try await services.sessionEventStore.appendEvent(agentResponseEvent)

            return try await LiveChatAndComposerPorts.buildTimelineSnapshot(
                services: services,
                coordinator: coordinator,
                sessionID: sessionID,
                actorTag: submission.actorTag
            )
        }
    }
#endif
