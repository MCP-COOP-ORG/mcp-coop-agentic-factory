// ABOUTME: EngineRuntime/Kernel/Subagents/SquadSubtreeLifecycleController.swift
// ROLE: Каскадное управление жизненным циклом поддерева агентов (Stop / Sleep / Dismiss) с полным сохранением конвертов #H-N.
// BOUNDARIES: Nonisolated Sendable-контроллер; запрещены удаление конвертов из SessionHandoffBlackboard и UI-зависимости.
// CONTEXT: Разделяется между SubagentOrchestrationService и RuntimeTurnOrchestrator для рекурсивных операций над поддеревьями агентов.

package import Domain
import Foundation
import SystemHarness

/// Контроллер каскадных переходов жизненного цикла (`Stop`, `Sleep`, `Dismiss`) по всему рекурсивному поддереву
/// потомков с сохранением выпущенных конвертов `#H-N` на `SessionHandoffBlackboard`.
struct SquadSubtreeLifecycleController: Sendable {
    let kernel: AgentKernel
    let agentTreeRegistry: SessionAgentTreeRegistry
    let disjointPathGuard: DisjointPathOwnershipGuard
    let cancellationRegistry: AgentTurnCancellationRegistry
    let workingContextTracker: SubagentWorkingContextTracker
    let systemHarnessProvider: any SystemHarnessProviding

    package init(
        kernel: AgentKernel,
        agentTreeRegistry: SessionAgentTreeRegistry,
        disjointPathGuard: DisjointPathOwnershipGuard,
        cancellationRegistry: AgentTurnCancellationRegistry,
        workingContextTracker: SubagentWorkingContextTracker,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.kernel = kernel
        self.agentTreeRegistry = agentTreeRegistry
        self.disjointPathGuard = disjointPathGuard
        self.cancellationRegistry = cancellationRegistry
        self.workingContextTracker = workingContextTracker
        self.systemHarnessProvider = systemHarnessProvider
    }

