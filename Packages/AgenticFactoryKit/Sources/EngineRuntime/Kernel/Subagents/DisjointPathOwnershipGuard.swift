// ABOUTME: EngineRuntime/Kernel/Subagents/DisjointPathOwnershipGuard.swift
// ROLE: Каноническая проверка непересечения путей записи параллельных агентов, контроль границ записи и изоляция APFS CoW / git worktree.
// BOUNDARIES: Nonisolated Sendable-класс на базе MutexBox; запрещены удержание блокировки поверх await, зависимости от SwiftUI и @MainActor.
// CONTEXT: Защищает воркспейс от файловых коллизий до старта дочерних агентов, режет запись вне allowedRelativePaths и питает ParallelAuthorBuildGate.

package import Domain
package import EngineSandbox
package import Foundation
import CommonFoundation

/// Конфликт пересекающихся или вложенных канонических путей записи между параллельными пишущими агентами.
package struct DisjointPathConflict: Sendable, Equatable {
    package let requestingAgentID: AgentInstanceID
    package let conflictingAgentID: AgentInstanceID
    package let requestedPath: String
    package let conflictingPath: String

    package init(
        requestingAgentID: AgentInstanceID,
        conflictingAgentID: AgentInstanceID,
        requestedPath: String,
        conflictingPath: String
    ) {
        self.requestingAgentID = requestingAgentID
        self.conflictingAgentID = conflictingAgentID
        self.requestedPath = requestedPath
        self.conflictingPath = conflictingPath
    }
}

/// Типизированные ошибки резервирования файловой области пишущего агента.
package enum DisjointPathGuardError: Error, LocalizedError, Sendable, Equatable {
    case invalidWriteScopePath(rawPath: String, detail: String)
    case overlappingWritePaths(DisjointPathConflict)
    case isolatedSnapshotCreationFailed(reason: String)

    private enum ErrorTokens {
        static let rootScopeLabel = "<workspace_root>"
        static let invalidPathPrefix = "[DISJOINT_PATH_GUARD]: Invalid or protected allowed_paths entry '"
        static let invalidPathInfix = "': "
        static let conflictPrefix = "[DISJOINT_PATH_CONFLICT]: Cannot launch write-capable agent '"
        static let conflictRequestedInfix = "' with path scope '"
        static let conflictActiveInfix = "' because concurrent write agent '"
        static let conflictOwnsInfix = "' already owns overlapping path '"
        static let conflictGuidanceSuffix =
            "'. Assign strictly disjoint allowed_paths or set workspace_mode to 'isolated_cow'."
        static let snapshotFailedPrefix = "[ISOLATED_COW_FAILED]: Failed to provision isolated workspace snapshot: "
    }

    package var errorDescription: String? {
        switch self {
        case let .invalidWriteScopePath(rawPath, detail):
            return "\(ErrorTokens.invalidPathPrefix)\(rawPath)\(ErrorTokens.invalidPathInfix)\(detail)"
        case let .overlappingWritePaths(conflict):
            let reqLabel = conflict.requestedPath.isEmpty ? ErrorTokens.rootScopeLabel : conflict.requestedPath
            let activeLabel = conflict.conflictingPath.isEmpty ? ErrorTokens.rootScopeLabel : conflict.conflictingPath
            return "\(ErrorTokens.conflictPrefix)\(conflict.requestingAgentID.rawValue)"
                + "\(ErrorTokens.conflictRequestedInfix)\(reqLabel)"
                + "\(ErrorTokens.conflictActiveInfix)\(conflict.conflictingAgentID.rawValue)"
                + "\(ErrorTokens.conflictOwnsInfix)\(activeLabel)\(ErrorTokens.conflictGuidanceSuffix)"
        case let .isolatedSnapshotCreationFailed(reason):
            return "\(ErrorTokens.snapshotFailedPrefix)\(reason)"
        }
    }
}

