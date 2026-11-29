// ABOUTME: EngineRuntime/Kernel/Catalog/SessionCatalogService+Diagnostics.swift
// ROLE: Фоновая реконструкция диагностических логов, списка изменённых файлов и артефактов сессии из JSONL-журнала.
// BOUNDARIES: Без UI/AppStrings, без акторной блокировки AgentKernel и с обязательным @concurrent для I/O.
// CONTEXT: Выделенное расширение SessionCatalogService в модуле EngineRuntime (Kernel) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import SystemHarness

package extension SessionCatalogService {
    /// Загружает хронологически упорядоченную историю диагностических записей лога сессии с учётом отметки очистки
    /// `clearedAfter`.
    @concurrent
    func loadSessionLogRecords(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents,
        clearedAfter: Date? = nil
    ) async throws -> [AgentRuntimeLogRecord] {
        let events = try await collectChronologicalEvents(sessionID: sessionID, agents: agents) {
            if case .logEmitted = $0 {
                return true
            }
            return false
        }
        return events.compactMap { event in
            guard case let .logEmitted(record) = event.payload else { return nil }
            if let clearedAfter, record.timestamp <= clearedAfter {
                return nil
            }
            return record
        }.sorted { $0.timestamp < $1.timestamp }
    }

    /// Реконструирует детерминированный список изменённых файлов сессии из событий `.fileChanged`.
    @concurrent
    func loadSessionChangedFiles(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents,
        workspaceRootPath: String? = nil
    ) async throws -> [AgentChangedFileItem] {
        let chronologicalEvents = try await collectChronologicalEvents(sessionID: sessionID, agents: agents) {
            if case .fileChanged = $0 {
                return true
            }
            return false
        }

        var latestByRelativePath: [String: AgentChangedFileItem] = [:]
        for event in chronologicalEvents {
            guard case let .fileChanged(dirPath, fileName, kind, added, deleted) = event.payload else { continue }
            let item = AgentChangedFileItem(
                id: event.id,
                directoryPath: dirPath,
                fileName: fileName,
                kind: kind,
                addedLines: added,
                deletedLines: deleted,
                timestamp: event.timestamp,
                actorTag: event.actorTag,
                workspaceRootPath: workspaceRootPath
            )
            latestByRelativePath[item.relativePath] = item
        }
        return AgentChangedFileItem.sortDeterministically(Array(latestByRelativePath.values))
    }

    /// Реконструирует детерминированный список артефактов сессии с учётом `.artifactProduced` и `.artifactRemoved`.
    @concurrent
    func loadSessionArtifacts(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents
    ) async throws -> [AgentArtifactItem] {
        let chronologicalEvents = try await collectChronologicalEvents(sessionID: sessionID, agents: agents) {
            switch $0 {
            case .artifactProduced, .artifactRemoved: true
            default: false
            }
        }

        var latestByIdentityKey: [String: AgentArtifactItem] = [:]
        for event in chronologicalEvents {
            switch event.payload {
            case let .artifactProduced(fileName, kind, filePath, byteCount, sha256Hex):
                let item = AgentArtifactItem(
                    id: event.id,
                    fileName: fileName,
                    kind: kind,
                    timestamp: event.timestamp,
                    actorTag: event.actorTag,
                    artifactFilePath: filePath,
                    byteCount: byteCount,
                    sha256Hex: sha256Hex
                )
                latestByIdentityKey[item.runtimeIdentityKey] = item
            case let .artifactRemoved(fileName, kind):
                latestByIdentityKey.removeValue(forKey: AgentArtifactItem.runtimeIdentityKey(
                    kind: kind,
                    fileName: fileName
                ))
            default:
                break
            }
        }
        return AgentArtifactItem.sortDeterministically(Array(latestByIdentityKey.values))
    }

    private func collectChronologicalEvents(
        sessionID: UUID,
        agents: [AgentActorTag],
        matching predicate: (AgentSessionEventPayload) -> Bool
    ) async throws -> [AgentSessionEvent] {
        var matched: [AgentSessionEvent] = []
        for agent in agents {
            let events = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)
            for event in events where predicate(event.payload) {
                matched.append(event)
            }
        }
        matched.sort { $0.timestamp < $1.timestamp }
        return matched
    }
}
