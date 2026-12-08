// ABOUTME: PresentationStateTests/ChatTimelineFeaturesStoreTests.swift
// ROLE: Тесты координации ленты чата, оверлея интерактивов, живых шагов, якорей и возврата черновика.
// BOUNDARIES: Проверяет только PresentationState и Domain без UI и реального файлового ввода-вывода.
// CONTEXT: Покрывает новые сценарии ChatSessionStore и PromptComposerStore.restoreDraft.

import Domain
import Foundation
@testable import PresentationState
import Testing

@MainActor
@Suite("Chat Timeline PresentationState Features")
struct ChatTimelineFeaturesStoreTests {
    @Test
    func `confirmUndo triggers restoreDraftAfterUndo and PromptComposerStore restores draft`() async {
        let userID = UUID()
        let mention = AtMentionAttachment(
            id: "file:Sources/App.swift",
            badge: .file,
            insertionToken: "App.swift",
            displayTitle: "App.swift",
            target: .workspaceFile(relativePath: "Sources/App.swift"),
            revealableFilePath: "Sources/App.swift"
        )
        let attachment = AgentArtifactItem(
            fileName: "spec.md",
            kind: .attachment,
            artifactFilePath: "/tmp/spec.md",
            byteCount: 128
        )
        let userMessage = ConversationMessage(
            id: userID,
            role: .user,
            text: "Update @App.swift",
            attachments: [attachment],
            mentions: [mention]
        )
        let snapshot = ChatTimelineSnapshot(
            manifest: PresentationPreviewSeeds.sampleSessions.first,
            messages: [userMessage]
        )
        let composer = PromptComposerStore()
        let port = ChatSessionActionPort(
            rollbackToUserPrompt: { _, _, _, _ in .empty },
            restoreDraftAfterUndo: { confirmation in
                composer.restoreDraft(from: confirmation)
            }
        )
        let store = ChatSessionStore(initialSnapshot: snapshot, port: port)

        let succeeded = await store.confirmUndo(for: userID, revertFileChanges: false)
        #expect(succeeded)
        #expect(composer.draftText == "Update @App.swift")
        #expect(composer.selectedMentions.count == 1)
        #expect(composer.attachments.count == 1)
        #expect(composer.attachments.first?.displayName == "spec.md")
    }

    @Test
    func `activeInteractiveOverlay follows priority and minimization toggles`() {
        let store = ChatSessionStore()
        let planMsgID = UUID()
        store.pendingPlanConfirmationMessageID = planMsgID
        #expect(store.activeInteractiveOverlay == .planProceed(messageID: planMsgID))

        let learn = HarnessLearnProposal(
            kind: .rule,
            suggestedSlug: "no-hardcode",
            title: "Zero Hardcode",
            summary: "Use DesignSystem tokens",
            recommendedScope: .local,
            markdownContent: "# Rule"
        )
        store.pendingLearnProposal = learn
        #expect(store.activeInteractiveOverlay == .learn(learn))

        let grill = InteractiveGrillQuestionPayload(
            question: "Scope?",
            options: [InteractiveGrillOption(id: "a", title: "Option A")]
        )
        store.pendingGrillPayload = grill
        #expect(store.activeInteractiveOverlay == .grill(grill))

        store.setInteractiveOverlayMinimized(true)
        #expect(store.isInteractiveOverlayMinimized)
        store.setInteractiveOverlayMinimized(false)
        #expect(!store.isInteractiveOverlayMinimized)
    }

    @Test
    func `liveStreamingSteps, step expansion, and anchor scroll requests update cleanly`() {
        let store = ChatSessionStore()
        let stepID = UUID()
        let msgID = UUID()

        store.upsertLiveStreamingStep(
            ConversationAgentStepItem(
                id: stepID,
                kind: .tool(.readFile),
                title: "Read File",
                status: .running,
                actorTag: AgentInstanceID(roleSlug: "explorer")
            )
        )
        #expect(store.liveStreamingSteps.count == 1)
        #expect(store.liveStreamingSteps[0].status == .running)

        store.upsertLiveStreamingStep(
            ConversationAgentStepItem(
                id: stepID,
                kind: .tool(.readFile),
                title: "Read File",
                durationMilliseconds: 240,
                status: .succeeded,
                actorTag: AgentInstanceID(roleSlug: "explorer")
            )
        )
        #expect(store.liveStreamingSteps.count == 1)
        #expect(store.liveStreamingSteps[0].status == .succeeded)

        #expect(store.isStepGroupExpanded(for: msgID) == true)
        store.toggleStepGroupExpansion(for: msgID)
        #expect(store.isStepGroupExpanded(for: msgID) == false)
        store.toggleStepGroupExpansion(for: msgID)
        #expect(store.isStepGroupExpanded(for: msgID) == true)
        store.toggleStepDetailExpansion(for: stepID)
        #expect(store.expandedStepIDs.contains(stepID))

        store.updateActiveVisibleUserMessage(msgID)
        #expect(store.activeVisibleUserMessageID == msgID)

        let beforeNonce = store.scrollRequestNonce
        store.requestScrollToUserMessage(msgID)
        #expect(store.scrollRequestTargetID == msgID)
        #expect(store.scrollRequestNonce == beforeNonce + 1)
    }

