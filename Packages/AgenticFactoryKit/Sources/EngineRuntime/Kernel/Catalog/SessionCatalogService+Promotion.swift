// ABOUTME: EngineRuntime/Kernel/Catalog/SessionCatalogService+Promotion.swift
// ROLE: Управление паспортами проектов, создание Scratch и проектных сессий и промоушен Scratch -> Project.
// BOUNDARIES: Nonisolated-расширение SessionCatalogService; запрещены SwiftUI/AppStrings (дефолтный заголовок берётся через RuntimeDiagnosticCode).
// CONTEXT: Взаимодействует с ProjectConfigStore, JSONLSessionEventStore и AgentKernel при создании и переводе сессий в проекты.

package import Domain
package import Foundation
import EngineSandbox

package extension SessionCatalogService {
    /// Обогащает паспорт проектной рабочей области актуальными метаданными Git-ветки и проверки живого `worktree`.
    func enrichAuthorityWithCheckoutMetadata(_ authority: WorkspaceAuthority) -> WorkspaceAuthority {
        guard !authority.mode.isScratch else {
            return authority
        }
        var updatedAuthority = authority
        let projectRootURL = authority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let metadata = snapshotService.detectCheckoutMetadata(for: projectRootURL)

        let existingContext = authority.checkoutContext
        var isolationMode = existingContext?.isolationMode ?? .directCheckout
        var isolatedDirectoryPath = existingContext?.isolatedDirectoryPath

        if isolationMode == .isolatedSnapshot {
            if let candidateIsolatedPath = isolatedDirectoryPath,
               FileManager.default.fileExists(atPath: candidateIsolatedPath) {
                updatedAuthority.rootDirectoryPath = candidateIsolatedPath
            } else {
                isolationMode = .directCheckout
                isolatedDirectoryPath = nil
                updatedAuthority.rootDirectoryPath = projectRootURL.path
            }
        } else {
            isolatedDirectoryPath = nil
            updatedAuthority.rootDirectoryPath = projectRootURL.path
        }

        updatedAuthority.checkoutContext = WorkspaceCheckoutContext(
            projectRootDirectoryPath: projectRootURL.path,
            baseBranchName: metadata.branchName ?? existingContext?.baseBranchName,
            isGitRepository: metadata.isGitRepository,
            isolationMode: isolationMode,
            isolatedDirectoryPath: isolatedDirectoryPath
        )
        return updatedAuthority
    }

    // MARK: - Каталог подключённых проектов

    /// Загружает все зарегистрированные паспорта проектов, отсортированные по `updatedAt` (новые сверху).
    func loadAllProjects() throws -> [ProjectResourceConfig] {
        try projectConfigStore.loadAllProjectConfigs()
    }

    /// Регистрирует новую папку проекта (`isTrusted = false`) или обновляет `updatedAt` существующего паспорта с
    /// сохранением доверия.
    @discardableResult
    func registerOrUpdateProject(
        at directoryURL: URL,
        preferredID: UUID? = nil,
        capabilities: WorkspaceCapability = .defaultProjectCapabilities
    ) throws -> ProjectResourceConfig {
        let canonicalURL = directoryURL.resolvingSymlinksInPath().standardizedFileURL
        if var existing = try projectConfigStore.findProjectConfig(matchingRootPath: canonicalURL.path) {
            existing.updatedAt = Date()
            try projectConfigStore.saveProjectConfig(existing)
            return existing
        }
        let created = ProjectResourceConfig(
            id: preferredID ?? UUID(),
            rootDirectoryURL: canonicalURL,
            capabilities: capabilities,
            isTrusted: false
        )
        try projectConfigStore.saveProjectConfig(created)
        return created
    }

    /// Обновляет статус доверия репозиторию (`isTrusted`) и метку `updatedAt` паспорта проекта.
    @discardableResult
    func setProjectTrust(
        projectID: UUID,
        isTrusted: Bool
    ) throws -> ProjectResourceConfig? {
        guard var existing = try projectConfigStore.loadProjectConfig(id: projectID) else {
            return nil
        }
        existing.isTrusted = isTrusted
        existing.updatedAt = Date()
        try projectConfigStore.saveProjectConfig(existing)
        return existing
    }

    /// Добавляет нормализованный исходящий домен в белый список паспорта проекта.
    @discardableResult
    func addAllowedNetworkDomain(
        _ domain: String,
        projectID: UUID
    ) throws -> ProjectResourceConfig? {
        let normalized = LocalPermissionTokens.normalizeDomain(domain)
        guard !normalized.isEmpty,
              var existing = try projectConfigStore.loadProjectConfig(id: projectID) else {
            return try projectConfigStore.loadProjectConfig(id: projectID)
        }
        if !existing.allowedNetworkDomains.contains(normalized) {
            existing.allowedNetworkDomains = LocalPermissionTokens.normalizeDomainList(
                existing.allowedNetworkDomains + [normalized]
            )
            existing.updatedAt = Date()
            try projectConfigStore.saveProjectConfig(existing)
        }
        return existing
    }

    /// Удаляет домен из белого списка паспорта проекта.
    @discardableResult
    func removeAllowedNetworkDomain(
        _ domain: String,
        projectID: UUID
    ) throws -> ProjectResourceConfig? {
        let normalized = LocalPermissionTokens.normalizeDomain(domain)
        guard !normalized.isEmpty,
              var existing = try projectConfigStore.loadProjectConfig(id: projectID) else {
            return try projectConfigStore.loadProjectConfig(id: projectID)
        }
        let filtered = existing.allowedNetworkDomains.filter { $0 != normalized }
        if filtered != existing.allowedNetworkDomains {
            existing.allowedNetworkDomains = filtered
            existing.updatedAt = Date()
            try projectConfigStore.saveProjectConfig(existing)
        }
        return existing
    }

    /// Удаляет паспорт проекта `<id>.json` без удаления пользовательских файлов на диске.
    func deleteProjectConfig(id: UUID) throws {
        try projectConfigStore.deleteProjectConfig(id: id)
    }

    // MARK: - Жизненный цикл сессий и промоушен Scratch -> Project

    /// Создаёт изолированную `Scratch`-сессию с каноническим техническим заголовком по умолчанию и сохраняет её
    /// манифест.
    @concurrent
    @discardableResult
    func createScratchSession(
        sessionID: UUID = UUID(),
        title: String? = nil
    ) async throws -> AgentSessionManifest {
        let authority = try scratchProvider.provisionScratchWorkspace(sessionID: sessionID)
        let resolvedTitle = title?.trimmedNonEmpty
            ?? RuntimeDiagnosticCode.defaultUntitledSessionTitle.defaultTechnicalMessage
        let manifest = AgentSessionManifest(
            sessionID: authority.sessionID,
            title: resolvedTitle,
            authority: authority,
            isCustomTitle: title?.trimmedNonEmpty != nil
        )
        try await sessionStore.saveManifest(manifest)
        return manifest
    }

    /// Создаёт новую сессию в рамках зарегистрированного проекта с обогащением Git-метаданных и сохранением манифеста.
    @concurrent
    @discardableResult
    func createProjectSession(
        for project: ProjectResourceConfig,
        sessionID: UUID = UUID(),
        title: String? = nil
    ) async throws -> AgentSessionManifest {
        let projectRootURL = URL(fileURLWithPath: project.rootDirectoryPath, isDirectory: true)
        let baseAuthority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRootURL.path),
            rootDirectoryURL: projectRootURL,
            capabilities: project.capabilities,
            isWorkspaceTrusted: project.isTrusted
        )
        let enrichedAuthority = enrichAuthorityWithCheckoutMetadata(baseAuthority)
        let resolvedTitle = title?.trimmedNonEmpty
            ?? RuntimeDiagnosticCode.defaultUntitledSessionTitle.defaultTechnicalMessage
        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: resolvedTitle,
            authority: enrichedAuthority,
            projectID: project.id,
            isCustomTitle: title?.trimmedNonEmpty != nil
        )
        try await sessionStore.saveManifest(manifest)
        return manifest
    }

    /// Атомарно обновляет метаданные сессии в `manifest.json`.
    @concurrent
    @discardableResult
    func updateSessionManifest(
        sessionID: UUID,
        mutate: @Sendable (inout AgentSessionManifest) -> Void
    ) async throws -> AgentSessionManifest? {
        guard var manifest = try await sessionStore.loadManifest(sessionID: sessionID) else {
            return nil
        }
        mutate(&manifest)
        try await sessionStore.saveManifest(manifest)
        return manifest
    }

    /// Удаляет сессию, её эфемерную `Scratch`-папку и изолированные worktree
    /// `~/.mcp-coop/sandbox/worktrees/<sessionID>-*`,
    /// гарантированно сохраняя любую проектную директорию пользователя.
    @concurrent
    func deleteSessionFromDisk(sessionID: UUID) async throws {
        let manifest = try await sessionStore.loadManifest(sessionID: sessionID)
        let fileManager = FileManager.default
        if let manifest,
           manifest.authority.mode.isScratch,
           fileManager.fileExists(atPath: manifest.authority.rootDirectoryURL.path) {
            try? fileManager.removeItem(at: manifest.authority.rootDirectoryURL)
        }
        await cleanupSessionWorktrees(sessionID: sessionID, manifest: manifest, fileManager: fileManager)
        try await sessionStore.deleteSession(sessionID: sessionID)
    }

    private func cleanupSessionWorktrees(
        sessionID: UUID,
        manifest: AgentSessionManifest?,
        fileManager: FileManager
    ) async {
        let prefix = "\(sessionID.uuidString)\(SandboxTokens.snapshotNameSeparator)"
        var candidateURLs: [URL] = []
        if let isolatedPath = manifest?.authority.checkoutContext?.isolatedDirectoryPath {
            candidateURLs.append(URL(fileURLWithPath: isolatedPath, isDirectory: true))
        }
        if let worktreesRoot = snapshotService.configuredWorktreesRootURL,
           let entries = try? fileManager.contentsOfDirectory(
               at: worktreesRoot,
               includingPropertiesForKeys: nil,
               options: [.skipsHiddenFiles]
           ) {
            for entry in entries where entry.lastPathComponent.hasPrefix(prefix) {
                if !candidateURLs.contains(where: { $0.standardizedFileURL.path == entry.standardizedFileURL.path }) {
                    candidateURLs.append(entry)
                }
            }
        }
        let projectRootURL = manifest.flatMap {
            $0.authority.mode.isScratch ? nil : $0.authority.projectRootDirectoryURL
        }
        let mechanism: IsolatedWorkspaceSnapshot.Mechanism =
            (manifest?.authority.checkoutContext?.isGitRepository == true) ? .gitWorktree : .apfsCopyOnWrite
        for url in candidateURLs where fileManager.fileExists(atPath: url.path) {
            let snapshot = IsolatedWorkspaceSnapshot(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                snapshotDirectoryURL: url,
                mechanism: mechanism,
                sourceProjectRootURL: projectRootURL
            )
            try? await snapshotService.removeSnapshot(snapshot)
        }
    }

    /// Промоутирует фоновую `Scratch`-сессию в выбранный проект с переносом файлов и обогащением `Checkout`-метаданных.
    @concurrent
    @discardableResult
    func promoteStoredSessionToProject(
        sessionID: UUID,
        targetProject: ProjectResourceConfig
    ) async throws -> AgentSessionManifest? {
        guard var manifest = try await sessionStore.loadManifest(sessionID: sessionID) else {
            return nil
        }
        let targetProjectURL = URL(fileURLWithPath: targetProject.rootDirectoryPath, isDirectory: true)
        if manifest.authority.mode.isScratch {
            let promotedAuthority = try scratchProvider.promoteScratchToProject(
                authority: manifest.authority,
                targetProjectURL: targetProjectURL,
                bookmarkData: nil
            )
            _ = scratchProvider.cleanupEmptyScratchDirectoryIfNeeded(for: manifest.authority)
            manifest.authority = enrichAuthorityWithCheckoutMetadata(promotedAuthority)
                .updatingWorkspaceTrust(targetProject.isTrusted)
        } else {
            manifest.authority = enrichAuthorityWithCheckoutMetadata(manifest.authority)
                .updatingWorkspaceTrust(targetProject.isTrusted)
        }
        manifest.projectID = targetProject.id
        manifest.updatedAt = Date()
        try await sessionStore.saveManifest(manifest)
        return manifest
    }

    /// Персистентно сохраняет выбранный пользователем вариант интерактивной карточки `/grill-me` в `JSONL`.
    @concurrent
    func updateSelectedGrillOption(
        sessionID: UUID,
        actorTag: AgentActorTag,
        messageID: UUID,
        selectedOptionID: String
    ) async throws {
        let events = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: actorTag)
        guard let matchingEvent = events.first(where: { $0.id == messageID }),
              case let .agentResponseEmitted(
                  responsePreview,
                  blobReference,
                  steps,
                  totalDurationMilliseconds,
                  hasFileChangesInTurn,
                  grillQuestion,
                  hasActionablePlan,
                  actorRoleTitle,
                  existingOutcome,
                  timelineSegments
              ) = matchingEvent.payload else {
            return
        }

        var updatedGrillQuestion = grillQuestion
        updatedGrillQuestion?.selectedOptionID = selectedOptionID
        let resolvedAnswer = grillQuestion?.options.first(where: { $0.id == selectedOptionID })?
            .title ?? selectedOptionID
        let updatedOutcome: ConversationInteractiveOutcome? = if let question = grillQuestion?.question {
            .grillSummary(rows: [ConversationGrillAnswerRow(question: question, selectedAnswer: resolvedAnswer)])
        } else {
            existingOutcome
        }

        let updatedPayload = AgentSessionEventPayload.agentResponseEmitted(
            responsePreview: responsePreview,
            blobReference: blobReference,
            steps: steps,
            totalDurationMilliseconds: totalDurationMilliseconds,
            hasFileChangesInTurn: hasFileChangesInTurn,
            grillQuestion: updatedGrillQuestion,
            hasActionablePlan: hasActionablePlan,
            actorRoleTitle: actorRoleTitle,
            interactiveOutcome: updatedOutcome,
            timelineSegments: timelineSegments
        )
        let updatedEvent = AgentSessionEvent(
            id: matchingEvent.id,
            sessionID: matchingEvent.sessionID,
            actorTag: matchingEvent.actorTag,
            timestamp: matchingEvent.timestamp,
            payload: updatedPayload
        )
        try await sessionStore.upsertEvent(updatedEvent)
    }

    /// Персистентно фиксирует компактный итог завершённого интерактива (`/grill-me`, `/learn`, `/plan`) в событии
    /// ответа агента.
    @concurrent
    func recordInteractiveOutcome(
        sessionID: UUID,
        actorTag: AgentActorTag,
        messageID: UUID,
        outcome: ConversationInteractiveOutcome
    ) async throws {
        let events = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: actorTag)
        guard let matchingEvent = events.first(where: { $0.id == messageID }),
              case let .agentResponseEmitted(
                  responsePreview,
                  blobReference,
                  steps,
                  totalDurationMilliseconds,
                  hasFileChangesInTurn,
                  grillQuestion,
                  hasActionablePlan,
                  actorRoleTitle,
                  _,
                  timelineSegments
              ) = matchingEvent.payload else {
            return
        }

        let updatedPayload = AgentSessionEventPayload.agentResponseEmitted(
            responsePreview: responsePreview,
            blobReference: blobReference,
            steps: steps,
            totalDurationMilliseconds: totalDurationMilliseconds,
            hasFileChangesInTurn: hasFileChangesInTurn,
            grillQuestion: grillQuestion,
            hasActionablePlan: hasActionablePlan,
            actorRoleTitle: actorRoleTitle,
            interactiveOutcome: outcome,
            timelineSegments: timelineSegments
        )
        let updatedEvent = AgentSessionEvent(
            id: matchingEvent.id,
            sessionID: matchingEvent.sessionID,
            actorTag: matchingEvent.actorTag,
            timestamp: matchingEvent.timestamp,
            payload: updatedPayload
        )
        try await sessionStore.upsertEvent(updatedEvent)
    }
}