/// Запрос резервирования файловой области перед запуском экземпляра агента.
package struct DisjointPathReservationRequest: Sendable {
    package let sessionID: UUID
    package let agentID: AgentInstanceID
    package let isWriteCapable: Bool
    package let workspaceMode: AgentWorkspaceIsolationMode
    package let allowedRelativePaths: [String]
    package let baseAuthority: WorkspaceAuthority

    package init(
        sessionID: UUID,
        agentID: AgentInstanceID,
        isWriteCapable: Bool,
        workspaceMode: AgentWorkspaceIsolationMode = .sharedDisjointPaths,
        allowedRelativePaths: [String] = [],
        baseAuthority: WorkspaceAuthority
    ) {
        self.sessionID = sessionID
        self.agentID = agentID
        self.isWriteCapable = isWriteCapable
        self.workspaceMode = workspaceMode
        self.allowedRelativePaths = allowedRelativePaths
        self.baseAuthority = baseAuthority
    }
}

/// Результат успешного резервирования файловой области для экземпляра агента.
package struct DisjointPathReservation: Sendable, Equatable {
    package let effectiveAuthority: WorkspaceAuthority
    package let canonicalAllowedRelativePaths: [String]
    package let isolatedSnapshot: IsolatedWorkspaceSnapshot?

    package init(
        effectiveAuthority: WorkspaceAuthority,
        canonicalAllowedRelativePaths: [String],
        isolatedSnapshot: IsolatedWorkspaceSnapshot? = nil
    ) {
        self.effectiveAuthority = effectiveAuthority
        self.canonicalAllowedRelativePaths = canonicalAllowedRelativePaths
        self.isolatedSnapshot = isolatedSnapshot
    }
}