    @Test
    func `rateAgentTurn persists per-agent task quality vote and toggles off on repeat click`() async {
        let sessionID = UUID()
        let agentMsgID = UUID()
        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: "Group Chat",
            authority: WorkspaceAuthority(
                mode: .scratch(sessionID: sessionID),
                rootDirectoryURL: URL(fileURLWithPath: "/tmp")
            )
        )
        let agentMessage = ConversationMessage(
            id: agentMsgID,
            role: .agent,
            text: "Done",
            actorTag: AgentInstanceID(roleSlug: "explorer")
        )
        var recorded: [(UUID, AgentActorTag, AgentTurnTaskRating?)] = []
        let port = ChatSessionActionPort(
            rateAgentTurn: { _, messageID, actorTag, rating in
                recorded.append((messageID, actorTag, rating))
            }
        )
        let store = ChatSessionStore(
            initialSnapshot: ChatTimelineSnapshot(manifest: manifest, messages: [agentMessage], events: []),
            port: port
        )

        await store.rateAgentTurn(messageID: agentMsgID, rating: .positive)
        #expect(store.messages[0].taskRating == .positive)
        #expect(recorded.count == 1)
        #expect(recorded[0].1 == AgentInstanceID(roleSlug: "explorer"))
        #expect(recorded[0].2 == AgentTurnTaskRating.positive)

        await store.rateAgentTurn(messageID: agentMsgID, rating: .positive)
        #expect(store.messages[0].taskRating == nil)
        #expect(recorded.count == 2)
        #expect(recorded[1].2 == nil)

