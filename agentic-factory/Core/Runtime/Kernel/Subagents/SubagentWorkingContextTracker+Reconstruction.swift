//
//  SubagentWorkingContextTracker+Reconstruction.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Subagents
//  Детерминированная реконструкция состояний жизненного цикла и активного контекста резидентных саб-агентов из JSONL-журналов сессии (SDD AC-2, AC-6, AC-10 / SRP / Sendable / Zero Magic)
//

import Foundation

nonisolated extension SubagentWorkingContextTracker {
    // MARK: - Детерминированная реконструкция из JSONL при переключении чатов (AC-2, AC-6, AC-10)

    /// Восстанавливает состояния жизненного цикла и слепки `SubagentWorkingContextSnapshot` всех саб-агентов сессии из их `events-SA-N.jsonl`.
    public func reconstructSession(
        sessionID: UUID,
        declaredAgents: [AgentActorTag],
        eventsByAgent: [AgentActorTag: [AgentSessionEvent]],
        telemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] = [:],
        activeExecutingAgents: Set<AgentActorTag> = [],
        workspaceRootURL: URL? = nil,
        contextGraph: ContextGraphSnapshot = .empty
    ) {
        let subagents = declaredAgents.filter(\.isSubAgent)
        var rebuiltByAgent: [AgentActorTag: MutableAgentContextState] = [:]

        for agent in subagents {
            let allEvents = eventsByAgent[agent] ?? []
            let activeSlice = SessionCatalogService.sliceEventsAfterSubagentReset(allEvents, actorTag: agent)
            var state = MutableAgentContextState()

            var hasMeaningfulActivity = false
            var estimatedFallbackTokens = 0

            for event in activeSlice {
                switch event.payload {
                case let .subagentSpawned(slice):
                    hasMeaningfulActivity = true
                    state.lifecycleState = .working
                    state.activeBrief = slice.taskGoal
                    let resolvedRecommended = slice.targetContextNodeIDs.map { raw in
                        contextGraph.resolveNode(matching: raw)?.id ?? raw
                    }
                    state.appendUniqueRecommended(resolvedRecommended)
                    estimatedFallbackTokens += HarnessRuleParser.estimateTokens(for: slice.taskGoal)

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
                    estimatedFallbackTokens += HarnessRuleParser.estimateTokens(for: preview)

                case let .agentResponseEmitted(preview, _, steps, _, _, _, _):
                    hasMeaningfulActivity = true
                    estimatedFallbackTokens += HarnessRuleParser.estimateTokens(for: preview)
                    for step in steps {
                        switch step.kind {
                        case .tool(.queryContext):
                            if let target = step.targetLabel?.trimmingCharacters(in: .whitespacesAndNewlines),
                               !target.isEmpty {
                                let canonical = contextGraph.resolveNode(matching: target)?.id ?? target
                                state.appendUniqueQueried([canonical])
                            }
                        case .tool(.readFile):
                            if let path = step.filePath ?? step.targetLabel {
                                let normalized = Self.normalizeRelativePath(path, workspaceRootURL: workspaceRootURL)
                                let stepTokens = HarnessRuleParser.estimateTokens(for: step.detailContent ?? "")
                                state.upsertTouchedFile(
                                    relativePath: normalized,
                                    wasModified: false,
                                    estimatedTokens: stepTokens
                                )
                            }
                        case .tool(.writeFile), .tool(.editFile):
                            if let path = step.filePath ?? step.targetLabel {
                                let normalized = Self.normalizeRelativePath(path, workspaceRootURL: workspaceRootURL)
                                let diskTokens = Self.estimateDiskOrPayloadFileTokens(
                                    relativePath: normalized,
                                    workspaceRootURL: workspaceRootURL,
                                    args: [:]
                                )
                                state.upsertTouchedFile(
                                    relativePath: normalized,
                                    wasModified: true,
                                    estimatedTokens: diskTokens
                                )
                            }
                        default:
                            break
                        }
                    }

                case let .fileChanged(directoryPath, fileName, _, _, _):
                    hasMeaningfulActivity = true
                    let joinedPath = directoryPath.isEmpty || directoryPath == AgentToolTokens.currentDirectoryDot
                        ? fileName
                        : "\(directoryPath)\(SandboxTokens.pathSeparator)\(fileName)"
                    let normalized = Self.normalizeRelativePath(joinedPath, workspaceRootURL: workspaceRootURL)
                    let diskTokens = Self.estimateDiskOrPayloadFileTokens(
                        relativePath: normalized,
                        workspaceRootURL: workspaceRootURL,
                        args: [:]
                    )
                    state.upsertTouchedFile(
                        relativePath: normalized,
                        wasModified: true,
                        estimatedTokens: diskTokens
                    )

                default:
                    break
                }
            }

            if activeExecutingAgents.contains(agent) {
                state.lifecycleState = .working
            } else if !hasMeaningfulActivity {
                state.resetToSleep()
            } else if state.lifecycleState == .working || state.lifecycleState == .sleeping {
                state.lifecycleState = .standby
            }

            if state.lifecycleState.hasWarmMemory {
                if let lastStepUsage = telemetryByAgent[agent]?.turns.last?.steps.last?.usage,
                   lastStepUsage.totalTokens > 0 {
                    state.estimatedWindowTokens = lastStepUsage.totalTokens
                } else {
                    state.estimatedWindowTokens = max(state.estimatedWindowTokens, estimatedFallbackTokens)
                }
            }

            rebuiltByAgent[agent] = state
        }

        applyReconstructedStates(rebuiltByAgent, sessionID: sessionID)
    }
}
