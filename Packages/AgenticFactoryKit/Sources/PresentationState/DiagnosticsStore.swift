// ABOUTME: PresentationState/DiagnosticsStore.swift
// ROLE: Реактивный стор журнала выполнения операций, дерева артефактов и инспектора безопасности песочницы.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; загрузка логов и артефактов строго через DiagnosticsActionPort.
// CONTEXT: Управляет диагностическим состоянием верстака, питая журнал событий, инспектор артефактов и сессии браузера.

package import Domain
package import Foundation
import Observation

/// Токены конфигурации буферов диагностики без магических констант.
package enum DiagnosticsStoreTokens {
    package static let maxRetainedLogEntries = 1000
    package static let minimumRetainedLogEntries = 1
}

/// Срез диагностических данных сессии для гидратации `DiagnosticsStore`.
package struct DiagnosticsSnapshot: Equatable {
    package var logs: [AgentRuntimeLogRecord]
    package var artifacts: [AgentArtifactItem]
    package var securityAuditEvents: [SecurityAuditEvent]

    package init(
        logs: [AgentRuntimeLogRecord] = [],
        artifacts: [AgentArtifactItem] = [],
        securityAuditEvents: [SecurityAuditEvent] = []
    ) {
        self.logs = logs
        self.artifacts = artifacts
        self.securityAuditEvents = securityAuditEvents
    }

    package static let empty = Self()

    package static let previewSample = Self(
        logs: PresentationPreviewSeeds.sampleRuntimeLogs,
        artifacts: PresentationPreviewSeeds.sampleArtifacts
    )
}

/// Гексагональный порт загрузки логов/артефактов, очистки логов и действий с карантином.
package struct DiagnosticsActionPort {
    package var loadDiagnostics: @MainActor (_ sessionID: UUID) async throws -> DiagnosticsSnapshot
    package var clearLogs: @MainActor (_ sessionID: UUID) async throws -> Void
    package var revealArtifactInFinder: @MainActor (
        _ sessionID: UUID?,
        _ artifact: AgentArtifactItem
    ) async throws -> Void
    package var deleteArtifact: @MainActor (
        _ sessionID: UUID?,
        _ artifact: AgentArtifactItem
    ) async throws -> Void
    package var loadSecurityAuditEvents: @MainActor (_ sessionID: UUID?) async throws -> [SecurityAuditEvent]
    package var clearSecurityAuditEvents: @MainActor (_ sessionID: UUID?) async throws -> Void
    package var flagLogAsEvalCase: @MainActor (
        _ log: AgentRuntimeLogRecord,
        _ note: String?
    ) async throws -> EvalGoldenCase
    package var loadFullHandoffEnvelope: @MainActor @Sendable (
        _ sessionID: UUID?,
        _ handoffID: HandoffID
    ) async throws -> HandoffEnvelope?

    package init(
        loadDiagnostics: @escaping @MainActor (_ sessionID: UUID) async throws -> DiagnosticsSnapshot = { _ in
            .empty
        },
        clearLogs: @escaping @MainActor (_ sessionID: UUID) async throws -> Void = { _ in },
        revealArtifactInFinder: @escaping @MainActor (
            _ sessionID: UUID?,
            _ artifact: AgentArtifactItem
        ) async throws -> Void = { _, _ in },
        deleteArtifact: @escaping @MainActor (
            _ sessionID: UUID?,
            _ artifact: AgentArtifactItem
        ) async throws -> Void = { _, _ in },
        loadSecurityAuditEvents: @escaping @MainActor (
            _ sessionID: UUID?
        ) async throws -> [SecurityAuditEvent] = { _ in [] },
        clearSecurityAuditEvents: @escaping @MainActor (
            _ sessionID: UUID?
        ) async throws -> Void = { _ in },
        flagLogAsEvalCase: @escaping @MainActor (
            _ log: AgentRuntimeLogRecord,
            _ note: String?
        ) async throws -> EvalGoldenCase = { log, note in
            EvalGoldenCase(
                origin: .manual,
                metadata: EvalGoldenCaseMetadata(
                    turnID: log.turnID,
                    modelIdentifier: nil
                ),
                promptSummary: log.message,
                diagnosticSummary: log.details ?? log.message,
                userNote: note
            )
        },
        loadFullHandoffEnvelope: @escaping @MainActor @Sendable (
            _ sessionID: UUID?,
            _ handoffID: HandoffID
        ) async throws -> HandoffEnvelope? = { _, _ in nil }
    ) {
        self.loadDiagnostics = loadDiagnostics
        self.clearLogs = clearLogs
        self.revealArtifactInFinder = revealArtifactInFinder
        self.deleteArtifact = deleteArtifact
        self.loadSecurityAuditEvents = loadSecurityAuditEvents
        self.clearSecurityAuditEvents = clearSecurityAuditEvents
        self.flagLogAsEvalCase = flagLogAsEvalCase
        self.loadFullHandoffEnvelope = loadFullHandoffEnvelope
    }

    package static let noop = Self()

    package static let previewMock = Self(
        loadDiagnostics: { _ in .previewSample }
    )
}

