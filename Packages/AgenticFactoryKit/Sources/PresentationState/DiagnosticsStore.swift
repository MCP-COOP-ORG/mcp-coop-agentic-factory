// ABOUTME: PresentationState/DiagnosticsStore.swift
// ROLE: Реактивный @Observable стор логов времени выполнения, карантинных артефактов и фактов песочницы браузера.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/WebKit/Engine* и прямые операции Finder или WKWebView.
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit.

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
    package var browserHostFacts: BrowserHostFactsSnapshot?

    package init(
        logs: [AgentRuntimeLogRecord] = [],
        artifacts: [AgentArtifactItem] = [],
        browserHostFacts: BrowserHostFactsSnapshot? = nil
    ) {
        self.logs = logs
        self.artifacts = artifacts
        self.browserHostFacts = browserHostFacts
    }

    package static let empty = Self()

    package static let previewSample = Self(
        logs: PresentationPreviewSeeds.sampleRuntimeLogs,
        artifacts: PresentationPreviewSeeds.sampleArtifacts,
        browserHostFacts: PresentationPreviewSeeds.sampleBrowserHostFacts
    )
}

/// Гексагональный порт загрузки логов/артефактов, очистки логов, действий с карантином и перехвата браузерной сессии.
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
    package var setBrowserInteractiveTakeover: @MainActor (
        _ sessionID: UUID,
        _ isActive: Bool
    ) async throws -> BrowserHostFactsSnapshot?
    package var closeBrowserSession: @MainActor (_ sessionID: UUID) async throws -> Void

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
        setBrowserInteractiveTakeover: @escaping @MainActor (
            _ sessionID: UUID,
            _ isActive: Bool
        ) async throws -> BrowserHostFactsSnapshot? = { _, _ in nil },
        closeBrowserSession: @escaping @MainActor (_ sessionID: UUID) async throws -> Void = { _ in }
    ) {
        self.loadDiagnostics = loadDiagnostics
        self.clearLogs = clearLogs
        self.revealArtifactInFinder = revealArtifactInFinder
        self.deleteArtifact = deleteArtifact
        self.setBrowserInteractiveTakeover = setBrowserInteractiveTakeover
        self.closeBrowserSession = closeBrowserSession
    }

    package static let noop = Self()

    package static let previewMock = Self(
        loadDiagnostics: { _ in .previewSample },
        setBrowserInteractiveTakeover: { _, _ in PresentationPreviewSeeds.sampleBrowserHostFacts }
    )
}

/// Порядок сортировки артефактов внутри категорий диагностики.
package enum DiagnosticsArtifactSortOrder: String, CaseIterable, Sendable, Equatable {
    case newest
    case name
}

