// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentWorkingContextTracker+Reconstruction.swift
// ROLE: Детерминированная реконструкция жизненного цикла и контекста резидентных субагентов из JSONL-журналов сессии.
// BOUNDARIES: Nonisolated-расширение; запрещены зависимости от SwiftUI, @MainActor, мутации диска и сетевые вызовы.
// CONTEXT: Восстанавливает состояние отряда субагентов в SubagentWorkingContextTracker при переключении или Replay сессии через RuntimeTurnOrchestrator.

package import Domain
package import Foundation
import EngineSandbox

package extension SubagentWorkingContextTracker {
    /// Восстанавливает состояния жизненного цикла и слепки `SubagentWorkingContextSnapshot` саб-агентов сессии из их
    /// `events-SA-N.jsonl`.
    func reconstructSession(
        sessionID: UUID,
        declaredAgents: [AgentActorTag],
        eventsByAgent: [AgentActorTag: [AgentSessionEvent]],
        telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] = [:],
        activeExecutingAgents: Set<AgentActorTag> = [],
        workspaceRootURL: URL? = nil,
        contextGraph: ContextGraphSnapshot = .empty
    ) {
        let subagents = declaredAgents.filter { !$0.isDefaultRoot }
        var rebuiltByAgent: [AgentActorTag: MutableAgentContextState] = [:]

        let environment = ReconstructionEnvironment(
            workspaceRootURL: workspaceRootURL,
            contextGraph: contextGraph
        )
        for agent in subagents {
            rebuiltByAgent[agent] = rebuildAgentState(
                for: agent,
                allEvents: eventsByAgent[agent] ?? [],
                telemetry: telemetryByAgent[agent],
                isActiveExecuting: activeExecutingAgents.contains(agent),
                environment: environment
            )
        }
        applyReconstructedStates(rebuiltByAgent, sessionID: sessionID)
    }

    private struct ReconstructionEnvironment {
        let workspaceRootURL: URL?
        let contextGraph: ContextGraphSnapshot
    }

    private func rebuildAgentState(
        for agent: AgentActorTag,
        allEvents: [AgentSessionEvent],
        telemetry: AgentSessionTelemetrySnapshot?,
        isActiveExecuting: Bool,
        environment: ReconstructionEnvironment
    ) -> MutableAgentContextState {
        let activeSlice = SessionCatalogService.sliceEventsAfterSubagentReset(allEvents, actorTag: agent)
        var state = MutableAgentContextState()
        var hasMeaningfulActivity = false
        var estimatedFallbackTokens = 0

        for event in activeSlice {
            applyReconstructedEvent(
                event,
                state: &state,
                hasMeaningfulActivity: &hasMeaningfulActivity,
                estimatedFallbackTokens: &estimatedFallbackTokens,
                environment: environment
            )
        }

        if isActiveExecuting {
            state.lifecycleState = .working
        } else if !hasMeaningfulActivity {
            state.resetToSleep()
        } else if state.lifecycleState == .working || state.lifecycleState == .sleeping {
            state.lifecycleState = .standby
        }

        if state.lifecycleState.hasWarmMemory {
            if let lastStepUsage = telemetry?.turns.last?.steps.last?.usage,
               lastStepUsage.totalTokens > 0 {
                state.estimatedWindowTokens = lastStepUsage.totalTokens
            } else {
                state.estimatedWindowTokens = max(state.estimatedWindowTokens, estimatedFallbackTokens)
            }
        }
        return state
    }

    private func applyReconstructedEvent(
        _ event: AgentSessionEvent,
        state: inout MutableAgentContextState,
        hasMeaningfulActivity: inout Bool,
        estimatedFallbackTokens: inout Int,
        environment: ReconstructionEnvironment
    ) {
        switch event.payload {
        case let .subagentSpawned(slice):
            hasMeaningfulActivity = true
            state.lifecycleState = .working
            state.activeBrief = slice.taskGoal
            let resolvedRecommended = slice.targetContextNodeIDs.map { raw in
                environment.contextGraph.resolveNode(matching: raw)?.id ?? raw
            }
            state.appendUniqueRecommended(resolvedRecommended)
            estimatedFallbackTokens += HarnessTokens.estimateTokens(for: slice.taskGoal)

        case let .subagentStateChanged(newState, resetMemory):
            if resetMemory {
                state.resetToSleep()
                hasMeaningfulActivity = false
                estimatedFallbackTokens = 0
            } else {
                state.lifecycleState = newState
                if newState != .sleeping {
                    hasMeaningfulActivity = true
                }
            }

        case let .userPromptSubmitted(preview, _, _, _, _):
            hasMeaningfulActivity = true
            if state.activeBrief == nil {
                state.activeBrief = preview
            }
            estimatedFallbackTokens += HarnessTokens.estimateTokens(for: preview)

        case let .agentResponseEmitted(preview, _, steps, _, _, _, _, _, _, timelineSegments):
            hasMeaningfulActivity = true
            estimatedFallbackTokens += HarnessTokens.estimateTokens(for: preview)
            let effectiveSteps = steps.isEmpty ? timelineSegments.flattenedSteps : steps
            applyResponseSteps(
                effectiveSteps,
                state: &state,
                workspaceRootURL: environment.workspaceRootURL,
                contextGraph: environment.contextGraph
            )

        case let .fileChanged(directoryPath, fileName, _, _, _):
            hasMeaningfulActivity = true
            let joinedPath = directoryPath.isEmpty || directoryPath == AgentToolTokens.currentDirectoryDot
                ? fileName
                : "\(directoryPath)\(SandboxTokens.pathSeparator)\(fileName)"
            let normalized = Self.normalizeRelativePath(joinedPath, workspaceRootURL: environment.workspaceRootURL)
            let diskTokens = Self.estimateDiskOrPayloadFileTokens(
                relativePath: normalized,
                workspaceRootURL: environment.workspaceRootURL,
                args: [:]
            )
            state.upsertTouchedFile(relativePath: normalized, wasModified: true, estimatedTokens: diskTokens)

        default:
            break
        }
    }

    private func applyResponseSteps(
        _ steps: [ConversationAgentStepItem],
        state: inout MutableAgentContextState,
        workspaceRootURL: URL?,
        contextGraph: ContextGraphSnapshot
    ) {
        for step in steps {
            switch step.kind {
            case .tool(.queryContext):
                if let target = step.targetLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !target.isEmpty {
                    let canonical = contextGraph.resolveNode(matching: target)?.id ?? target
                    state.appendUniqueQueried([canonical])
                }
            case .tool(.readFile):
                if let path = step.filePath ?? step.targetLabel {
                    let normalized = Self.normalizeRelativePath(path, workspaceRootURL: workspaceRootURL)
                    let stepTokens = HarnessTokens.estimateTokens(for: step.detailContent ?? "")
                    state.upsertTouchedFile(relativePath: normalized, wasModified: false, estimatedTokens: stepTokens)
                }
            case .tool(.writeFile), .tool(.editFile):
                if let path = step.filePath ?? step.targetLabel {
                    let normalized = Self.normalizeRelativePath(path, workspaceRootURL: workspaceRootURL)
                    let diskTokens = Self.estimateDiskOrPayloadFileTokens(
                        relativePath: normalized,
                        workspaceRootURL: workspaceRootURL,
                        args: [:]
                    )
                    state.upsertTouchedFile(relativePath: normalized, wasModified: true, estimatedTokens: diskTokens)
                }
            default:
                break
            }
        }
    }
}
