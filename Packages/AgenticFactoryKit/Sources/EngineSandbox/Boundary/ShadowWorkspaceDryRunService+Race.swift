// ABOUTME: EngineSandbox/Boundary/ShadowWorkspaceDryRunService+Race.swift
// ROLE: Выделение изолированных APFS CoW-клонов для спекулятивной гонки, расчёт SHA-256 дельт и безопасная очистка директорий.
// BOUNDARIES: nonisolated, SE-0458; запрещены мутация живого воркспейса, создание .mcp-coop/ в проекте и дублирование clonefile.
// CONTEXT: Расширяет ShadowWorkspaceDryRunService примитивами жизненного цикла кандидатов гонки для SpeculativeRaceOrchestrator.

package import Domain
package import Foundation

/// Дескриптор активного APFS CoW-клона одного кандидата спекулятивной гонки с базовым снимком SHA-256.
package struct ShadowRaceCloneLease: Sendable, Equatable {
    package let candidateID: UUID
    package let shadowRootURL: URL
    package let beforeDigests: [String: String]

    package init(
        candidateID: UUID,
        shadowRootURL: URL,
        beforeDigests: [String: String]
    ) {
        self.candidateID = candidateID
        self.shadowRootURL = shadowRootURL
        self.beforeDigests = beforeDigests
    }
}

package extension ShadowWorkspaceDryRunService {
    /// Создаёт изолированный APFS CoW-клон в `~/.mcp-coop/sandbox/shadow/<raceID>/<candidateID>` (`0o700`) и снимает
    /// базовые SHA-256 дайджесты.
    func createRaceClone(
        raceID: UUID,
        candidateID: UUID,
        from liveWorkspaceRootURL: URL
    ) throws(SandboxExecutionError) -> ShadowRaceCloneLease {
        let canonicalLiveRoot = liveWorkspaceRootURL.resolvingSymlinksInPath().standardizedFileURL
        let raceDirectoryURL = shadowWorkspacesRootURL
            .appendingPathComponent(raceID.uuidString, isDirectory: true)
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: shadowWorkspacesRootURL)
            try SandboxTokens.ensureOwnerOnlyDirectory(at: raceDirectoryURL)
        } catch {
            throw .snapshotCreationFailed(reason: error.localizedDescription)
        }

        let rawShadowURL = raceDirectoryURL.appendingPathComponent(candidateID.uuidString, isDirectory: true)
        try createShadowClone(from: canonicalLiveRoot, to: rawShadowURL)
        let shadowRootURL = rawShadowURL.resolvingSymlinksInPath().standardizedFileURL

        do {
            let beforeDigests = try Self.captureFileDigests(in: shadowRootURL)
            return ShadowRaceCloneLease(
                candidateID: candidateID,
                shadowRootURL: shadowRootURL,
                beforeDigests: beforeDigests
            )
        } catch {
            try? FileManager.default.removeItem(at: shadowRootURL)
            Self.pruneEmptyParentDirectories(
                from: raceDirectoryURL,
                stoppingAt: shadowWorkspacesRootURL.resolvingSymlinksInPath().standardizedFileURL
            )
            throw error
        }
    }

    /// Сверяет состояние клона после выполнения с базовым снимком и строит `ShadowExecutionDelta` с проверкой
    /// защищённых путей.
    func buildRaceDelta(
        lease: ShadowRaceCloneLease,
        sessionID: UUID,
        commandLine: String,
        executedTier: SandboxTier
    ) throws(SandboxExecutionError) -> ShadowExecutionDelta {
        let canonicalShadowRoot = lease.shadowRootURL.resolvingSymlinksInPath().standardizedFileURL
        let afterDigests = try Self.captureFileDigests(in: canonicalShadowRoot)
        let (created, modified, deleted) = Self.diffDigests(before: lease.beforeDigests, after: afterDigests)

        for changedPath in created + modified + deleted
            where ProtectedPathPolicy.isWriteProtected(relativePath: changedPath) {
            throw PathBoundaryError.protectedPathMutationAttempt(relativePath: changedPath)
        }

        return ShadowExecutionDelta(
            id: lease.candidateID,
            sessionID: sessionID,
            commandLine: commandLine,
            executedTier: executedTier,
            shadowRootPath: canonicalShadowRoot.path,
            createdRelativePaths: created,
            modifiedRelativePaths: modified,
            deletedRelativePaths: deleted,
            forceManualReview: true
        )
    }

    /// Безопасно удаляет директорию клона внутри `shadowWorkspacesRootURL` и пустой родительский каталог `<raceID>`.
    func discardShadowDirectory(at directoryURL: URL) {
        let fileManager = FileManager.default
        let canonicalRoot = shadowWorkspacesRootURL.resolvingSymlinksInPath().standardizedFileURL
        let canonicalTarget = directoryURL.resolvingSymlinksInPath().standardizedFileURL
        guard canonicalTarget.path != canonicalRoot.path,
              SandboxTokens.isSubpath(canonicalTarget.path, withinRoot: canonicalRoot.path) else {
            return
        }
        if fileManager.fileExists(atPath: canonicalTarget.path) {
            try? fileManager.removeItem(at: canonicalTarget)
        }
        Self.pruneEmptyParentDirectories(
            from: canonicalTarget.deletingLastPathComponent(),
            stoppingAt: canonicalRoot
        )
    }
}