/// Реактивное хранилище newest-first логов, карантинных артефактов и состояния браузерной песочницы.
@Observable
package final class DiagnosticsStore {
    package private(set) var activeSessionID: UUID?
    package private(set) var logs: [AgentLogEntry] = []
    package var selectedActorFilter: AgentActorTag?
    package var selectedLevelFilter: AgentLogLevel?
    package private(set) var artifacts: [AgentArtifactItem] = []
    package var selectedArtifactKindFilter: AgentArtifactKind?
    package var selectedArtifactActorFilter: AgentActorTag?
    package var artifactSortOrder: DiagnosticsArtifactSortOrder = .newest
    package private(set) var browserHostFacts: BrowserHostFactsSnapshot?
    package private(set) var isBrowserTakeoverActive: Bool
    package private(set) var isLoading: Bool = false
    package private(set) var lastErrorMessage: String?

    package let maxRetainedLogEntries: Int

    @ObservationIgnored private let port: DiagnosticsActionPort
    @ObservationIgnored private let formatError: PresentationErrorFormatter

    package init(
        activeSessionID: UUID? = nil,
        initialSnapshot: DiagnosticsSnapshot = .empty,
        isBrowserTakeoverActive: Bool = false,
        maxRetainedLogEntries: Int = DiagnosticsStoreTokens.maxRetainedLogEntries,
        port: DiagnosticsActionPort = .noop,
        formatError: @escaping PresentationErrorFormatter = PresentationErrorFormatting.defaultFormatter
    ) {
        self.activeSessionID = activeSessionID
        self.isBrowserTakeoverActive = isBrowserTakeoverActive
        self.maxRetainedLogEntries = max(
            DiagnosticsStoreTokens.minimumRetainedLogEntries,
            maxRetainedLogEntries
        )
        self.port = port
        self.formatError = formatError
        applySnapshot(initialSnapshot)
    }

    // MARK: - Отфильтрованные коллекции для UI

    package var filteredLogs: [AgentLogEntry] {
        logs.filter { entry in
            let matchesActor = selectedActorFilter == nil || entry.actorTag == selectedActorFilter
            let matchesLevel = selectedLevelFilter == nil || entry.level == selectedLevelFilter
            return matchesActor && matchesLevel
        }
    }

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
        let visibleItems = filteredArtifacts
        return AgentArtifactKind.allCases.compactMap { kind in
            let kindItems = visibleItems.filter { $0.kind == kind }
            guard !kindItems.isEmpty else { return nil }
            return AgentArtifactCategoryGroup(kind: kind, items: kindItems)
        }
    }

    // MARK: - Синхронные приёмники живых событий

    package func applySnapshot(_ snapshot: DiagnosticsSnapshot) {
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
        browserHostFacts = snapshot.browserHostFacts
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
    }

    // periphery:ignore
    package func clearLogs() {
        logs.removeAll()
    }

    /// Очищает ленту логов в памяти и персистентно фиксирует отметку очистки в `manifest.json` активной сессии.
    package func clearLogsPersisting() async {
        logs.removeAll()
        guard let activeSessionID else { return }
        lastErrorMessage = nil
        do {
            try await port.clearLogs(activeSessionID)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func upsertArtifact(_ candidate: AgentArtifactItem) {
        var updated = artifacts
        _ = updated.upsertRuntimeItem(candidate)
        artifacts = AgentArtifactItem.sortDeterministically(updated)
    }

    package func removeArtifact(fileName: String, kind: AgentArtifactKind) {
        let targetKey = AgentArtifactItem.runtimeIdentityKey(kind: kind, fileName: fileName)
        artifacts.removeAll { $0.runtimeIdentityKey == targetKey }
    }

    package func applyBrowserHostFacts(_ facts: BrowserHostFactsSnapshot?) {
        browserHostFacts = facts
    }

    package func clearActiveSession() {
        activeSessionID = nil
        isBrowserTakeoverActive = false
        lastErrorMessage = nil
        applySnapshot(.empty)
    }

    package func dismissError() {
        lastErrorMessage = nil
    }

    // MARK: - Асинхронные операции через порт

    package func loadDiagnostics(sessionID: UUID) async {
        activeSessionID = sessionID
        isLoading = true
        lastErrorMessage = nil
        defer { isLoading = false }

        do {
            let snapshot = try await port.loadDiagnostics(sessionID)
            applySnapshot(snapshot)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func revealArtifactInFinder(_ artifact: AgentArtifactItem) async {
        lastErrorMessage = nil
        do {
            try await port.revealArtifactInFinder(activeSessionID, artifact)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func deleteArtifact(_ artifact: AgentArtifactItem) async {
        lastErrorMessage = nil
        do {
            try await port.deleteArtifact(activeSessionID, artifact)
            artifacts.removeAll { $0.runtimeIdentityKey == artifact.runtimeIdentityKey }
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func setBrowserInteractiveTakeover(_ isActive: Bool) async {
        guard let activeSessionID else {
            isBrowserTakeoverActive = isActive
            return
        }
        lastErrorMessage = nil
        do {
            let updatedFacts = try await port.setBrowserInteractiveTakeover(activeSessionID, isActive)
            isBrowserTakeoverActive = isActive
            if let updatedFacts {
                browserHostFacts = updatedFacts
            }
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    package func closeBrowserSession() async {
        guard let activeSessionID else {
            isBrowserTakeoverActive = false
            browserHostFacts = nil
            return
        }
        lastErrorMessage = nil
        do {
            try await port.closeBrowserSession(activeSessionID)
            isBrowserTakeoverActive = false
            browserHostFacts = nil
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    // MARK: - Фабрика превью

    package static func previewMock() -> DiagnosticsStore {
        DiagnosticsStore(
            activeSessionID: PresentationPreviewSeeds.projectSessionID,
            initialSnapshot: .previewSample,
            isBrowserTakeoverActive: false,
            port: .previewMock
        )
    }
}
