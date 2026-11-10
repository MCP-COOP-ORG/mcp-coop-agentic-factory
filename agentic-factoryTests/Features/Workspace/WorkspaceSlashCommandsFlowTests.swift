//
//  WorkspaceSlashCommandsFlowTests.swift
//  agentic-factoryTests
//  Features/Workspace
//  Интеграционные модульные тесты потока Slash-команд (/plan, /grill-me, /compact, /learn) между WorkspaceAgentSession, AgentOutputViewModel и WorkspaceViewModel (AC-2..AC-11 / Swift Testing / @MainActor)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Интеграционное тестирование потока Slash-команд рабочей области (Features.Workspace)", .serialized)
@MainActor
struct WorkspaceSlashCommandsFlowTests {
    private static let samplePlanCommandSlug = "plan"
    private static let sampleSkillSlug = "swiftui-audit"
    private static let sampleSkillID = "skill:swiftui-audit"
    private static let sampleProjectRootPath = "/tmp/sample-project"
    private static let sampleScratchRootPath = "/tmp/sample-scratch"

    @Test("Отправка промпта с ведущей Slash-командой автоматически сохраняет invokedSlashCommandSlug на ConversationMessage")
    func submittingPromptWithSlashCommandSetsInvokedSlugOnMessage() {
        let session = WorkspaceAgentSession(actorTag: .mainAgent)
        let samplePlan = SlashCommandDescriptor(
            id: "sys:slash:plan",
            slug: Self.samplePlanCommandSlug,
            title: "Plan",
            source: .systemHarness(.plan),
            symbolName: AppSymbols.slashCommandPlan,
            summary: "Create plan",
            executionStyle: .workflowDirective,
            lifecycleMode: .stickyReadOnly,
            blocksMutatingTools: true
        )
        session.promptComposerViewModel.availableSlashCommands = [samplePlan]

        session.promptComposerViewModel.promptText = "/plan Refactor Domain Models"
        session.promptComposerViewModel.submitPrompt()

        let userMessage = session.outputViewModel.messages.last
        #expect(userMessage?.role == .user)
        #expect(userMessage?.invokedSlashCommandSlug == Self.samplePlanCommandSlug)
        #expect(userMessage?.text == "/plan Refactor Domain Models")
    }

    @Test("Отправка промпта со Slash-командой в середине текста сохраняет invokedSlashCommandSlug на ConversationMessage")
    func submittingPromptWithMidTextSlashCommandSetsInvokedSlugOnMessage() {
        let session = WorkspaceAgentSession(actorTag: .mainAgent)
        let samplePlan = SlashCommandDescriptor(
            id: "sys:slash:plan",
            slug: Self.samplePlanCommandSlug,
            title: "Plan",
            source: .systemHarness(.plan),
            symbolName: AppSymbols.slashCommandPlan,
            summary: "Create plan",
            executionStyle: .workflowDirective,
            lifecycleMode: .stickyReadOnly,
            blocksMutatingTools: true
        )
        session.promptComposerViewModel.availableSlashCommands = [samplePlan]

        session.promptComposerViewModel.promptText = "Check Domain layer /plan without breaking tests"
        session.promptComposerViewModel.submitPrompt()

        let userMessage = session.outputViewModel.messages.last
        #expect(userMessage?.role == .user)
        #expect(userMessage?.invokedSlashCommandSlug == Self.samplePlanCommandSlug)
        #expect(userMessage?.text == "Check Domain layer /plan without breaking tests")
    }

    @Test("applyCompletedTurnMetadata очищает текст ответа от XML-тегов, прикрепляет карточку вопроса и флаг плана")
    func applyCompletedTurnMetadataCleansTextAndAttachesQuestionAndPlan() {
        let outputViewModel = AgentOutputViewModel()
        outputViewModel.appendAgentMessage("<grill_me_question>{...}</grill_me_question>Thinking...", isStreaming: true)

        let eventID = UUID()
        let questionPayload = InteractiveGrillQuestionPayload(
            question: "Should we isolate with git worktrees?",
            options: [
                InteractiveGrillOption(id: "opt_worktree", title: "Yes, use Worktrees", isRecommended: true),
                InteractiveGrillOption(id: "opt_direct", title: "No, direct checkout")
            ]
        )

        outputViewModel.applyCompletedTurnMetadata(
            eventID: eventID,
            cleanedText: "Please align on the isolation strategy below.",
            grillQuestion: questionPayload,
            hasActionablePlan: true
        )

        let completedMessage = outputViewModel.messages.last
        #expect(completedMessage?.id == eventID)
        #expect(completedMessage?.text == "Please align on the isolation strategy below.")
        #expect(completedMessage?.grillQuestionPayload?.question == "Should we isolate with git worktrees?")
        #expect(completedMessage?.hasActionablePlanArtifact == true)
        #expect(completedMessage?.isStreaming == false)
    }

