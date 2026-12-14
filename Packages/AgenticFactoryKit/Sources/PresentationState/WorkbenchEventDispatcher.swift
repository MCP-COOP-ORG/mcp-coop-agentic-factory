// ABOUTME: PresentationState/WorkbenchEventDispatcher.swift
// ROLE: Единый @Observable/@MainActor диспетчер доменных событий рантайма и кросс-сторовых пользовательских действий.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; хранит слабые ссылки на сторы и мутирует состояние через SSOT.
// CONTEXT: Главный диспетчер событий UDF-архитектуры, маршрутизирующий намерения пользователя и события рантайма в сторы.

package import Domain
package import Foundation
import Observation

/// Единый редьюсер `RuntimeDomainEvent` и диспетчер `WorkbenchAction` для всех сторов `WorkbenchStateContainer`.
@Observable
package final class WorkbenchEventDispatcher {
    private enum TimingNumbers {
        static let hookPulseMilliseconds: Int = 1200
        static let contextQueryPulseMilliseconds: Int = 1500
    }

    private enum TimingTokens {
        static let hookPulseDuration: Duration = .milliseconds(TimingNumbers.hookPulseMilliseconds)
        static let contextQueryPulseDuration: Duration = .milliseconds(TimingNumbers.contextQueryPulseMilliseconds)
    }

    @ObservationIgnored private weak var context: AppWorkspaceContext?
    @ObservationIgnored weak var modalRouter: ModalRouter?
    @ObservationIgnored private weak var settings: SettingsStore?
    @ObservationIgnored private weak var projects: ProjectsStore?
    @ObservationIgnored private weak var chatSession: ChatSessionStore?
    @ObservationIgnored private weak var promptComposer: PromptComposerStore?
    @ObservationIgnored private weak var orchestration: OrchestrationStore?
    @ObservationIgnored weak var sourceControl: SourceControlStore?
    @ObservationIgnored private weak var diagnostics: DiagnosticsStore?
    @ObservationIgnored private weak var browserSession: BrowserSessionStore?

    @ObservationIgnored private var hookPulseResetTasksBySessionID: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var contextPulseResetTasksByNodeID: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var lessonMutationTasksByID: [UUID: Task<Void, Never>] = [:]

    /// Хук композиционного слоя для фонового обновления манифеста неактивной сессии.
    @ObservationIgnored package var onBackgroundSessionEvent: ((AgentSessionEvent) -> Void)?
    /// Хук композиционного слоя для отложенного обновления графа контекста при изменении файлов.
    @ObservationIgnored package var onFileChanged: ((UUID) -> Void)?
    /// Хук композиционного слоя для загрузки рабочего контекста активного субагента.
    @ObservationIgnored package var onSubagentWorking: ((UUID, AgentActorTag) -> Void)?
    /// Хук композиционного слоя для обновления телеметрии хода агента.
    @ObservationIgnored package var onTelemetryUpdated: ((UUID, AgentTelemetryTurnSummary?) -> Void)?
    /// Хук композиционного слоя для фонового приёма кандидатов в уроки проекта.
    @ObservationIgnored package var onLessonCandidateProposed: ((UUID, ProjectLessonRecord) -> Void)?

    package init(
        context: AppWorkspaceContext? = nil,
        modalRouter: ModalRouter? = nil,
        settings: SettingsStore? = nil,
        projects: ProjectsStore? = nil,
        chatSession: ChatSessionStore? = nil,
        promptComposer: PromptComposerStore? = nil,
        orchestration: OrchestrationStore? = nil,
        sourceControl: SourceControlStore? = nil,
        diagnostics: DiagnosticsStore? = nil,
        browserSession: BrowserSessionStore? = nil
    ) {
        self.context = context
        self.modalRouter = modalRouter
        self.settings = settings
        self.projects = projects
        self.chatSession = chatSession
        self.promptComposer = promptComposer
        self.orchestration = orchestration
        self.sourceControl = sourceControl
        self.diagnostics = diagnostics
        self.browserSession = browserSession
    }

    /// Отменяет все активные отложенные задачи сброса импульсов UI.
    package func cancelPendingPulseTasks() {
        for task in hookPulseResetTasksBySessionID.values {
            task.cancel()
        }
        hookPulseResetTasksBySessionID.removeAll()
        for task in contextPulseResetTasksByNodeID.values {
            task.cancel()
        }
        contextPulseResetTasksByNodeID.removeAll()
        for task in lessonMutationTasksByID.values {
            task.cancel()
        }
        lessonMutationTasksByID.removeAll()
    }

    // MARK: - Редьюсер доменных событий шины

    /// Единая точка маршрутизации всех событий `RuntimeDomainEvent` в сторы представления.
    package func reduce(_ event: RuntimeDomainEvent) {
        switch event {
        case let .sessionEvent(sessionEvent):
            handleSessionEvent(sessionEvent)
        case let .turnDelta(sessionID, delta):
            handleTurnDelta(sessionID: sessionID, delta: delta)
        case let .contextQueryPulse(pulse):
            handleContextQueryPulse(pulse)
        case let .modelRateLimit(snapshot):
            orchestration?.applyModelRateLimit(snapshot)
        case let .securityAudit(auditEvent):
            handleSecurityAuditEvent(auditEvent)
        case let .lessonCandidateProposed(sessionID, candidate):
            handleLessonCandidateProposed(sessionID: sessionID, candidate: candidate)
        case let .ambientRoutineStatusChanged(projectID, status):
            orchestration?.applyAmbientRoutineStatus(status, for: projectID)
        case let .speculativeRaceUpdated(sessionID, outcome):
            handleSpeculativeRaceUpdated(sessionID: sessionID, outcome: outcome)
        }
    }

    // MARK: - Диспетчер пользовательских намерений

    /// Выполняет высокоуровневое кросс-сторовое действие `WorkbenchAction`.
    package func dispatch(_ action: WorkbenchAction) {
        switch action {
        case let .selectSession(sessionID):
            projects?.selectSession(sessionID)
            context?.selectSession(sessionID, projectID: projects?.activeProjectID)
        case let .beginNewChatDraft(projectID):
            projects?.beginNewChatDraft(projectID: projectID)
            context?.selectSession(nil, projectID: projectID)
            promptComposer?.setProjectWorkspaceActive(projectID != nil)
            promptComposer?.bottomInputMode = .prompt
        case let .deleteSession(sessionID):
            clearSessionScopedState(sessionID)
            Task { [weak projects] in
                await projects?.deleteSession(id: sessionID)
            }
        case let .updateMicroVMImageReady(isReady):
            context?.setMicroVMImageReady(isReady)
            chatSession?.updateMicroVMImageReady(isReady)
            promptComposer?.enforceMicroVMGating(isMicroVMReady: isReady)
        case let .updateRunningSessions(sessionIDs):
            context?.setRunningSessionIDs(sessionIDs)
            projects?.setRunningSessionIDs(sessionIDs)
        case let .selectActor(tag):
            context?.selectActor(tag)
            if let tag {
                chatSession?.selectedActorTag = tag
                orchestration?.selectAgent(tag)
            }
        case let .submitCurrentPrompt(sessionID):
            submitCurrentPrompt(sessionID: sessionID)
        case let .clearSessionScopedState(sessionID):
            clearSessionScopedState(sessionID)
        case let .requestProjectTrust(project):
            guard !project.isTrusted, modalRouter?.hasPendingEscalation(id: project.id) != true else { return }
            modalRouter?.enqueueEscalation(.projectTrust(project: project)) { [weak projects] resolution in
                guard resolution == .allowForProject else { return }
                Task {
                    await projects?.setProjectTrusted(id: project.id, isTrusted: true)
                }
            }
        case let .setContextSteeringPolicy(sessionID, nodeID, mode):
            context?.setContextSteeringPolicy(mode, for: nodeID, sessionID: sessionID)
        case let .clearContextSteeringScope(sessionID):
            context?.clearContextSteeringScope(sessionID: sessionID)
        case let .submitDiffHunkFeedback(sessionID, feedback):
            handleSubmitDiffHunkFeedback(sessionID: sessionID, feedback: feedback)
        case let .proposeProjectLesson(sessionID, candidate):
            handleProposeProjectLesson(sessionID: sessionID, candidate: candidate)
        case let .deleteProjectLesson(sessionID, lessonID):
            handleDeleteProjectLesson(sessionID: sessionID, lessonID: lessonID)
        }
    }

    // MARK: - Приватные обработчики событий

    private var activeSessionID: UUID? {
        context?.selectedSessionID ?? projects?.selectedSessionID
    }

    private func handleSessionEvent(_ event: AgentSessionEvent) {
        chatSession?.applyLiveActivitySignal(from: event)
        if activeSessionID == event.sessionID {
            chatSession?.applySessionEvent(event)
            applySessionEventSideEffects(event)
        } else {
            onBackgroundSessionEvent?(event)
        }
    }

    private func applySessionEventSideEffects(_ event: AgentSessionEvent) {
        switch event.payload {
        case let .logEmitted(record):
            diagnostics?.appendLog(record)
        case let .artifactProduced(fileName, kind, artifactFilePath, byteCount, sha256Hex):
            diagnostics?.upsertArtifact(
                AgentArtifactItem(
                    id: event.id,
                    fileName: fileName,
                    kind: kind,
                    timestamp: event.timestamp,
                    actorTag: event.actorTag,
                    artifactFilePath: artifactFilePath ?? "",
                    byteCount: byteCount,
                    sha256Hex: sha256Hex
                )
            )
        case let .artifactRemoved(fileName, kind):
            diagnostics?.removeArtifact(fileName: fileName, kind: kind)
        case .fileChanged:
            handleFileChangedEvent(event)
        case let .hookExecuted(decision, _) where decision.shouldDisplayInChatTimeline:
            if var activity = orchestration?.liveActivity(for: event.sessionID) {
                activity.activeHarnessCategories.insert(.hooks)
                orchestration?.applyLiveActivity(activity, for: event.sessionID)
                scheduleHookPulseReset(for: event.sessionID)
            }
        case let .subagentStateChanged(state, resetMemory):
            handleSubagentStateChanged(event, state: state, resetMemory: resetMemory)
        case let .agentSpawned(agent):
            orchestration?.applyAgentSpawned(agent, for: event.sessionID)
        case let .agentDismissed(agentID):
            orchestration?.applyAgentDismissed(agentID, for: event.sessionID)
        case let .handoffPublished(projection):
            chatSession?.applyHandoffPublished(projection, sessionID: event.sessionID)
            diagnostics?.upsertHandoffChipArtifact(projection, timestamp: event.timestamp)
        case let .squadPlanUpdated(roster):
            chatSession?.applySquadPlanUpdated(roster, sessionID: event.sessionID)
        default:
            break
        }
    }

    private func handleFileChangedEvent(_ event: AgentSessionEvent) {
        guard case let .fileChanged(
            directoryPath, fileName, kind, addedLines, deletedLines
        ) = event.payload else { return }
        let rootPath = projects?.selectedSession?.authority.rootDirectoryURL.path ?? ""
        sourceControl?.upsertChangedFile(
            AgentChangedFileItem(
                id: event.id,
                directoryPath: directoryPath,
                fileName: fileName,
                kind: kind,
                addedLines: addedLines,
                deletedLines: deletedLines,
                timestamp: event.timestamp,
                actorTag: event.actorTag,
                workspaceRootPath: rootPath
            )
        )
        onFileChanged?(event.sessionID)
    }

    private func handleSubagentStateChanged(
        _ event: AgentSessionEvent,
        state: SubagentLifecycleState,
        resetMemory: Bool
    ) {
        orchestration?.applySubagentLifecycle(state, for: event.actorTag, resetMemory: resetMemory)
        if state == .working {
            chatSession?.setActorThinking(
                actorTag: event.actorTag,
                moduleSlot: .thinking,
                sessionID: event.sessionID
            )
            onSubagentWorking?(event.sessionID, event.actorTag)
        } else {
            chatSession?.clearActorThinking(for: event.actorTag, sessionID: event.sessionID)
            if var activity = orchestration?.liveActivity(for: event.sessionID) {
                activity.clearActiveModule(for: event.actorTag)
                orchestration?.applyLiveActivity(activity, for: event.sessionID)
            }
        }
    }

    private func handleTurnDelta(sessionID: UUID, delta: TurnLiveDeltaEvent) {
        switch delta {
        case let .activeModuleChanged(actorTag, moduleKind):
            if actorTag.isDefaultRoot {
                chatSession?.setActiveModuleSlot(moduleKind, sessionID: sessionID)
            }
            chatSession?.transitionActorToThinkingIfIdle(
                actorTag: actorTag,
                moduleSlot: moduleKind,
                sessionID: sessionID
            )
            if var activity = orchestration?.liveActivity(for: sessionID) {
                activity.isMainAgentWorking = true
                activity.setActiveModule(moduleKind, for: actorTag)
                orchestration?.applyLiveActivity(activity, for: sessionID)
            }
        case let .chunkEmitted(actorTag, text):
            chatSession?.appendStreamingChunk(text, actorTag: actorTag, sessionID: sessionID)
        case let .partialStepReset(actorTag):
            chatSession?.resetActorPartialStreaming(for: actorTag, sessionID: sessionID)
        case let .stepStarted(actorTag, step):
            var stamped = step
            stamped.actorTag = actorTag
            stamped.startedAt = stamped.startedAt ?? Date()
            chatSession?.clearActorThinking(for: actorTag, sessionID: sessionID)
            chatSession?.upsertLiveStreamingStep(stamped, sessionID: sessionID)
            syncHarnessActivity(for: sessionID)
        case let .stepCompleted(actorTag, step):
            var stamped = step
            stamped.actorTag = actorTag
            stamped.completedAt = stamped.completedAt ?? Date()
            chatSession?.upsertLiveStreamingStep(stamped, sessionID: sessionID)
            chatSession?.transitionActorToThinkingIfIdle(
                actorTag: actorTag,
                moduleSlot: .thinking,
                requireTurnInFlight: true,
                sessionID: sessionID
            )
            syncHarnessActivity(for: sessionID)
        case let .telemetryUpdated(summary):
            onTelemetryUpdated?(sessionID, summary)
        }
    }

    private func syncHarnessActivity(for sessionID: UUID) {
        guard let steps = chatSession?.liveStateBySessionID[sessionID]?.liveStreamingSteps,
              var activity = orchestration?.liveActivity(for: sessionID) else {
            return
        }
        let runningSteps = steps.filter { $0.status == .running }
        var categories: Set<PipelineHarnessActivityCategory> = []
        for step in runningSteps {
            switch step.kind {
            case .externalHook:
                categories.insert(.hooks)
            case .custom:
                categories.insert(.mcp)
            default:
                break
            }
        }
        activity.activeHarnessCategories = categories
        activity.activeStepTitle = runningSteps.last.map { $0.targetLabel ?? $0.title }
        orchestration?.applyLiveActivity(activity, for: sessionID)
    }

    private func handleContextQueryPulse(_ pulse: ContextGraphQueryPulseEvent) {
        guard activeSessionID == pulse.sessionID else { return }
        orchestration?.recordContextGraphNodeAccess(nodeID: pulse.nodeID, actorTag: pulse.actorTag)
        contextPulseResetTasksByNodeID[pulse.nodeID]?.cancel()
        contextPulseResetTasksByNodeID[pulse.nodeID] = Task { [weak self] in
            try? await Task.sleep(for: TimingTokens.contextQueryPulseDuration)
            guard !Task.isCancelled, let self else { return }
            self.orchestration?.clearActiveContextGraphPulse(nodeID: pulse.nodeID)
            self.contextPulseResetTasksByNodeID.removeValue(forKey: pulse.nodeID)
        }
    }

    private func handleSecurityAuditEvent(_ auditEvent: SecurityAuditEvent) {
        guard let eventSessionID = auditEvent.sessionID, activeSessionID == eventSessionID else {
            return
        }
        diagnostics?.appendSecurityAuditEvent(auditEvent)
    }

    private func handleLessonCandidateProposed(sessionID: UUID, candidate: ProjectLessonRecord) {
        if let onLessonCandidateProposed {
            onLessonCandidateProposed(sessionID, candidate)
            return
        }
        guard activeSessionID == sessionID else { return }
        scheduleOrchestrationLessonProposal(candidate)
    }

    private func handleProposeProjectLesson(sessionID: UUID?, candidate: ProjectLessonRecord) {
        if let sessionID, activeSessionID != sessionID {
            onLessonCandidateProposed?(sessionID, candidate)
            return
        }
        scheduleOrchestrationLessonProposal(candidate)
    }

    private func handleDeleteProjectLesson(sessionID: UUID?, lessonID: UUID) {
        if let sessionID, activeSessionID != sessionID {
            return
        }
        scheduleOrchestrationLessonMutation { orchestration in
            await orchestration.deleteProjectLesson(id: lessonID)
        }
    }

    private func scheduleOrchestrationLessonProposal(_ candidate: ProjectLessonRecord) {
        scheduleOrchestrationLessonMutation { orchestration in
            await orchestration.proposeProjectLesson(candidate)
        }
    }

    private func scheduleOrchestrationLessonMutation(
        _ operation: @escaping @MainActor (OrchestrationStore) async -> Void
    ) {
        let taskID = UUID()
        lessonMutationTasksByID[taskID] = Task { [weak self] in
            defer { self?.lessonMutationTasksByID.removeValue(forKey: taskID) }
            guard !Task.isCancelled, let orchestration = self?.orchestration else { return }
            await operation(orchestration)
        }
    }

    private func scheduleHookPulseReset(for sessionID: UUID) {
        hookPulseResetTasksBySessionID[sessionID]?.cancel()
        hookPulseResetTasksBySessionID[sessionID] = Task { [weak self] in
            try? await Task.sleep(for: TimingTokens.hookPulseDuration)
            guard !Task.isCancelled, let self,
                  var activity = self.orchestration?.liveActivity(for: sessionID) else { return }
            activity.activeHarnessCategories.remove(.hooks)
            self.orchestration?.applyLiveActivity(activity, for: sessionID)
            self.hookPulseResetTasksBySessionID.removeValue(forKey: sessionID)
        }
    }

    private func submitCurrentPrompt(sessionID: UUID? = nil) {
        guard let promptComposer, let chatSession else { return }
        let actorTag = context?.activeActorTag ?? chatSession.selectedActorTag
        let shouldStopVoice = promptComposer.voiceState.isActive
        guard var submission = promptComposer.consumeSubmission(actorTag: actorTag) else {
            return
        }
        if let targetSessionID = sessionID ?? activeSessionID {
            let scope = context?.steeringScope(for: targetSessionID) ?? .empty
            if !scope.isEmpty {
                submission.steeringScope = scope
            }
            if !shouldStopVoice {
                chatSession.submitOrEnqueue(submission, for: targetSessionID)
                return
            }
            Task {
                await promptComposer.stopVoiceRecording()
                await chatSession.enqueueOrSubmit(submission, for: targetSessionID)
            }
            return
        }
        Task { [weak self] in
            guard let self else { return }
            if shouldStopVoice {
                await promptComposer.stopVoiceRecording()
            }
            guard let created = await self.projects?.materializeNewChatSession() else {
                return
            }
            let scope = self.context?.steeringScope(for: created.sessionID) ?? .empty
            if !scope.isEmpty {
                submission.steeringScope = scope
            }
            await chatSession.enqueueOrSubmit(submission, for: created.sessionID)
        }
    }

    private func handleSubmitDiffHunkFeedback(
        sessionID: UUID,
        feedback: DiffHunkRejectionFeedback
    ) {
        guard let promptComposer else { return }
        let formatted = formatDiffHunkFeedback(feedback)
        guard !formatted.isEmpty else { return }
        if promptComposer.activeSessionID == nil, activeSessionID == sessionID {
            promptComposer.switchSession(from: nil, to: sessionID)
        }
        promptComposer.appendFeedbackDraft(formatted, for: sessionID)
        if promptComposer.activeSessionID == sessionID {
            promptComposer.bottomInputMode = .prompt
        }
        modalRouter?.dismissSheet()
    }

    private func formatDiffHunkFeedback(_ feedback: DiffHunkRejectionFeedback) -> String {
        let trimmedComment = feedback.userComment.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedRawPath = feedback.relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let canonicalPath = ContextSteeringScope.canonicalRelativePath(trimmedRawPath)
        let targetPath = canonicalPath.isEmpty ? trimmedRawPath : canonicalPath
        guard !trimmedComment.isEmpty, !targetPath.isEmpty else { return "" }

        var lines: [String] = ["[Diff Review Feedback]", "File: \(targetPath)"]
        if let handoffCode = feedback.handoffCode?.trimmingCharacters(in: .whitespacesAndNewlines),
           !handoffCode.isEmpty {
            lines.append("Handoff: \(handoffCode)")
        }
        if !feedback.affectedModuleIDs.isEmpty {
            lines.append("Modules: \(feedback.affectedModuleIDs.joined(separator: ", "))")
        }
        lines.append("Feedback: \(trimmedComment)")
        return lines.joined(separator: "\n")
    }

    private func clearSessionScopedState(_ sessionID: UUID) {
        context?.clearContextSteeringScope(sessionID: sessionID)
        chatSession?.evictSession(sessionID)
        promptComposer?.evictSession(sessionID)
        orchestration?.evictSession(sessionID)
        diagnostics?.evictSession(sessionID)
        sourceControl?.evictSession(sessionID)
        if activeSessionID == sessionID {
            chatSession?.clearActiveSession()
            orchestration?.clearActiveSession()
            sourceControl?.clearActiveSession()
            diagnostics?.clearActiveSession()
            browserSession?.clearActiveSession()
        }
    }
}
