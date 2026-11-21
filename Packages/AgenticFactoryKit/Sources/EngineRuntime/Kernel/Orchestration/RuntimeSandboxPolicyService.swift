// ABOUTME: EngineRuntime/Kernel/Orchestration/RuntimeSandboxPolicyService.swift
// ROLE: Чистый nonisolated фасад политик песочницы, сетевого прокси, правил разрешений, Shadow CoW, Micro-VM, Browser и Git/Revert.
// BOUNDARIES: Запрещены @MainActor на типе, @Observable, SwiftUI и AppStrings; диагностика строго через RuntimeDiagnosticCode.
// CONTEXT: Модуль EngineRuntime (Kernel) пакета AgenticFactoryKit.

package import Domain
package import EngineSandbox
package import Foundation
import CommonFoundation

/// Область действия пользовательского локального правила разрешения (`session` или `project`).
package enum LocalPermissionRuleScope: String, Codable, Sendable, Equatable, Hashable {
    case session
    case project
}

/// Предмет локального правила разрешения: префикс shell-команды или сетевой домен.
package enum LocalPermissionRuleSubject: Codable, Sendable, Equatable, Hashable {
    case commandPrefix(String)
    case networkDomain(String)
}

/// Декларативное правило локальных разрешений для автоматического одобрения или блокировки без повторной эскалации.
package struct LocalPermissionRule: Codable, Sendable, Equatable, Hashable, Identifiable {
    package let id: UUID
    package let scope: LocalPermissionRuleScope
    package let projectID: UUID?
    package let subject: LocalPermissionRuleSubject
    package let resolution: AgentEscalationResolution
    package let createdAt: Date

    package init(
        id: UUID = UUID(),
        scope: LocalPermissionRuleScope,
        projectID: UUID? = nil,
        subject: LocalPermissionRuleSubject,
        resolution: AgentEscalationResolution,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.scope = scope
        self.projectID = projectID
        self.subject = subject
        self.resolution = resolution
        self.createdAt = createdAt
    }
}

/// Детерминированный результат операции `git push` с типизированным `RuntimeDiagnosticCode`.
package struct RuntimeGitPushOutcome: Sendable, Equatable {
    package let branchName: String
    package let isSuccess: Bool
    package let diagnosticCode: RuntimeDiagnosticCode

    package init(branchName: String, isSuccess: Bool, diagnosticCode: RuntimeDiagnosticCode) {
        self.branchName = branchName
        self.isSuccess = isSuccess
        self.diagnosticCode = diagnosticCode
    }
}

/// Детерминированный результат отката одного или всех изменённых файлов с типизированным `RuntimeDiagnosticCode`.
package struct RuntimeChangesRevertOutcome: Sendable, Equatable {
    package let revertedCount: Int
    package let diagnosticCode: RuntimeDiagnosticCode?

    package init(revertedCount: Int, diagnosticCode: RuntimeDiagnosticCode?) {
        self.revertedCount = revertedCount
        self.diagnosticCode = diagnosticCode
    }
}