    @Test("selectGrillOption фиксирует выбор в карточке, добавляет ответ пользователя в ленту и уведомляет WorkspaceViewModel")
    func selectGrillOptionUpdatesPayloadAddsUserMessageAndNotifiesWorkspace() {
        let workspaceViewModel = WorkspaceViewModel()
        let session = workspaceViewModel.activeSession
        let turnMessageID = UUID()

        let chosenOption = InteractiveGrillOption(
            id: "opt_worktree",
            title: "Worktree Isolation",
            isRecommended: true
        )
        let questionPayload = InteractiveGrillQuestionPayload(
            question: "Select mode",
            options: [chosenOption]
        )

        session.outputViewModel.appendMessage(role: .agent, text: "Initial answer")
        session.outputViewModel.applyCompletedTurnMetadata(
            eventID: turnMessageID,
            cleanedText: "Initial answer",
            grillQuestion: questionPayload,
            hasActionablePlan: false
        )

        var notifiedActor: AgentActorTag?
        var notifiedMessageID: UUID?
        var notifiedOption: InteractiveGrillOption?

        workspaceViewModel.onSelectGrillOption = { actor, msgID, option, _ in
            notifiedActor = actor
            notifiedMessageID = msgID
            notifiedOption = option
        }

        session.outputViewModel.selectGrillOption(chosenOption, forMessageID: turnMessageID)

        #expect(notifiedActor == .mainAgent)
        #expect(notifiedMessageID == turnMessageID)
        #expect(notifiedOption?.id == "opt_worktree")

        // Проверяем локальную фиксацию выбора в исходном сообщении агента
        let agentMessage = session.outputViewModel.messages.first { $0.id == turnMessageID }
        #expect(agentMessage?.grillQuestionPayload?.selectedOptionID == "opt_worktree")

        // Проверяем автоматическое добавление хода пользователя с заголовком выбранного варианта
        let lastUserMessage = session.outputViewModel.messages.last
        #expect(lastUserMessage?.role == .user)
        #expect(lastUserMessage?.text == "Worktree Isolation")
    }

    @Test("proceedWithPlan сбрасывает липкий режим Read-Only, добавляет промпт реализации и вызывает колбэк координатора")
    func proceedWithPlanClearsStickyModeAppendsProceedPromptAndCallsCoordinator() {
        let workspaceViewModel = WorkspaceViewModel()
        let session = workspaceViewModel.activeSession

        // Имитируем активный липкий режим /plan для MainAgent
        workspaceViewModel.applyActiveStickyModes([
            AgentActorTag.mainAgent.code: SessionStickySlashMode(commandKind: .plan)
        ])
        #expect(workspaceViewModel.activeStickyModeByAgent[AgentActorTag.mainAgent.code] != nil)
        #expect(session.promptComposerViewModel.activeStickySlashMode != nil)

        let planTurnMessageID = UUID()
        session.outputViewModel.appendMessage(role: .agent, text: "Plan completed")
        session.outputViewModel.applyCompletedTurnMetadata(
            eventID: planTurnMessageID,
            cleanedText: "Plan completed",
            grillQuestion: nil,
            hasActionablePlan: true
        )

        var proceededActor: AgentActorTag?
        var proceededMessageID: UUID?
        workspaceViewModel.onProceedWithPlan = { actor, messageID, _ in
            proceededActor = actor
            proceededMessageID = messageID
        }

        session.outputViewModel.proceedWithPlan(forMessageID: planTurnMessageID)

        #expect(proceededActor == .mainAgent)
        #expect(proceededMessageID == planTurnMessageID)
        #expect(workspaceViewModel.activeStickyModeByAgent[AgentActorTag.mainAgent.code] == nil)
        #expect(session.promptComposerViewModel.activeStickySlashMode == nil)

        let lastMessage = session.outputViewModel.messages.last
        #expect(lastMessage?.role == .user)
        #expect(lastMessage?.text == AppStrings.slashPlanProceedPromptText)
    }

    @Test("appendCompactionCheckpoint идемпотентно добавляет сообщение-разделитель сжатия без дублирования по ID")
    func appendCompactionCheckpointIsIdempotent() {
        let outputViewModel = AgentOutputViewModel()
        let checkpointID = UUID()
        let compactionMetadata = ContextCompactionSummaryMetadata(
            summaryMarkdown: "Summary of past turns",
            estimatedTokensBefore: 16000,
            estimatedTokensAfter: 2000,
            compactedTurnCount: 8
        )
        let checkpointMessage = ConversationMessage(
            id: checkpointID,
            role: .agent,
            text: "",
            compactionSummary: compactionMetadata
        )

        outputViewModel.appendCompactionCheckpoint(checkpointMessage)
        #expect(outputViewModel.messages.count == 1)
        #expect(outputViewModel.messages.first?.compactionSummary?.estimatedTokensBefore == 16000)

        // Повторный вызов не дублирует элемент
        outputViewModel.appendCompactionCheckpoint(checkpointMessage)
        #expect(outputViewModel.messages.count == 1)
    }