    /// Каскадно останавливает активное исполнение целевого агента и всех его потомков любой глубины, сохраняя `#H-N`.
    package func stopSubtree(sessionID: UUID, actorTag: AgentActorTag) async {
        let activeBeforeCancel = cancellationRegistry.activeAgents(in: sessionID)
        let targetIDs = collectCascadeTargetIDs(
            sessionID: sessionID,
            actorTag: actorTag,
            includeRootFallbackSquad: actorTag.isDefaultRoot
        )

        for targetID in targetIDs.reversed() {
            cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: targetID)
        }
        if actorTag.isDefaultRoot {
            cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: .defaultRoot)
        }

        var didMutateTree = false
        for targetID in targetIDs.reversed() where !targetID.isDefaultRoot {
            await disjointPathGuard.releaseClaim(
                sessionID: sessionID,
                agentID: targetID,
                removeIsolatedSnapshot: false
            )
            let wasRegisteredInCancel = activeBeforeCancel.contains(targetID)
            let trackerWasWorking = workingContextTracker.lifecycleState(
                sessionID: sessionID,
                actorTag: targetID
            ) == .working
            let treeDesc = agentTreeRegistry.descriptor(sessionID: sessionID, agentID: targetID)
            let treeWasWorking = treeDesc?.lifecycleState == .working

            if treeWasWorking {
                _ = agentTreeRegistry.transitionLifecycleState(
                    sessionID: sessionID,
                    agentID: targetID,
                    to: .standby
                )
                didMutateTree = true
            }
            if trackerWasWorking || treeWasWorking, !wasRegisteredInCancel {
                await markStoppedInKernelAndTracker(sessionID: sessionID, actorTag: targetID)
            }
        }

        if didMutateTree {
            await emitUpdatedSquadRoster(sessionID: sessionID, actorTag: actorTag)
        }
    }

    /// Каскадно переводит целевого агента и всех его потомков в `Sleep` со сбросом рабочего окна и KV-кэша, сохраняя
    /// `#H-N`.
    package func sleepSubtree(sessionID: UUID, actorTag: AgentActorTag) async {
        let targetIDs = collectCascadeTargetIDs(
            sessionID: sessionID,
            actorTag: actorTag,
            includeRootFallbackSquad: actorTag.isDefaultRoot
        )
        var didMutateTree = false

        for targetID in targetIDs.reversed() where !targetID.isDefaultRoot {
            if cancellationRegistry.activeAgents(in: sessionID).contains(targetID) {
                cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: targetID)
            }
            await disjointPathGuard.releaseClaim(
                sessionID: sessionID,
                agentID: targetID,
                removeIsolatedSnapshot: false
            )
            await kernel.endAgentTurnExecution(sessionID: sessionID, actorTag: targetID)
            workingContextTracker.resetSubagentToSleep(sessionID: sessionID, actorTag: targetID)

            if agentTreeRegistry.descriptor(sessionID: sessionID, agentID: targetID) != nil {
                _ = agentTreeRegistry.transitionLifecycleState(
                    sessionID: sessionID,
                    agentID: targetID,
                    to: .standby,
                    clearWarmHistory: true
                )
                didMutateTree = true
            }
            _ = try? await kernel.recordSubagentLifecycleTransition(
                sessionID: sessionID,
                actorTag: targetID,
                state: .sleeping,
                resetMemory: true
            )
        }

        if didMutateTree {
            await emitUpdatedSquadRoster(sessionID: sessionID, actorTag: actorTag)
        }
    }

    /// Каскадно распускает (`Dismiss`) целевого дочернего агента и всё его поддерево потомков снизу вверх, удаляя
    /// изолированные CoW-снапшоты, публикуя `agentDismissed` и сохраняя все `#H-N` на `SessionHandoffBlackboard`.
    @discardableResult
    package func dismissSubtree(sessionID: UUID, actorTag: AgentActorTag) async -> [AgentInstanceID] {
        let subtreeDescriptors = agentTreeRegistry.descendantSubtree(
            sessionID: sessionID,
            from: actorTag,
            includeDismissed: false
        )
        var targetIDs = subtreeDescriptors.map(\.id).filter { !$0.isDefaultRoot }
        if targetIDs.isEmpty, !actorTag.isDefaultRoot {
            targetIDs = [actorTag]
        }

        var dismissedIDs: [AgentInstanceID] = []
        for targetID in targetIDs.reversed() {
            if cancellationRegistry.activeAgents(in: sessionID).contains(targetID) {
                cancellationRegistry.cancelAgent(sessionID: sessionID, actorTag: targetID)
            }
            await disjointPathGuard.releaseClaim(
                sessionID: sessionID,
                agentID: targetID,
                removeIsolatedSnapshot: true
            )
            await kernel.removeAgentIsolatedSnapshot(sessionID: sessionID, actorTag: targetID)
            await kernel.endAgentTurnExecution(sessionID: sessionID, actorTag: targetID)
            workingContextTracker.resetSubagentToSleep(sessionID: sessionID, actorTag: targetID)
            _ = try? await kernel.recordSubagentLifecycleTransition(
                sessionID: sessionID,
                actorTag: targetID,
                state: .sleeping,
                resetMemory: true
            )
            _ = agentTreeRegistry.transitionLifecycleState(
                sessionID: sessionID,
                agentID: targetID,
                to: .dismissed,
                clearWarmHistory: true
            )
            _ = try? await kernel.recordSquadLifecycleEvent(
                sessionID: sessionID,
                actorTag: targetID,
                payload: .agentDismissed(agentID: targetID)
            )
            dismissedIDs.append(targetID)
        }

        if !dismissedIDs.isEmpty {
            await emitUpdatedSquadRoster(sessionID: sessionID, actorTag: .defaultRoot)
        }
        return dismissedIDs
    }

    // MARK: - Приватные помощники обхода и синхронизации состояния

    private func collectCascadeTargetIDs(
        sessionID: UUID,
        actorTag: AgentActorTag,
        includeRootFallbackSquad: Bool
    ) -> [AgentInstanceID] {
        var ordered = agentTreeRegistry
            .descendantSubtree(sessionID: sessionID, from: actorTag, includeDismissed: false)
            .map(\.id)
        if !ordered.contains(actorTag) {
            ordered.insert(actorTag, at: 0)
        }
        if includeRootFallbackSquad {
            for declared in systemHarnessProvider.declaredSquadAgents
                where !declared.isDefaultRoot && !ordered.contains(declared) {
                let state = workingContextTracker.lifecycleState(sessionID: sessionID, actorTag: declared)
                if state != .sleeping || cancellationRegistry.activeAgents(in: sessionID).contains(declared) {
                    ordered.append(declared)
                }
            }
        }
        return ordered
    }

    private func markStoppedInKernelAndTracker(sessionID: UUID, actorTag: AgentActorTag) async {
        _ = workingContextTracker.recordDelegationFinished(
            sessionID: sessionID,
            actorTag: actorTag,
            finalState: .stopped
        )
        await kernel.endAgentTurnExecution(sessionID: sessionID, actorTag: actorTag)
        _ = try? await kernel.recordSubagentLifecycleTransition(
            sessionID: sessionID,
            actorTag: actorTag,
            state: .stopped,
            resetMemory: false
        )
    }

    private func emitUpdatedSquadRoster(sessionID: UUID, actorTag: AgentActorTag) async {
        let roster = agentTreeRegistry.currentSquadRoster(sessionID: sessionID)
        _ = try? await kernel.recordSquadLifecycleEvent(
            sessionID: sessionID,
            actorTag: actorTag,
            payload: .squadPlanUpdated(roster: roster)
        )
    }
}
