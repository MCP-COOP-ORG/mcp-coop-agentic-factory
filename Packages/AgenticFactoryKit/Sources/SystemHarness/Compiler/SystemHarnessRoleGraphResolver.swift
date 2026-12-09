// ABOUTME: SystemHarness/Compiler/SystemHarnessRoleGraphResolver.swift
// ROLE: Резолвер графа наследования ролей SystemHarness и привязки к детерминированным воркфлоу с защитой от циклов.
// BOUNDARIES: nonisolated; запрещены I/O с диска, UI-фреймворки и legacy-фолбэки.
// CONTEXT: Разрешает цепочки parentRoleSlug (Docs -> Implementer, Security/Perf -> Reviewer) в SystemHarness.

package import Domain

/// Чистый резолвер наследования ролей и воркфлоу в графе системного харнеса.
package enum SystemHarnessRoleGraphResolver: Sendable {
    /// Разрешает спецификацию роли с унаследованным `workflowID` по цепочке `parentRoleSlug`.
    package static func resolveRoleSpec(
        forRoleSlug roleSlug: String,
        in specs: [SystemHarnessAgentRoleSpec]
    ) -> SystemHarnessAgentRoleSpec? {
        guard let direct = findSpec(forRoleSlug: roleSlug, in: specs) else {
            return nil
        }
        let resolvedWorkflowID = resolveWorkflowID(for: direct, in: specs)
        return direct.withWorkflowID(resolvedWorkflowID)
    }

    /// Разрешает детерминированный воркфлоу для указанной роли с учётом наследования `parentRoleSlug`.
    package static func resolveWorkflow(
        forRoleSlug roleSlug: String,
        in specs: [SystemHarnessAgentRoleSpec]
    ) -> AgentWorkflowDefinition? {
        guard let spec = findSpec(forRoleSlug: roleSlug, in: specs),
              let workflowID = resolveWorkflowID(for: spec, in: specs) else {
            return nil
        }
        return SystemHarnessWorkflowCatalog.definition(for: workflowID)
    }

    /// Вычисляет `AgentWorkflowID` по цепочке `parentRoleSlug` с защитой от циклов.
    package static func resolveWorkflowID(
        for spec: SystemHarnessAgentRoleSpec,
        in specs: [SystemHarnessAgentRoleSpec]
    ) -> AgentWorkflowID? {
        if let directWorkflowID = spec.workflowID {
            return directWorkflowID
        }
        var inheritedWorkflowID: AgentWorkflowID?
        _ = walkParentChain(startingAt: spec, in: specs) { parentSpec in
            if let parentWorkflowID = parentSpec.workflowID {
                inheritedWorkflowID = parentWorkflowID
                return false
            }
            return true
        }
        return inheritedWorkflowID
    }

    /// Проверяет, содержит ли граф `parentRoleSlug` циклические ссылки.
    package static func hasInheritanceCycle(in specs: [SystemHarnessAgentRoleSpec]) -> Bool {
        specs.contains { spec in
            walkParentChain(startingAt: spec, in: specs) { _ in true }
        }
    }

    /// Обходит цепочку `parentRoleSlug`; возвращает `true`, если обнаружен цикл.
    private static func walkParentChain(
        startingAt spec: SystemHarnessAgentRoleSpec,
        in specs: [SystemHarnessAgentRoleSpec],
        onParent: (SystemHarnessAgentRoleSpec) -> Bool
    ) -> Bool {
        var visitedSlugs: Set<String> = [spec.roleSlug.lowercased()]
        var currentParentSlug = spec.parentRoleSlug

        while let parentSlug = currentParentSlug {
            let normalized = parentSlug.lowercased()
            guard visitedSlugs.insert(normalized).inserted else {
                return true
            }
            guard let parentSpec = findSpec(forRoleSlug: parentSlug, in: specs) else {
                return false
            }
            if !onParent(parentSpec) {
                return false
            }
            currentParentSlug = parentSpec.parentRoleSlug
        }
        return false
    }

    private static func findSpec(
        forRoleSlug roleSlug: String,
        in specs: [SystemHarnessAgentRoleSpec]
    ) -> SystemHarnessAgentRoleSpec? {
        specs.first { $0.roleSlug.caseInsensitiveCompare(roleSlug) == .orderedSame }
    }
}
