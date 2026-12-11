// ABOUTME: EngineContext/GraphScanner/ContextGraphDiffImpactAnalyzer.swift
// ROLE: Детерминированный анализатор архитектурного влияния диффа на узлы и контракты графа контекста (.context/).
// BOUNDARIES: Чистый Sendable без дискового I/O, мутабельного состояния и зависимостей от UI/EngineRuntime.
// CONTEXT: Вычисляет затронутые модули, контракты IMPLEMENTS/USES и неотслеживаемые пути по ContextGraphSnapshot за <1 мс.

package import Domain
import Foundation

/// Чистый анализатор влияния изменённых путей диффа на модули и контракты `.context/`.
package struct ContextGraphDiffImpactAnalyzer: Sendable {
    package init() {}

    /// Вычисляет затронутые модули, контракты (`IMPLEMENTS` / `USES`) и неотслеживаемые пути без дискового I/O.
    package func analyze(
        relativePaths: [String],
        in snapshot: ContextGraphSnapshot
    ) -> DiffArchitecturalImpact {
        let canonicalPaths = ContextSteeringScope.canonicalUniquePaths(from: relativePaths)
        guard !canonicalPaths.isEmpty, !snapshot.isEmpty else {
            return .empty
        }

        let ownersByPath = buildOwnersIndex(in: snapshot)
        var moduleIDs: Set<String> = []
        var contractIDs: Set<String> = []
        var untrackedPaths: Set<String> = []

        for path in canonicalPaths {
            guard let owners = ownersByPath[path], !owners.isEmpty else {
                untrackedPaths.insert(path)
                continue
            }
            for owner in owners {
                collectImpact(from: owner, in: snapshot, moduleIDs: &moduleIDs, contractIDs: &contractIDs)
            }
        }

        return DiffArchitecturalImpact(
            affectedModuleIDs: moduleIDs.sorted(),
            affectedContractIDs: contractIDs.sorted(),
            untrackedRelativePaths: untrackedPaths.sorted()
        )
    }

    private func buildOwnersIndex(in snapshot: ContextGraphSnapshot) -> [String: [ContextGraphNodeDescriptor]] {
        var ownersByPath: [String: [ContextGraphNodeDescriptor]] = [:]
        for node in snapshot.orderedNodes {
            for rawFile in node.sourceFiles + node.testFiles {
                let canonical = ContextSteeringScope.canonicalRelativePath(rawFile)
                guard !canonical.isEmpty else { continue }
                ownersByPath[canonical, default: []].append(node)
            }
        }
        return ownersByPath
    }

    private func collectImpact(
        from owner: ContextGraphNodeDescriptor,
        in snapshot: ContextGraphSnapshot,
        moduleIDs: inout Set<String>,
        contractIDs: inout Set<String>
    ) {
        if owner.kind == .module {
            moduleIDs.insert(owner.id)
        }
        for relation in owner.relations where relation.kind == .implements || relation.kind == .uses {
            guard !relation.isBroken else { continue }
            let targetLookup = relation.resolvedNodeID ?? relation.rawTarget
            guard let targetNode = snapshot.resolveNode(matching: targetLookup),
                  targetNode.kind == .contract else {
                continue
            }
            contractIDs.insert(targetNode.id)
        }
    }
}
