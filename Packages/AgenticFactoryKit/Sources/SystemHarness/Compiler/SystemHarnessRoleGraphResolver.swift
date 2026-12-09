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
        guard resolvedWorkflowID != direct.workflowID else {
            return direct
        }
        return SystemHarnessAgentRoleSpec(
            id: direct.id,
            roleSlug: direct.roleSlug,
            displayName: direct.displayName,
            department: direct.department,
            summary: direct.summary,
            promptTemplateName: direct.promptTemplateName,
            allowedToolKinds: direct.allowedToolKinds,
            enabledCommandKinds: direct.enabledCommandKinds,
            mcpAccessPolicy: direct.mcpAccessPolicy,
            filesystemWriteAllowed: direct.filesystemWriteAllowed,
            includesContextGraphIndex: direct.includesContextGraphIndex,
            maxContextGraphDepth: direct.maxContextGraphDepth,
            maxReActIterations: direct.maxReActIterations,
            parentRoleSlug: direct.parentRoleSlug,
            workflowID: resolvedWorkflowID
        )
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
        var visitedSlugs: Set<String> = [spec.roleSlug.lowercased()]
        var currentParentSlug = spec.parentRoleSlug

        while let parentSlug = currentParentSlug {
            let normalized = parentSlug.lowercased()
            guard visitedSlugs.insert(normalized).inserted,
                  let parentSpec = findSpec(forRoleSlug: parentSlug, in: specs) else {
                return nil
            }
            if let parentWorkflowID = parentSpec.workflowID {
                return parentWorkflowID
            }
            currentParentSlug = parentSpec.parentRoleSlug
        }
        return nil
    }

    /// Проверяет, содержит ли граф `parentRoleSlug` циклические ссылки.
    package static func hasInheritanceCycle(in specs: [SystemHarnessAgentRoleSpec]) -> Bool {
        for spec in specs {
            var visited: Set<String> = [spec.roleSlug.lowercased()]
            var currentParent = spec.parentRoleSlug
            while let parentSlug = currentParent {
                let normalized = parentSlug.lowercased()
                if !visited.insert(normalized).inserted {
                    return true
                }
                currentParent = findSpec(forRoleSlug: parentSlug, in: specs)?.parentRoleSlug
            }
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