/// Порядок сортировки артефактов внутри категорий диагностики.
package enum DiagnosticsArtifactSortOrder: String, CaseIterable, Sendable, Equatable {
    case newest
    case name
}

/// Реактивное хранилище newest-first логов, карантинных артефактов и аудита безопасности.
@Observable
package final class DiagnosticsStore: SessionScopedStore {
    package private(set) var activeSessionID: UUID?
    package private(set) var logs: [AgentLogEntry] = [] {
        didSet { invalidateLogFeedCache() }
    }

    package private(set) var selectedActorFilter: AgentActorTag? {
        didSet { invalidateLogFeedCache() }
    }

    package private(set) var selectedLogFilter: DiagnosticsLogFilterKind? {
        didSet { invalidateLogFeedCache() }
    }

    package private(set) var logSortOrder: DiagnosticsLogSortOrder = .newest {
        didSet { invalidateLogFeedCache() }
    }

    package private(set) var artifacts: [AgentArtifactItem] = [] {
        didSet { invalidateArtifactsCache() }
    }

    package private(set) var selectedArtifactKindFilter: AgentArtifactKind? {
        didSet { invalidateArtifactsCache() }
    }

    package private(set) var selectedArtifactActorFilter: AgentActorTag? {
        didSet { invalidateArtifactsCache() }
    }

    package private(set) var artifactSortOrder: DiagnosticsArtifactSortOrder = .newest {
        didSet { invalidateArtifactsCache() }
    }

    package internal(set) var securityAuditEvents: [SecurityAuditEvent] = [] {
        didSet { invalidateLogFeedCache() }
    }

    package private(set) var isLoading: Bool = false
    package internal(set) var lastErrorMessage: String?
    package internal(set) var flaggedEvalLogIDs: Set<UUID> = []
    package internal(set) var loadedHandoffEnvelopesByID: [HandoffID: HandoffEnvelope] = [:]
    package internal(set) var loadingHandoffIDs: Set<HandoffID> = []
    @ObservationIgnored var flaggedEvalCaseIDByLogID: [UUID: UUID] = [:]

    package private(set) var logFeedRevision: Int = 0
    package private(set) var artifactsRevision: Int = 0

    package let maxRetainedLogEntries: Int

    @ObservationIgnored let port: DiagnosticsActionPort
    @ObservationIgnored let formatError: PresentationErrorFormatter
    private struct CachedDiagnosticsState {
        let logs: [AgentLogEntry]
        let artifacts: [AgentArtifactItem]
        let securityAuditEvents: [SecurityAuditEvent]
    }

    @ObservationIgnored private var activeLoadCount: Int = 0
    @ObservationIgnored private var hasHydratedCurrentSnapshot: Bool = false
    @ObservationIgnored private var snapshotCache = BoundedLRUCache<UUID, CachedDiagnosticsState>(
        capacity: SessionCacheTokens.maxCachedSessions
    )
    @ObservationIgnored var cachedFilteredLogFeedItems: [DiagnosticsLogFeedItem]?
    @ObservationIgnored var cachedAvailableLogActors: [AgentActorTag]?
    @ObservationIgnored var cachedArtifactCategoryGroups: [AgentArtifactCategoryGroup]?
    @ObservationIgnored var cachedAvailableArtifactActors: [AgentActorTag]?

    private func invalidateLogFeedCache() {
        cachedFilteredLogFeedItems = nil
        cachedAvailableLogActors = nil
        logFeedRevision &+= 1
    }

    private func invalidateArtifactsCache() {
        cachedArtifactCategoryGroups = nil
        cachedAvailableArtifactActors = nil
        artifactsRevision &+= 1
    }

    package init(
        activeSessionID: UUID? = nil,
        initialSnapshot: DiagnosticsSnapshot = .empty,
        maxRetainedLogEntries: Int = DiagnosticsStoreTokens.maxRetainedLogEntries,
        port: DiagnosticsActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.activeSessionID = activeSessionID
        self.maxRetainedLogEntries = max(
            DiagnosticsStoreTokens.minimumRetainedLogEntries,
            maxRetainedLogEntries
        )
        self.port = port
        self.formatError = formatError
        applySnapshot(initialSnapshot, updateCache: initialSnapshot != .empty)
    }

    // MARK: - Намерения фильтрации и сортировки

    package func setActorFilter(_ actor: AgentActorTag?) {
        selectedActorFilter = actor
    }

    package func setLogFilter(_ filter: DiagnosticsLogFilterKind?) {
        selectedLogFilter = filter
    }

    package func setLogSortOrder(_ order: DiagnosticsLogSortOrder) {
        logSortOrder = order
    }

    package func setArtifactKindFilter(_ kind: AgentArtifactKind?) {
        selectedArtifactKindFilter = kind
    }

    package func setArtifactActorFilter(_ actor: AgentActorTag?) {
        selectedArtifactActorFilter = actor
    }

    package func setArtifactSortOrder(_ order: DiagnosticsArtifactSortOrder) {
        artifactSortOrder = order
    }

    // MARK: - Отфильтрованные коллекции для UI

    package var filteredArtifacts: [AgentArtifactItem] {
        let filtered = artifacts.filter { item in
            let matchesKind = selectedArtifactKindFilter == nil || item.kind == selectedArtifactKindFilter
            let matchesActor = selectedArtifactActorFilter == nil || item.actorTag == selectedArtifactActorFilter
            return matchesKind && matchesActor
        }

        switch artifactSortOrder {
        case .newest:
            return filtered.sorted { lhs, rhs in
                if lhs.timestamp != rhs.timestamp {
                    return lhs.timestamp > rhs.timestamp
                }
                return lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending
            }
        case .name:
            return filtered.sorted { lhs, rhs in
                lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending
            }
        }
    }

    package var artifactCategoryGroups: [AgentArtifactCategoryGroup] {
        _ = artifactsRevision
        if let cached = cachedArtifactCategoryGroups {
            return cached
        }
        let visibleItems = filteredArtifacts
        let computed: [AgentArtifactCategoryGroup] = AgentArtifactKind.allCases.compactMap { kind in
            let kindItems = visibleItems.filter { $0.kind == kind }
            guard !kindItems.isEmpty else { return nil }
            return AgentArtifactCategoryGroup(kind: kind, items: kindItems)
        }
        cachedArtifactCategoryGroups = computed
        return computed
    }

    // MARK: - Синхронные приёмники живых событий

    package func applySnapshot(_ snapshot: DiagnosticsSnapshot, updateCache: Bool = true) {
        let orderedRecords = snapshot.logs
            .enumerated()
            .sorted { lhs, rhs in
                if lhs.element.timestamp != rhs.element.timestamp {
                    return lhs.element.timestamp > rhs.element.timestamp
                }
                return lhs.offset > rhs.offset
            }
            .prefix(maxRetainedLogEntries)
            .map { AgentLogEntry(runtimeRecord: $0.element) }

        logs = orderedRecords
        artifacts = AgentArtifactItem.sortDeterministically(snapshot.artifacts)
        if !snapshot.securityAuditEvents.isEmpty {
            securityAuditEvents = sortAndLimitSecurityAuditEvents(snapshot.securityAuditEvents)
        }
        if updateCache {
            hasHydratedCurrentSnapshot = true
            syncCurrentSnapshotToCache()
        }
    }

    package func appendLog(_ record: AgentRuntimeLogRecord) {
        appendLog(AgentLogEntry(runtimeRecord: record))
    }

    package func appendLog(_ entry: AgentLogEntry) {
        logs.removeAll { $0.id == entry.id }
        logs.insert(entry, at: 0)
        if logs.count > maxRetainedLogEntries {
            logs.removeLast(logs.count - maxRetainedLogEntries)
        }
        hasHydratedCurrentSnapshot = true
        syncCurrentSnapshotToCache()
    }

    /// Очищает ленту логов в памяти и персистентно фиксирует отметку очистки в `manifest.json` активной сессии.
    package func clearLogsPersisting() async {
        logs.removeAll()
        syncCurrentSnapshotToCache()
        guard let capturedSessionID = activeSessionID else { return }
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.clearLogs(capturedSessionID) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func upsertArtifact(_ candidate: AgentArtifactItem) {
        var updated = artifacts
        _ = updated.upsertRuntimeItem(candidate)
        artifacts = AgentArtifactItem.sortDeterministically(updated)
        hasHydratedCurrentSnapshot = true
        syncCurrentSnapshotToCache()
    }

    package func removeArtifact(fileName: String, kind: AgentArtifactKind) {
        let targetKey = AgentArtifactItem.runtimeIdentityKey(kind: kind, fileName: fileName)
        artifacts.removeAll { $0.runtimeIdentityKey == targetKey }
        syncCurrentSnapshotToCache()
    }

    package func clearActiveSession() {
        activeSessionID = nil
        hasHydratedCurrentSnapshot = false
        resetTransientSessionState()
        securityAuditEvents.removeAll()
        applySnapshot(.empty, updateCache: false)
    }

    /// Удаляет кэшированное состояние диагностики закрытой или удалённой сессии.
    package func evictSession(_ sessionID: UUID) {
        snapshotCache.remove(sessionID)
        if activeSessionID == sessionID {
            hasHydratedCurrentSnapshot = false
        }
    }

    /// Синхронно переключает диагностику на целевую сессию с LRU-кэшированием (0 ms при HIT, чистый сброс при MISS).
    package func prepareForSessionSwitch(_ sessionID: UUID?) {
        if let previousID = activeSessionID, hasHydratedCurrentSnapshot {
            snapshotCache.set(currentCachedDiagnosticsState(), for: previousID)
        }
        guard let sessionID else {
            clearActiveSession()
            return
        }
        guard activeSessionID != sessionID else { return }
        activeSessionID = sessionID
        resetTransientSessionState()
        if let cached = snapshotCache.get(sessionID) {
            logs = cached.logs
            artifacts = cached.artifacts
            securityAuditEvents = cached.securityAuditEvents
            hasHydratedCurrentSnapshot = true
        } else {
            hasHydratedCurrentSnapshot = false
            securityAuditEvents.removeAll()
            applySnapshot(.empty, updateCache: false)
        }
    }

    private func resetTransientSessionState() {
        lastErrorMessage = nil
        flaggedEvalLogIDs.removeAll()
        flaggedEvalCaseIDByLogID.removeAll()
        loadedHandoffEnvelopesByID.removeAll()
        loadingHandoffIDs.removeAll()
    }

    private func syncCurrentSnapshotToCache() {
        guard let activeSessionID, hasHydratedCurrentSnapshot else { return }
        snapshotCache.set(currentCachedDiagnosticsState(), for: activeSessionID)
    }

    private func currentCachedDiagnosticsState() -> CachedDiagnosticsState {
        CachedDiagnosticsState(
            logs: logs,
            artifacts: artifacts,
            securityAuditEvents: securityAuditEvents
        )
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    // MARK: - Асинхронные операции через порт

    package func loadDiagnostics(sessionID: UUID) async {
        if activeSessionID != sessionID {
            loadedHandoffEnvelopesByID.removeAll()
            loadingHandoffIDs.removeAll()
        }
        activeSessionID = sessionID
        beginLoading()
        lastErrorMessage = nil
        defer { endLoading() }

        await performIfSessionActive(
            sessionID,
            operation: { try await self.port.loadDiagnostics(sessionID) },
            onSuccess: { self.applySnapshot($0) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    private func beginLoading() {
        activeLoadCount += 1
        isLoading = activeLoadCount > 0
    }

    private func endLoading() {
        activeLoadCount = max(0, activeLoadCount - 1)
        isLoading = activeLoadCount > 0
    }

    package func revealArtifactInFinder(_ artifact: AgentArtifactItem) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.revealArtifactInFinder(capturedSessionID, artifact) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    package func deleteArtifact(_ artifact: AgentArtifactItem) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.deleteArtifact(capturedSessionID, artifact) },
            onSuccess: { _ in
                self.artifacts.removeAll { $0.runtimeIdentityKey == artifact.runtimeIdentityKey }
                self.syncCurrentSnapshotToCache()
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    // MARK: - Фабрика превью

    package static func previewMock() -> DiagnosticsStore {
        DiagnosticsStore(
            activeSessionID: PresentationPreviewSeeds.projectSessionID,
            initialSnapshot: .previewSample,
            port: .previewMock
        )
    }
}