/// Чистый `nonisolated` сервис безопасности рабочей области, сетевого прокси, теневых клонов, Micro-VM и Git-откатов.
package final class RuntimeSandboxPolicyService: Sendable {
    private enum Tokens {
        static let wildcardDomainPrefix = "*."
        static let sandboxPrefix = "[SANDBOX]"
        static let microVMRemovedMessage = "[SANDBOX] Micro-VM runtime image removed and warm VM pool shut down."
        static let shadowDiscardedMessage = "[SANDBOX] Discarded staged Shadow CoW workspace without modifying live files."
        static let unknownPushError = "git push failed"
    }

    package let egressProxyService: any SandboxEgressProxying
    package let shadowDryRunService: any ShadowWorkspaceDryRunning
    package let microVMImageStore: any MicroVMImageStoring
    package let microVMStandbyPool: any MicroVMStandbyPooling
    package let browserSessionRegistry: BrowserSessionRegistry?
    package let gitRunner: SafeGitCommandRunner
    package let revertService: any WorkspaceChangesReverting
    package let homeDirectoryURL: URL

    private let permissionRules: MutexBox<[LocalPermissionRule]>

    package init(
        egressProxyService: any SandboxEgressProxying = SandboxEgressProxyService(),
        shadowDryRunService: any ShadowWorkspaceDryRunning = ShadowWorkspaceDryRunService.shared,
        microVMImageStore: any MicroVMImageStoring = MicroVMImageStore.shared,
        microVMStandbyPool: any MicroVMStandbyPooling = MicroVMStandbyPool.shared,
        browserSessionRegistry: BrowserSessionRegistry? = nil,
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner(),
        revertService: any WorkspaceChangesReverting = WorkspaceChangesRevertService(),
        initialPermissionRules: [LocalPermissionRule] = [],
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.egressProxyService = egressProxyService
        self.shadowDryRunService = shadowDryRunService
        self.microVMImageStore = microVMImageStore
        self.microVMStandbyPool = microVMStandbyPool
        self.browserSessionRegistry = browserSessionRegistry
        self.gitRunner = gitRunner
        self.revertService = revertService
        self.permissionRules = MutexBox(initialPermissionRules)
        self.homeDirectoryURL = homeDirectoryURL
    }

    /// Возвращает актуальный список зарегистрированных правил локальных разрешений.
    package func currentPermissionRules() -> [LocalPermissionRule] {
        permissionRules.value
    }

    /// Добавляет или обновляет локальное правило разрешения для команды или сетевого домена.
    @discardableResult
    package func upsertPermissionRule(_ rule: LocalPermissionRule) -> [LocalPermissionRule] {
        permissionRules.withLock { list in
            list.removeAll { existing in
                existing.id == rule.id
                    ||
                    (existing.scope == rule.scope && existing.projectID == rule.projectID && existing
                        .subject == rule.subject)
            }
            list.append(rule)
            return list
        }
    }

    /// Удаляет правило локального разрешения по идентификатору.
    @discardableResult
    package func removePermissionRule(id: UUID) -> [LocalPermissionRule] {
        permissionRules.withLock { list in
            list.removeAll { $0.id == id }
            return list
        }
    }

    /// Очищает все сессионные правила локальных разрешений при смене или закрытии чата.
    package func clearSessionPermissionRules() {
        permissionRules.withLock { list in
            list.removeAll { $0.scope == .session }
        }
    }

    /// Ищет подходящее сохранённое правило разрешения для команды или сетевого домена.
    package func matchingPermissionResolution(
        for subject: LocalPermissionRuleSubject,
        projectID: UUID? = nil
    ) -> AgentEscalationResolution? {
        permissionRules.read { list in
            for rule in list.reversed() {
                if rule.scope == .project, rule.projectID != projectID {
                    continue
                }
                switch (rule.subject, subject) {
                case let (.commandPrefix(prefix), .commandPrefix(candidate)):
                    let cleanPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleanCandidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleanPrefix.isEmpty, cleanCandidate.hasPrefix(cleanPrefix) {
                        return rule.resolution
                    }
                case let (.networkDomain(pattern), .networkDomain(rawDomain)):
                    if Self.matchesDomainPattern(pattern, candidateDomain: rawDomain) {
                        return rule.resolution
                    }
                default:
                    continue
                }
            }
            return nil
        }
    }

    /// Лениво запускает или возвращает активный эндпоинт сессионного loopback-прокси.
    package func ensureEgressProxyEndpoint() async -> SandboxEgressProxyEndpoint? {
        if let existing = await egressProxyService.currentEndpoint() {
            return existing
        }
        return try? await egressProxyService.start()
    }

    /// Останавливает сессионный loopback-прокси.
    package func stopEgressProxy() async {
        await egressProxyService.stop()
    }

    /// Добавляет нормализованный домен в паспорт проекта и опционально открывает его в активном сессионном прокси.
    @discardableResult
    package func addAllowedNetworkDomain(
        _ rawDomain: String,
        projectID: UUID,
        allowInActiveSessionProxy: Bool = true,
        catalogService: SessionCatalogService
    ) async throws -> ProjectResourceConfig? {
        let normalized = LocalPermissionTokens.normalizeDomain(rawDomain)
        guard !normalized.isEmpty else {
            return try catalogService.projectConfigStore.loadProjectConfig(id: projectID)
        }
        let updated = try catalogService.addAllowedNetworkDomain(normalized, projectID: projectID)
        if allowInActiveSessionProxy {
            await egressProxyService.allowDomainForSession(normalized)
        }
        return updated
    }

    /// Удаляет домен из паспорта проекта.
    @discardableResult
    package func removeAllowedNetworkDomain(
        _ rawDomain: String,
        projectID: UUID,
        catalogService: SessionCatalogService
    ) throws -> ProjectResourceConfig? {
        let normalized = LocalPermissionTokens.normalizeDomain(rawDomain)
        guard !normalized.isEmpty else {
            return try catalogService.projectConfigStore.loadProjectConfig(id: projectID)
        }
        return try catalogService.removeAllowedNetworkDomain(normalized, projectID: projectID)
    }

    /// Проверяет соответствие домена белому списку проекта (точное совпадение или `*.example.com`).
    package static func isDomainAllowed(_ rawDomain: String, by project: ProjectResourceConfig?) -> Bool {
        guard let project else { return false }
        return project.allowedNetworkDomains.contains { matchesDomainPattern($0, candidateDomain: rawDomain) }
    }

    package static func matchesDomainPattern(_ rawPattern: String, candidateDomain: String) -> Bool {
        let normalized = LocalPermissionTokens.normalizeDomain(candidateDomain)
        let cleanPattern = LocalPermissionTokens.normalizeDomain(rawPattern)
        guard !normalized.isEmpty, !cleanPattern.isEmpty else { return false }
        if cleanPattern == normalized {
            return true
        }
        if cleanPattern.hasPrefix(Tokens.wildcardDomainPrefix) {
            let suffix = String(cleanPattern.dropFirst(1))
            return normalized.hasSuffix(suffix) && normalized.count > suffix.count
        }
        return false
    }

    /// Атомарно применяет подтверждённую теневую дельту к живому воркспейсу и инвалидирует `ToolOutputReadCacheStore`.
    package func applyShadowDelta(
        _ delta: ShadowExecutionDelta,
        authority: WorkspaceAuthority,
        actorTag: AgentActorTag = .mainAgent,
        kernel: AgentKernel? = nil
    ) async -> Bool {
        do {
            try await shadowDryRunService.commitDeltaToWorkspace(
                delta,
                liveWorkspaceRootURL: authority.rootDirectoryURL
            )
            if let kernel {
                kernel.readCacheStore.invalidateSession(authority.sessionID)
                try? await kernel.emitRuntimeLog(
                    level: .info, actorTag: actorTag,
                    message: "\(Tokens.sandboxPrefix) Applied \(delta.totalChangedFilesCount) staged Shadow CoW file change(s)."
                )
            }
            return true
        } catch {
            if let kernel {
                try? await kernel.emitRuntimeLog(
                    level: .error, actorTag: actorTag,
                    message: "\(Tokens.sandboxPrefix) Failed to apply Shadow CoW delta: \(error)"
                )
            }
            return false
        }
    }

    /// Отклоняет и удаляет теневой клон воркспейса без касания живых файлов.
    package func discardShadowDelta(
        _ delta: ShadowExecutionDelta,
        actorTag: AgentActorTag = .mainAgent,
        kernel: AgentKernel? = nil
    ) async {
        await shadowDryRunService.discardShadowWorkspace(delta)
        if let kernel {
            try? await kernel.emitRuntimeLog(level: .info, actorTag: actorTag, message: Tokens.shadowDiscardedMessage)
        }
    }

    /// Строит предпросмотр диффов теневой дельты относительно живого воркспейса.
    package func makeShadowDiffPreview(
        for delta: ShadowExecutionDelta,
        authority: WorkspaceAuthority
    ) async -> (changedFiles: [AgentChangedFileItem], documentsByPath: [String: AgentFileDiffDocument]) {
        await shadowDryRunService.makeDiffPreview(for: delta, liveWorkspaceRootURL: authority.rootDirectoryURL)
    }

    /// Возвращает актуальный статус локального образа `Micro-VM` и количество прогретых инстансов в пуле.
    package func microVMStatusSnapshot() async -> (status: MicroVMRuntimeStatus, warmInstanceCount: Int) {
        let status = await microVMImageStore.currentStatus()
        let warmCount = await microVMStandbyPool.warmInstanceCount()
        return (status, warmCount)
    }

    /// Загружает и криптографически верифицирует гостевой образ `Micro-VM`.
    package func installMicroVMRuntime(
        descriptor: MicroVMImageDescriptor = .defaultDescriptor,
        onProgress: (@Sendable (Double) -> Void)? = nil,
        actorTag: AgentActorTag = .mainAgent,
        kernel: AgentKernel? = nil
    ) async throws -> MicroVMInstalledImage {
        let installed = try await microVMImageStore.installImage(descriptor: descriptor, onProgress: onProgress)
        if let kernel {
            try? await kernel.emitRuntimeLog(
                level: .info, actorTag: actorTag,
                message: "\(Tokens.sandboxPrefix) Micro-VM runtime verified (\(installed.manifest.totalBytes) bytes)."
            )
        }
        return installed
    }

    /// Останавливает прогретый пул `MicroVMStandbyPool` и удаляет установленный образ `Micro-VM`.
    package func removeMicroVMRuntime(actorTag: AgentActorTag = .mainAgent, kernel: AgentKernel? = nil) async throws {
        await microVMStandbyPool.shutdownAll()
        try await microVMImageStore.removeInstalledImage()
        if let kernel {
            try? await kernel.emitRuntimeLog(level: .info, actorTag: actorTag, message: Tokens.microVMRemovedMessage)
        }
    }

    /// Очищает изолированную эфемерную сессию `WKWebView` в `BrowserSessionRegistry`.
    package func cleanupBrowserSession(_ sessionID: UUID) async {
        guard let registry = browserSessionRegistry else { return }
        await registry.invalidateSession(sessionID)
    }

    /// Выполняет безопасный `git push` непушнутых коммитов рабочей области и возвращает типизированный
    /// `RuntimeDiagnosticCode`.
    package func pushUnpushedCommits(
        authority: WorkspaceAuthority,
        actorTag: AgentActorTag = .mainAgent,
        kernel: AgentKernel? = nil
    ) async -> RuntimeGitPushOutcome {
        let (branchName, output) = gitRunner.pushUnpushedCommits(
            in: authority.rootDirectoryURL,
            userHomeDirectoryURL: homeDirectoryURL
        )
        let diagnostic: RuntimeDiagnosticCode
        let logLevel: AgentLogLevel
        if output.isSuccess {
            diagnostic = .gitPushSucceeded(branch: branchName)
            logLevel = .info
        } else {
            let stderrText = String(data: output.stderr, encoding: .utf8)?.trimmedNonEmpty
                ?? String(data: output.stdout, encoding: .utf8)?.trimmedNonEmpty
                ?? Tokens.unknownPushError
            diagnostic = .gitPushFailed(reason: stderrText)
            logLevel = .error
        }
        if let kernel {
            try? await kernel.emitRuntimeLog(
                level: logLevel,
                actorTag: actorTag,
                message: diagnostic.defaultTechnicalMessage,
                category: output.isSuccess ? .toolExecution : .agentError,
                diagnosticCode: diagnostic
            )
        }
        return RuntimeGitPushOutcome(branchName: branchName, isSuccess: output.isSuccess, diagnosticCode: diagnostic)
    }

    /// Откатывает изменения одного файла через `WorkspaceChangesReverting` и эмитирует `.changesFileReverted`.
    package func revertChangedFile(
        _ fileItem: AgentChangedFileItem,
        authority: WorkspaceAuthority,
        actorTag: AgentActorTag = .mainAgent,
        kernel: AgentKernel? = nil
    ) async -> RuntimeChangesRevertOutcome {
        guard revertService.revertFile(fileItem, authority: authority) else {
            return RuntimeChangesRevertOutcome(revertedCount: 0, diagnosticCode: nil)
        }
        let diagnostic = RuntimeDiagnosticCode.changesFileReverted(relativePath: fileItem.relativePath)
        if let kernel {
            kernel.readCacheStore.invalidateFile(sessionID: authority.sessionID, relativePath: fileItem.relativePath)
            try? await kernel.emitRuntimeLog(
                level: .info,
                actorTag: actorTag,
                message: diagnostic.defaultTechnicalMessage
            )
        }
        return RuntimeChangesRevertOutcome(revertedCount: 1, diagnosticCode: diagnostic)
    }

    /// Откатывает все указанные изменения рабочей области через `WorkspaceChangesReverting` и эмитирует
    /// `.changesAllFilesReverted`.
    package func revertAllChangedFiles(
        _ files: [AgentChangedFileItem],
        authority: WorkspaceAuthority,
        actorTag: AgentActorTag = .mainAgent,
        kernel: AgentKernel? = nil
    ) async -> RuntimeChangesRevertOutcome {
        let count = revertService.revertAllFiles(files, authority: authority)
        guard count > 0 else {
            return RuntimeChangesRevertOutcome(revertedCount: 0, diagnosticCode: nil)
        }
        let diagnostic = RuntimeDiagnosticCode.changesAllFilesReverted(count: count)
        if let kernel {
            kernel.readCacheStore.invalidateSession(authority.sessionID)
            try? await kernel.emitRuntimeLog(
                level: .info,
                actorTag: actorTag,
                message: diagnostic.defaultTechnicalMessage
            )
        }
        return RuntimeChangesRevertOutcome(revertedCount: count, diagnosticCode: diagnostic)
    }
}