        await store.rateAgentTurn(messageID: agentMsgID, rating: .negative)
        #expect(store.messages[0].taskRating == .negative)
        #expect(recorded.count == 3)
        #expect(recorded[2].2 == AgentTurnTaskRating.negative)
    }

    @Test
    func `confirmPlanProceed and learn overlay record compact ConversationInteractiveOutcome`() async {
        let sessionID = UUID()
        let agentMsgID = UUID()
        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: "Plan Session",
            authority: WorkspaceAuthority(
                mode: .scratch(sessionID: sessionID),
                rootDirectoryURL: URL(fileURLWithPath: "/tmp")
            )
        )
        let agentMessage = ConversationMessage(
            id: agentMsgID,
            role: .agent,
            text: "Plan ready",
            hasActionablePlanArtifact: true
        )
        var outcomes: [ConversationInteractiveOutcome] = []
        let port = ChatSessionActionPort(
            submitTurn: { _, _ in
                ChatTimelineSnapshot(manifest: manifest, messages: [agentMessage], events: [])
            },
            acceptLearnProposal: { _, _ in URL(fileURLWithPath: "/tmp/rule.md") },
            recordInteractiveOutcome: { _, _, _, outcome in
                outcomes.append(outcome)
            }
        )
        let store = ChatSessionStore(
            initialSnapshot: ChatTimelineSnapshot(manifest: manifest, messages: [agentMessage], events: []),
            port: port
        )
        store.pendingPlanConfirmationMessageID = agentMsgID
        await store.confirmPlanProceed(prompt: "Proceed")
        #expect(outcomes.contains(.planConfirmed))

        let proposal = HarnessLearnProposal(
            kind: .rule,
            suggestedSlug: "no-hardcode",
            title: "No Hardcode",
            summary: "Rule",
            recommendedScope: .local,
            markdownContent: "# Rule"
        )
        store.pendingLearnProposal = proposal
        _ = await store.acceptLearnProposal(proposal)
        #expect(outcomes.contains(.learnDecision(kind: .rule, slug: "no-hardcode", accepted: true)))
    }

    @Test
    func `latestAutoScrollAnchor, turnStartedAt и activeLiveStepTitle отслеживают живой прогресс хода`() {
        let lastMsgID = UUID()
        let sessionID = UUID()
        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: "Progress Chat",
            authority: WorkspaceAuthority(
                mode: .scratch(sessionID: sessionID),
                rootDirectoryURL: URL(fileURLWithPath: "/tmp")
            )
        )
        let store = ChatSessionStore(
            initialSnapshot: ChatTimelineSnapshot(
                manifest: manifest,
                messages: [ConversationMessage(id: lastMsgID, role: .user, text: "Ping")],
                events: []
            ),
            port: .noop
        )

        #expect(store.latestAutoScrollAnchor == .message(lastMsgID))
        #expect(store.turnStartedAt == nil)
        #expect(store.activeLiveStepTitle == nil)

        store.appendStreamingChunk("Thinking...")
        #expect(store.isTurnInFlight == true)
        #expect(store.turnStartedAt != nil)
        #expect(store.latestAutoScrollAnchor == .streamingTurn)

        let stepID = UUID()
        store.upsertLiveStreamingStep(
            ConversationAgentStepItem(
                id: stepID,
                kind: .tool(.delegateSubagent),
                title: "delegate_subagent",
                targetLabel: "Browser",
                status: .running,
                actorTag: .defaultRoot
            )
        )
        #expect(store.activeLiveStepTitle == "Browser")

        store.upsertLiveStreamingStep(
            ConversationAgentStepItem(
                id: stepID,
                kind: .tool(.delegateSubagent),
                title: "delegate_subagent",
                targetLabel: "Browser",
                status: .succeeded,
                actorTag: .defaultRoot
            )
        )
        #expect(store.activeLiveStepTitle == nil)

        store.resetStreamingState()
        #expect(store.isTurnInFlight == false)
        #expect(store.turnStartedAt == nil)
        #expect(store.latestAutoScrollAnchor == .message(lastMsgID))
    }

    @Test
    func `applyLiveActivitySignal отражает спавн субагентов, fallback/ошибки LLM, инструменты и очищается при выходе`() {
        let sessionID = UUID()
        let store = ChatSessionStore(initialSnapshot: .empty, port: .noop)
        store.appendStreamingChunk(" ")

        let browserTag = AgentInstanceID(roleSlug: "browser")
        let explorerTag = AgentInstanceID(roleSlug: "explorer")
        let slice = SubagentContextSlice(
            parentSessionID: sessionID, parentEventID: UUID(), agentID: browserTag, taskGoal: "Open swift.org"
        )
        let spawned = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .subagentSpawned(contextSlice: slice)
        )
        store.applyLiveActivitySignal(from: spawned)
        #expect(store.liveActorActivities == [
            ChatLiveActorActivity(actorCode: "browser-1", statusText: "Open swift.org", isWarning: false)
        ])

        let fallback = makeLiveLogEvent(
            sessionID: sessionID, actorTag: browserTag, message: "Fallback", category: .llmResilience,
            diagnosticCode: .llmFallbackTriggered(
                failedModel: "Gemini 3.1 Flash-Lite", nextModel: "Gemma 4", reason: "503"
            )
        )
        store.applyLiveActivitySignal(from: fallback)
        #expect(store.liveActorActivities == [
            ChatLiveActorActivity(
                actorCode: "browser-1", statusText: "Gemini 3.1 Flash-Lite → Gemma 4", isWarning: true
            )
        ])

        let toolEvent = makeLiveLogEvent(
            sessionID: sessionID, actorTag: explorerTag, message: "read_file · PipelineSubagentsGridView.swift",
            category: .toolExecution,
            diagnosticCode: .toolExecuted(toolName: "read_file", target: "PipelineSubagentsGridView.swift")
        )
        store.applyLiveActivitySignal(from: toolEvent)
        #expect(store.liveActorActivities.count == 2)

        let standby = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: browserTag,
            payload: .subagentStateChanged(state: .standby, resetMemory: false)
        )
        store.applyLiveActivitySignal(from: standby)
        #expect(store.liveActorActivities.map(\.actorCode) == ["explorer-1"])

        store.resetStreamingState()
        #expect(store.liveActorActivities.isEmpty)
    }

    private func makeLiveLogEvent(
        sessionID: UUID,
        actorTag: AgentActorTag,
        message: String,
        category: AgentLogCategory,
        diagnosticCode: RuntimeDiagnosticCode
    ) -> AgentSessionEvent {
        AgentSessionEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .logEmitted(
                record: AgentRuntimeLogRecord(
                    level: .info,
                    actorTag: actorTag,
                    message: message,
                    category: category,
                    diagnosticCode: diagnosticCode
                )
            )
        )
    }

    @Test
    func `applySessionEvent скрывает внутренние userPromptSubmitted субагентов, оставляя промпты [MA] и ответы [SA]`() {
        let sessionID = UUID()
        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: "Group Chat",
            authority: WorkspaceAuthority(
                mode: .scratch(sessionID: sessionID),
                rootDirectoryURL: URL(fileURLWithPath: "/tmp")
            )
        )
        let store = ChatSessionStore(
            initialSnapshot: ChatTimelineSnapshot(manifest: manifest, messages: [], events: []),
            port: .noop
        )

        store.applySessionEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .userPromptSubmitted(promptPreview: "Check Swift version", blobReference: nil)
            )
        )
        store.applySessionEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: AgentInstanceID(roleSlug: "browser"),
                payload: .userPromptSubmitted(
                    promptPreview: "Visit https://docs.swift.org/swift-book/",
                    blobReference: nil
                )
            )
        )
        store.applySessionEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: AgentInstanceID(roleSlug: "browser"),
                payload: .agentResponseEmitted(responsePreview: "Swift 6.4", blobReference: nil)
            )
        )

        #expect(store.messages.count == 2)
        #expect(store.messages[0].role == .user)
        #expect(store.messages[0].actorTag == .defaultRoot)
        #expect(store.messages[1].role == .agent)
        #expect(store.messages[1].actorTag == AgentInstanceID(roleSlug: "browser"))
    }
}