/// Потокобезопасный страж непересекающихся путей записи (`DisjointPathOwnershipGuard`) и маршрутизатор `.isolatedCoW`.
package final class DisjointPathOwnershipGuard: Sendable {
    private enum Tokens {
        static let rootRelativePath = ""
        static let dotDirectory = "."
        static let scopeViolationPrefix = "[DISJOINT_PATH_SCOPE_VIOLATION]: Agent '"
        static let scopeViolationTargetInfix = "' attempted to modify '"
        static let scopeViolationAllowedInfix = "', which lies outside its allowed_paths scope ["
        static let scopeViolationSuffix = "]."
    }

    private struct ActiveWriteClaim: Sendable {
        let workspaceMode: AgentWorkspaceIsolationMode
        let canonicalPaths: [String]
        let enforcesScopedPaths: Bool
        let isolatedSnapshot: IsolatedWorkspaceSnapshot?
    }

    private let activeClaimsBySession = MutexBox<[UUID: [AgentInstanceID: ActiveWriteClaim]]>([:])
    private let boundaryValidator: PathCanonicalizer
    private let snapshotService: WorkspaceSnapshotService

    package init(
        boundaryValidator: PathCanonicalizer = PathCanonicalizer(),
        snapshotService: WorkspaceSnapshotService = WorkspaceSnapshotService()
    ) {
        self.boundaryValidator = boundaryValidator
        self.snapshotService = snapshotService
    }

    /// Количество активных параллельных пишущих агентов в указанной сессии (для `ParallelAuthorBuildGate`).
    package func activeWriteAgentCount(in sessionID: UUID) -> Int {
        activeClaimsBySession.read { map in
            map[sessionID]?.count ?? 0
        }
    }

    /// Проверяет, пересекаются ли два канонических относительных пути (совпадение, корень или вложенность
    /// родитель/потомок).
    package static func pathsOverlap(_ lhsRaw: String, _ rhsRaw: String) -> Bool {
        let lhs = normalizeCleanRelativePath(lhsRaw)
        let rhs = normalizeCleanRelativePath(rhsRaw)
        if lhs == rhs {
            return true
        }
        if lhs.isEmpty || rhs.isEmpty {
            return true
        }
        let separator = SandboxTokens.pathSeparator
        return lhs.hasPrefix(rhs + separator) || rhs.hasPrefix(lhs + separator)
    }

    /// Канонизирует `allowedRelativePaths` внутри `authority` через `PathCanonicalizer` с проверкой симлинков и
    /// защищённых путей.
    package func canonicalizeWritePaths(
        _ rawPaths: [String],
        authority: WorkspaceAuthority
    ) throws(DisjointPathGuardError) -> [String] {
        let canonicalRoot = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        guard !rawPaths.isEmpty else {
            return [Tokens.rootRelativePath]
        }

        var seen = Set<String>()
        var canonicalized: [String] = []
        for rawItem in rawPaths {
            let trimmed = rawItem.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if trimmed == Tokens.dotDirectory {
                if seen.insert(Tokens.rootRelativePath).inserted {
                    canonicalized.append(Tokens.rootRelativePath)
                }
                continue
            }
            let candidateURL: URL = if trimmed.hasPrefix(SandboxTokens.pathSeparator) {
                URL(fileURLWithPath: trimmed)
            } else {
                canonicalRoot.appendingPathComponent(trimmed)
            }
            do {
                let validatedURL = try boundaryValidator.validatePath(
                    candidateURL,
                    intent: .write,
                    authority: authority
                )
                let relPath = Self.normalizeCleanRelativePath(
                    PathCanonicalizer.relativePath(
                        fromRootPath: canonicalRoot.path,
                        toTargetPath: validatedURL.path
                    )
                )
                if seen.insert(relPath).inserted {
                    canonicalized.append(relPath)
                }
            } catch {
                throw .invalidWriteScopePath(rawPath: rawItem, detail: error.localizedDescription)
            }
        }
        return canonicalized.isEmpty ? [Tokens.rootRelativePath] : canonicalized
    }

    /// Атомарно проверяет непересечение путей записи и резервирует общий воркспейс либо создаёт `.isolatedCoW` снапшот.
    package func reserveWorkspace(
        _ request: DisjointPathReservationRequest
    ) async throws(DisjointPathGuardError) -> DisjointPathReservation {
        guard request.isWriteCapable else {
            let readOnlyAuthority = WorkspaceAuthority(
                sessionID: request.baseAuthority.sessionID,
                mode: request.baseAuthority.mode,
                rootDirectoryURL: request.baseAuthority.rootDirectoryURL,
                capabilities: request.baseAuthority.capabilities.subtracting(.writeWorkspace),
                checkoutContext: request.baseAuthority.checkoutContext,
                isWorkspaceTrusted: request.baseAuthority.isWorkspaceTrusted
            )
            let cleanedReadPaths = request.allowedRelativePaths
                .map { Self.normalizeCleanRelativePath($0) }
                .filter { !$0.isEmpty }
            return DisjointPathReservation(
                effectiveAuthority: readOnlyAuthority,
                canonicalAllowedRelativePaths: cleanedReadPaths
            )
        }

        switch request.workspaceMode {
        case .sharedDisjointPaths:
            return try reserveSharedDisjointWorkspace(request)
        case .isolatedCoW:
            return try await reserveIsolatedCoWWorkspace(request)
        }
    }

    /// Проверяет на границе `AgentToolDispatcher`, входит ли модифицируемый файл в зарезервированные `allowed_paths`
    /// агента (`nil` = разрешено).
    package func validateWriteToolTarget(
        rawPath: String,
        context: AgentToolExecutionContext
    ) -> String? {
        let claimSnapshot: [String]? = activeClaimsBySession.read { map in
            guard let claim = map[context.sessionID]?[context.actorTag],
                  claim.enforcesScopedPaths else {
                return nil
            }
            return claim.canonicalPaths
        }
        guard let allowedPaths = claimSnapshot, let resolved = try? AgentToolArgumentDecoder.resolveValidatedURL(
            rawPath: rawPath,
            intent: .write,
            context: context,
            boundaryValidator: boundaryValidator
        ) else {
            return nil
        }
        let targetRel = Self.normalizeCleanRelativePath(resolved.relativeWorkspacePath ?? rawPath)
        let isInsideScope = allowedPaths.contains { allowed in
            if allowed.isEmpty {
                return true
            }
            return targetRel == allowed || targetRel.hasPrefix(allowed + SandboxTokens.pathSeparator)
        }
        guard !isInsideScope else {
            return nil
        }
        let formattedAllowed = allowedPaths.joined(separator: HarnessTokens.commaSeparator)
        return "\(Tokens.scopeViolationPrefix)\(context.actorTag.rawValue)"
            + "\(Tokens.scopeViolationTargetInfix)\(targetRel)"
            + "\(Tokens.scopeViolationAllowedInfix)\(formattedAllowed)\(Tokens.scopeViolationSuffix)"
    }

    /// Освобождает резервацию путей записи агента по завершении или отмене его хода.
    package func releaseClaim(
        sessionID: UUID,
        agentID: AgentInstanceID,
        removeIsolatedSnapshot: Bool = false
    ) async {
        let snapshotToRemove: IsolatedWorkspaceSnapshot? = activeClaimsBySession.withLock { map in
            guard var sessionMap = map[sessionID] else { return nil }
            let removed = sessionMap.removeValue(forKey: agentID)
            if sessionMap.isEmpty {
                map.removeValue(forKey: sessionID)
            } else {
                map[sessionID] = sessionMap
            }
            return removeIsolatedSnapshot ? removed?.isolatedSnapshot : nil
        }
        if let snapshotToRemove {
            try? await snapshotService.removeSnapshot(snapshotToRemove)
        }
    }

    /// Полностью очищает все резервации путей и изолированные снапшоты сессии.
    package func releaseAllClaims(
        in sessionID: UUID,
        removeIsolatedSnapshots: Bool = true
    ) async {
        let snapshotsToRemove: [IsolatedWorkspaceSnapshot] = activeClaimsBySession.withLock { map in
            guard let removedMap = map.removeValue(forKey: sessionID), removeIsolatedSnapshots else { return [] }
            return removedMap.values.compactMap(\.isolatedSnapshot)
        }
        for snapshot in snapshotsToRemove {
            try? await snapshotService.removeSnapshot(snapshot)
        }
    }

    // MARK: - Приватные помощники резервирования Shared Disjoint и Isolated CoW

    private func reserveSharedDisjointWorkspace(
        _ request: DisjointPathReservationRequest
    ) throws(DisjointPathGuardError) -> DisjointPathReservation {
        let canonicalPaths = try canonicalizeWritePaths(
            request.allowedRelativePaths,
            authority: request.baseAuthority
        )
        let enforcesScoped = !request.allowedRelativePaths.isEmpty && !canonicalPaths.contains(Tokens.rootRelativePath)

        let conflict: DisjointPathConflict? = activeClaimsBySession.withLock { map in
            var sessionClaims = map[request.sessionID] ?? [:]
            for (otherAgentID, otherClaim) in sessionClaims
                where otherAgentID != request.agentID && otherClaim.workspaceMode == .sharedDisjointPaths {
                for candidate in canonicalPaths {
                    for existing in otherClaim.canonicalPaths where Self.pathsOverlap(candidate, existing) {
                        return DisjointPathConflict(
                            requestingAgentID: request.agentID,
                            conflictingAgentID: otherAgentID,
                            requestedPath: candidate,
                            conflictingPath: existing
                        )
                    }
                }
            }
            sessionClaims[request.agentID] = ActiveWriteClaim(
                workspaceMode: .sharedDisjointPaths,
                canonicalPaths: canonicalPaths,
                enforcesScopedPaths: enforcesScoped,
                isolatedSnapshot: nil
            )
            map[request.sessionID] = sessionClaims
            return nil
        }

        if let conflict {
            throw .overlappingWritePaths(conflict)
        }
        return DisjointPathReservation(
            effectiveAuthority: request.baseAuthority,
            canonicalAllowedRelativePaths: canonicalPaths.filter { !$0.isEmpty }
        )
    }

    private func reserveIsolatedCoWWorkspace(
        _ request: DisjointPathReservationRequest
    ) async throws(DisjointPathGuardError) -> DisjointPathReservation {
        let sourceAuthority: WorkspaceAuthority = if request.baseAuthority.capabilities.contains(.createWorktree) ||
            !request.baseAuthority.capabilities.contains(.writeWorkspace) {
            request.baseAuthority
        } else {
            WorkspaceAuthority(
                sessionID: request.baseAuthority.sessionID,
                mode: request.baseAuthority.mode,
                rootDirectoryURL: request.baseAuthority.rootDirectoryURL,
                capabilities: request.baseAuthority.capabilities.union(.createWorktree),
                checkoutContext: request.baseAuthority.checkoutContext,
                isWorkspaceTrusted: request.baseAuthority.isWorkspaceTrusted
            )
        }

        let snapshot: IsolatedWorkspaceSnapshot
        do {
            snapshot = try await snapshotService.createSnapshot(
                for: request.agentID,
                authority: sourceAuthority
            )
        } catch {
            throw .isolatedSnapshotCreationFailed(reason: error.localizedDescription)
        }

        let isolatedAuthority = Self.makeIsolatedAuthority(
            baseAuthority: request.baseAuthority,
            snapshot: snapshot
        )

        let canonicalPaths: [String]
        do {
            canonicalPaths = try canonicalizeWritePaths(
                request.allowedRelativePaths,
                authority: isolatedAuthority
            )
        } catch {
            try? await snapshotService.removeSnapshot(snapshot)
            throw error
        }

        let enforcesScoped = !request.allowedRelativePaths.isEmpty && !canonicalPaths.contains(Tokens.rootRelativePath)
        activeClaimsBySession.withLock { map in
            var sessionClaims = map[request.sessionID] ?? [:]
            sessionClaims[request.agentID] = ActiveWriteClaim(
                workspaceMode: .isolatedCoW,
                canonicalPaths: canonicalPaths,
                enforcesScopedPaths: enforcesScoped,
                isolatedSnapshot: snapshot
            )
            map[request.sessionID] = sessionClaims
        }

        return DisjointPathReservation(
            effectiveAuthority: isolatedAuthority,
            canonicalAllowedRelativePaths: canonicalPaths.filter { !$0.isEmpty },
            isolatedSnapshot: snapshot
        )
    }

    private static func makeIsolatedAuthority(
        baseAuthority: WorkspaceAuthority,
        snapshot: IsolatedWorkspaceSnapshot
    ) -> WorkspaceAuthority {
        let projectRootPath = baseAuthority.projectRootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let isolatedCheckout = WorkspaceCheckoutContext(
            projectRootDirectoryPath: projectRootPath,
            baseBranchName: baseAuthority.checkoutContext?.baseBranchName,
            isGitRepository: snapshot.mechanism == .gitWorktree,
            isolationMode: .isolatedSnapshot,
            isolatedDirectoryPath: snapshot.snapshotDirectoryPath
        )
        return WorkspaceAuthority(
            sessionID: baseAuthority.sessionID,
            mode: baseAuthority.mode,
            rootDirectoryURL: snapshot.snapshotDirectoryURL,
            capabilities: baseAuthority.capabilities,
            checkoutContext: isolatedCheckout,
            isWorkspaceTrusted: baseAuthority.isWorkspaceTrusted
        )
    }

    private static func normalizeCleanRelativePath(_ rawPath: String) -> String {
        var cleaned = CheckoutUndoService.normalizeCheckpointRelativePath(rawPath, rootURL: nil)
        while cleaned.hasSuffix(SandboxTokens.pathSeparator) {
            cleaned = String(cleaned.dropLast(SandboxTokens.pathSeparator.count))
        }
        if cleaned == Tokens.dotDirectory {
            return Tokens.rootRelativePath
        }
        return cleaned
    }
}
