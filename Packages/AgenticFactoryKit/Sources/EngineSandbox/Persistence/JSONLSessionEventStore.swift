// ABOUTME: EngineSandbox/Persistence/JSONLSessionEventStore.swift
// ROLE: Акторное append-only хранилище истории сессий в формате JSONL с разделением по ролям агентов и выносом блобов > 64 KB.
// BOUNDARIES: nonisolated; запрещены зависимость от UI-слоя, глобальное разделяемое состояние и блокировки на @MainActor.
// CONTEXT: Сохраняет и восстанавливает манифесты и события сессий поверх SessionBlobStore для EngineRuntime и AppComposition.

package import Domain
package import Foundation

/// Акторное персистентное хранилище событий сессии с индивидуальными журналами `events-<agentCode>.jsonl`.
package actor JSONLSessionEventStore {
    package nonisolated let sessionsRootURL: URL
    package nonisolated let blobStore: SessionBlobStore

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    package init(
        sessionsRootURL: URL? = nil,
        blobStore: SessionBlobStore = SessionBlobStore()
    ) {
        self.sessionsRootURL = sessionsRootURL ?? Self.defaultSessionsRootURL()
        self.blobStore = blobStore

        let configuredEncoder = JSONEncoder()
        configuredEncoder.outputFormatting = []
        self.encoder = configuredEncoder
        self.decoder = JSONDecoder()
    }

    package nonisolated static func defaultSessionsRootURL() -> URL {
        SandboxTokens.sessionsRootURL()
    }

    package nonisolated func sessionDirectoryURL(for sessionID: UUID) -> URL {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        try? SandboxTokens.ensureOwnerOnlyDirectory(at: directoryURL)
        return directoryURL
    }

    package nonisolated func eventsFileURL(for sessionID: UUID, actorTag: AgentActorTag) -> URL {
        sessionDirectoryURL(for: sessionID)
            .appendingPathComponent(SandboxTokens.eventsFileName(for: actorTag), isDirectory: false)
    }

    // MARK: - Манифест сессии (manifest.json)

    // swiftlint:disable:next async_without_await
    package func saveManifest(_ manifest: AgentSessionManifest) async throws {
        let directoryURL = try ensureSessionDirectory(for: manifest.sessionID)
        let targetURL = directoryURL.appendingPathComponent(SandboxTokens.sessionManifestFileName, isDirectory: false)
        let encodedData = try encoder.encode(manifest)
        try encodedData.write(to: targetURL, options: .atomic)
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: targetURL)
    }

    // swiftlint:disable:next async_without_await
    package func loadManifest(sessionID: UUID) async throws -> AgentSessionManifest? {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        let targetURL = directoryURL.appendingPathComponent(SandboxTokens.sessionManifestFileName, isDirectory: false)
        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            return nil
        }
        let data = try Data(contentsOf: targetURL)
        return try decoder.decode(AgentSessionManifest.self, from: data)
    }

    // swiftlint:disable:next async_without_await
    package func loadAllManifests() async throws -> [AgentSessionManifest] {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: sessionsRootURL.path) else {
            return []
        }
        let directoryURLs = try fileManager.contentsOfDirectory(
            at: sessionsRootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        var manifests: [AgentSessionManifest] = []
        for directoryURL in directoryURLs {
            let manifestURL = directoryURL.appendingPathComponent(
                SandboxTokens.sessionManifestFileName,
                isDirectory: false
            )
            guard fileManager.fileExists(atPath: manifestURL.path),
                  let data = try? Data(contentsOf: manifestURL),
                  let manifest = try? decoder.decode(AgentSessionManifest.self, from: data) else {
                continue
            }
            manifests.append(manifest)
        }
        return manifests.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    // swiftlint:disable:next async_without_await
    package func deleteSession(sessionID: UUID) async throws {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        guard FileManager.default.fileExists(atPath: directoryURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: directoryURL)
    }

    // MARK: - Append-Only журнал событий по каждому агенту

    // swiftlint:disable:next async_without_await
    package func appendEvent(_ event: AgentSessionEvent) async throws {
        let directoryURL = try ensureSessionDirectory(for: event.sessionID)
        let fileURL = directoryURL.appendingPathComponent(
            SandboxTokens.eventsFileName(for: event.actorTag),
            isDirectory: false
        )

        var encodedLine = try encoder.encode(event)
        encodedLine.append(SandboxTokens.newlineByte)

        if !FileManager.default.fileExists(atPath: fileURL.path) {
            _ = FileManager.default.createFile(
                atPath: fileURL.path,
                contents: nil,
                attributes: [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions]
            )
        }

        let fileHandle = try FileHandle(forWritingTo: fileURL)
        defer { try? fileHandle.close() }
        try fileHandle.seekToEnd()
        try fileHandle.write(contentsOf: encodedLine)
    }

    package func upsertEvent(_ event: AgentSessionEvent) async throws {
        let fileURL = eventsFileURL(for: event.sessionID, actorTag: event.actorTag)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            try await appendEvent(event)
            return
        }

        var events = try await loadEvents(sessionID: event.sessionID, actorTag: event.actorTag)
        guard let existingIndex = events.lastIndex(where: { $0.id == event.id }) else {
            try await appendEvent(event)
            return
        }

        events[existingIndex] = event
        try writeEventsAtomically(events, to: fileURL)
    }

    // swiftlint:disable:next async_without_await
    package func loadEvents(sessionID: UUID, actorTag: AgentActorTag) async throws -> [AgentSessionEvent] {
        let fileURL = eventsFileURL(for: sessionID, actorTag: actorTag)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }

        let fileData = try Data(contentsOf: fileURL)
        let lineSlices = fileData.split(separator: SandboxTokens.newlineByte, omittingEmptySubsequences: true)
        return try lineSlices.map { slice in
            try decoder.decode(AgentSessionEvent.self, from: Data(slice))
        }
    }

    @discardableResult
    package func truncateEventsFrom(
        eventID: UUID,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async throws -> [AgentSessionEvent] {
        let events = try await loadEvents(sessionID: sessionID, actorTag: actorTag)
        guard let index = events.firstIndex(where: { $0.id == eventID }) else {
            return []
        }
        let retainedEvents = Array(events[..<index])
        let removedEvents = Array(events[index...])

        let fileURL = eventsFileURL(for: sessionID, actorTag: actorTag)
        try writeEventsAtomically(retainedEvents, to: fileURL)
        return removedEvents
    }

    // MARK: - Вынос крупных блобов (> 64 KB)

    // swiftlint:disable:next async_without_await
    package func offloadBlobIfNeeded(text: String, sessionID: UUID) async throws -> SessionBlobReference? {
        let directoryURL = try ensureSessionDirectory(for: sessionID)
        return try blobStore.offloadIfNeeded(text: text, sessionDirectoryURL: directoryURL)
    }

    // swiftlint:disable:next async_without_await
    package func loadBlobText(reference: SessionBlobReference, sessionID: UUID) async throws -> String? {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        let blobURL = try blobStore.blobFileURL(for: reference.sha256Hex, sessionDirectoryURL: directoryURL)
        guard FileManager.default.fileExists(atPath: blobURL.path) else {
            return nil
        }
        return try blobStore.loadBlobText(
            reference: reference,
            sessionDirectoryURL: directoryURL
        )
    }

    // MARK: - Приватные помощники

    private func writeEventsAtomically(_ events: [AgentSessionEvent], to fileURL: URL) throws {
        var buffer = Data()
        for item in events {
            var line = try encoder.encode(item)
            line.append(SandboxTokens.newlineByte)
            buffer.append(line)
        }
        try buffer.write(to: fileURL, options: .atomic)
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: fileURL)
    }

    private func ensureSessionDirectory(for sessionID: UUID) throws -> URL {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        try SandboxTokens.ensureOwnerOnlyDirectory(at: directoryURL)
        return directoryURL
    }
}