    @Test("Отключение навыка в Workspace -> Harness немедленно убирает его из availableSlashCommands, сохраняя системные команды")
    func togglingSkillInHarnessRemovesItFromSlashPaletteWhilePreservingSystemCommands() {
        let workspaceViewModel = WorkspaceViewModel()
        let skillEntity = HarnessEntityDescriptor(
            id: Self.sampleSkillID,
            kind: .skill,
            scope: .local,
            title: Self.sampleSkillSlug,
            sourceDisplayPath: ".agents/skills/\(Self.sampleSkillSlug)",
            canonicalFilePath: "/tmp/project/.agents/skills/\(Self.sampleSkillSlug)/SKILL.md",
            payload: .skill(
                description: "Automated audit skill",
                scriptNames: [],
                referenceNames: [],
                compatibility: nil,
                allowedTools: []
            )
        )

        let catalog = HarnessCatalogSnapshot(items: [skillEntity])
        workspaceViewModel.applyHarnessCatalog(catalog)

        let initialCommands = workspaceViewModel.activePromptComposerViewModel.availableSlashCommands
        #expect(initialCommands.contains { $0.slug == Self.sampleSkillSlug })
        #expect(initialCommands.contains { $0.slug == Self.samplePlanCommandSlug })

        // Отключаем навык для выбранного агента
        workspaceViewModel.toggleHarnessEntityBinding(id: Self.sampleSkillID, for: workspaceViewModel.selectedAgent)
        let updatedCommands = workspaceViewModel.activePromptComposerViewModel.availableSlashCommands
        #expect(!updatedCommands.contains { $0.slug == Self.sampleSkillSlug })
        #expect(updatedCommands.contains { $0.slug == Self.samplePlanCommandSlug })

        // Включаем обратно
        workspaceViewModel.toggleHarnessEntityBinding(id: Self.sampleSkillID, for: workspaceViewModel.selectedAgent)
        let reenabledCommands = workspaceViewModel.activePromptComposerViewModel.availableSlashCommands
        #expect(reenabledCommands.contains { $0.slug == Self.sampleSkillSlug })
    }

    @Test("canSaveLearnProposalLocally разрешает локальное сохранение только для проектных сессий и блокирует для Scratch")
    func canSaveLearnProposalLocallyRespectsScratchVsProjectAuthority() {
        let workspaceViewModel = WorkspaceViewModel()

        workspaceViewModel.applyCheckoutAuthority(nil)
        #expect(!workspaceViewModel.canSaveLearnProposalLocally)

        let scratchAuthority = WorkspaceAuthority(
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleScratchRootPath)
        )
        workspaceViewModel.applyCheckoutAuthority(scratchAuthority)
        #expect(!workspaceViewModel.canSaveLearnProposalLocally)

        let projectAuthority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: Self.sampleProjectRootPath),
            rootDirectoryURL: URL(fileURLWithPath: Self.sampleProjectRootPath)
        )
        workspaceViewModel.applyCheckoutAuthority(projectAuthority)
        #expect(workspaceViewModel.canSaveLearnProposalLocally)
    }

    @Test("applyPendingLearnProposal, confirmLearnProposal и dismissLearnProposal управляют состоянием баннера /learn")
    func learnProposalLifecycleAndCallbacks() {
        let workspaceViewModel = WorkspaceViewModel()
        #expect(workspaceViewModel.pendingLearnProposal == nil)

        let proposal = HarnessLearnProposal(
            kind: .skill,
            suggestedSlug: "swiftui-glass",
            title: "SwiftUI Glass",
            summary: "Reusable liquid glass audit checklist",
            recommendedScope: .local,
            markdownContent: "# Instructions"
        )

        workspaceViewModel.applyPendingLearnProposal(proposal)
        #expect(workspaceViewModel.pendingLearnProposal?.suggestedSlug == "swiftui-glass")

        var savedScope: HarnessScope?
        var savedAgent: AgentActorTag?
        workspaceViewModel.onConfirmLearnProposal = { scope, agent in
            savedScope = scope
            savedAgent = agent
        }

        workspaceViewModel.confirmLearnProposal(scope: .global)
        #expect(workspaceViewModel.pendingLearnProposal == nil)
        #expect(savedScope == .global)
        #expect(savedAgent == workspaceViewModel.selectedAgent)

        // Повторное выставление и отклонение предложения
        workspaceViewModel.applyPendingLearnProposal(proposal)
        #expect(workspaceViewModel.pendingLearnProposal != nil)

        var didDismiss = false
        workspaceViewModel.onDismissLearnProposal = {
            didDismiss = true
        }

        workspaceViewModel.dismissLearnProposal()
        #expect(workspaceViewModel.pendingLearnProposal == nil)
        #expect(didDismiss)
    }
}
