// ABOUTME: EngineRuntime/Kernel/SessionHandoffAttributionResolver.swift
// ROLE: Детерминированный резолвер атрибуции изменённых файлов к конвертам хэндоффов сессии (#H-N).
// BOUNDARIES: Чистый Sendable без дискового I/O, акторов и UI-зависимостей; опирается на ContextSteeringScope.canonicalRelativePath.
// CONTEXT: Сопоставляет пути диффа с HandoffEnvelope из SessionHandoffBlackboard для отображения авторов и статусов #H-N.

package import Domain
import Foundation

/// Чистый резолвер атрибуции путей диффа к опубликованным конвертам `#H-N` текущей сессии.
package struct SessionHandoffAttributionResolver: Sendable {
    private struct MutableAttribution {
        var handoffIDs: [HandoffID] = []
        var seenHandoffIDs: Set<HandoffID> = []
        var authorRoleSlugs: [String] = []
        var seenRoles: Set<String> = []
        var latestStatus: HandoffOutcomeStatus?
        var latestHeadline: String?
    }

    package init() {}

    /// Сопоставляет канонизированные пути с `modifiedRelativePaths` и `exactAnchors` в хронологическом порядке `#H-N`.
    package func resolve(
        relativePaths: [String],
        envelopes: [HandoffEnvelope]
    ) -> [String: DiffFileAttribution] {
        let targetPaths = ContextSteeringScope.canonicalUniquePaths(from: relativePaths)
        guard !targetPaths.isEmpty, !envelopes.isEmpty else {
            return [:]
        }

        let orderedEnvelopes = envelopes.sorted { lhs, rhs in
            if lhs.id.sequenceNumber != rhs.id.sequenceNumber {
                return lhs.id.sequenceNumber < rhs.id.sequenceNumber
            }
            return lhs.createdAt < rhs.createdAt
        }

        var accumulators: [String: MutableAttribution] = [:]
        for envelope in orderedEnvelopes {
            let touchedPaths = canonicalTouchedPaths(in: envelope)
            guard !touchedPaths.isEmpty else { continue }
            for path in targetPaths where touchedPaths.contains(path) {
                var state = accumulators[path] ?? MutableAttribution()
                appendEnvelope(envelope, into: &state)
                accumulators[path] = state
            }
        }

        return accumulators.mapValues { state in
            DiffFileAttribution(
                handoffIDs: state.handoffIDs,
                authorRoleSlugs: state.authorRoleSlugs,
                latestStatus: state.latestStatus,
                latestHeadline: state.latestHeadline
            )
        }
    }

    private func canonicalTouchedPaths(in envelope: HandoffEnvelope) -> Set<String> {
        var touched: Set<String> = []
        let rawPaths = envelope.modifiedRelativePaths + envelope.exactAnchors.map(\.relativePath)
        for rawPath in rawPaths {
            let canonical = ContextSteeringScope.canonicalRelativePath(rawPath)
            if !canonical.isEmpty {
                touched.insert(canonical)
            }
        }
        return touched
    }

    private func appendEnvelope(_ envelope: HandoffEnvelope, into state: inout MutableAttribution) {
        if state.seenHandoffIDs.insert(envelope.id).inserted {
            state.handoffIDs.append(envelope.id)
        }
        let trimmedRole = envelope.authorRoleSlug.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedRole.isEmpty, state.seenRoles.insert(trimmedRole).inserted {
            state.authorRoleSlugs.append(trimmedRole)
        }
        state.latestStatus = envelope.status
        state.latestHeadline = envelope.headline
    }
}
