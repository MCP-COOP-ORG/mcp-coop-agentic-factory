//
//  JSONLSessionEventStore.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/SessionStore
//  Акторное Append-Only хранилище истории сессий в формате JSONL с физическим разделением журналов по каждому агенту (events-MA.jsonl, events-SA-1.jsonl) и выносом блобов > 64 KB (AC-7 / Actor Isolation / Event Sourcing / Zero Magic)
//  Навигация для ИИ (Related Files):
//  - Доменные модели событий и манифеста: Domain/Models/Runtime/AgentSessionEventModels.swift
//  - Хранилище крупных блобов (> 64 KB): Core/Persistence/SessionStore/SessionBlobStore.swift
//  - Сервис каталога и реплея истории: Core/Runtime/Catalog/SessionCatalogService.swift
//

import Foundation

/// Акторное персистентное хранилище событий сессии (`AC-7`).
/// Изолирует историю каждого агента в отдельном `append-only` файле `events-<agentCode>.jsonl`
/// внутри директории `~/.mcp-coop/sessions/<SessionUUID>` с POSIX-правами `0o700`.
public actor JSONLSessionEventStore: SessionEventStoring {
    // MARK: - Зависимости и конфигурация

    /// Корневая директория всех сессий (`~/.mcp-coop/sessions` по умолчанию).
    nonisolated public let sessionsRootURL: URL
    /// Контентно-адресуемое хранилище крупных блобов (`> 64 KB`).
    nonisolated public let blobStore: SessionBlobStore

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(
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

    // MARK: - Канонические пути сессии

    /// Возвращает стандартную корневую директорию `~/.mcp-coop/sessions`.
    nonisolated public static func defaultSessionsRootURL() -> URL {
        SandboxTokens.sessionsRootURL()
    }

    /// Возвращает URL директории сессии `<sessionsRootURL>/<sessionID.uuidString>` с правами `0o700`.
    nonisolated public func sessionDirectoryURL(for sessionID: UUID) -> URL {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        try? SandboxTokens.ensureOwnerOnlyDirectory(at: directoryURL)
        return directoryURL
    }

    /// Возвращает URL индивидуального журнала событий агента `<sessionDir>/events-<agentCode>.jsonl` (`AC-7`).
    nonisolated public func eventsFileURL(for sessionID: UUID, actorTag: AgentActorTag) -> URL {
        sessionDirectoryURL(for: sessionID)
            .appendingPathComponent(SandboxTokens.eventsFileName(for: actorTag), isDirectory: false)
    }

    // MARK: - SessionEventStoring: Манифест сессии (manifest.json)

    /// Атомарно сохраняет или обновляет `manifest.json` сессии внутри директории с правами `0o700`.
    public func saveManifest(_ manifest: AgentSessionManifest) async throws {
        let directoryURL = try ensureSessionDirectory(for: manifest.sessionID)
        let targetURL = directoryURL.appendingPathComponent(SandboxTokens.sessionManifestFileName, isDirectory: false)
        let encodedData = try encoder.encode(manifest)
        try encodedData.write(to: targetURL, options: .atomic)
    }

    /// Загружает манифест существующей сессии или возвращает `nil`, если `manifest.json` ещё не создан.
    public func loadManifest(sessionID: UUID) async throws -> AgentSessionManifest? {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        let targetURL = directoryURL.appendingPathComponent(SandboxTokens.sessionManifestFileName, isDirectory: false)
        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            return nil
        }
        let data = try Data(contentsOf: targetURL)
        return try decoder.decode(AgentSessionManifest.self, from: data)
    }

    /// Загружает все манифесты сессий из `<sessionsRootURL>`, отсортированные по закреплению (`isPinned`) и времени обновления (`updatedAt` по убыванию).
    public func loadAllManifests() async throws -> [AgentSessionManifest] {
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

    /// Удаляет директорию сессии `<sessionsRootURL>/<sessionID.uuidString>` с диска, если она существует.
    public func deleteSession(sessionID: UUID) async throws {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        guard FileManager.default.fileExists(atPath: directoryURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: directoryURL)
    }

    // MARK: - SessionEventStoring: Append-Only журнал событий по каждому агенту (AC-7)

    /// Кодирует событие в однострочный JSON + `\n` (`SandboxTokens.newlineByte`) и дописывает его
    /// в конец `events-<agentCode>.jsonl` через `FileHandle(forWritingTo:)` + `seekToEnd()` (`O(1) append-only`).
    public func appendEvent(_ event: AgentSessionEvent) async throws {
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
                attributes: [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions]
            )
        }

        let fileHandle = try FileHandle(forWritingTo: fileURL)
        defer { try? fileHandle.close() }
        try fileHandle.seekToEnd()
        try fileHandle.write(contentsOf: encodedLine)
    }

    /// Инкрементально дописывает новое событие или обновляет существующее событие с тем же `event.id` в `events-<agentCode>.jsonl` (`AC-8` Crash-Safe Incremental Persistence).
    public func upsertEvent(_ event: AgentSessionEvent) async throws {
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

    /// Читает и декодирует все непустые строки из индивидуального файла `events-<agentCode>.jsonl` (`AC-7`).
    public func loadEvents(sessionID: UUID, actorTag: AgentActorTag) async throws -> [AgentSessionEvent] {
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

    /// Обрезает журнал событий `events-<agentCode>.jsonl`, удаляя событие `eventID` и все последующие за ним события (`AC-3`).
    /// Перезаписывает файл только событиями ДО этого индекса и возвращает массив удалённых событий.
    @discardableResult
    public func truncateEventsFrom(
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

    /// Атомарно сериализует массив событий `AgentSessionEvent` в формат `JSONL` и перезаписывает файл (`100% DRY`).
    private func writeEventsAtomically(_ events: [AgentSessionEvent], to fileURL: URL) throws {
        var buffer = Data()
        for item in events {
            var line = try encoder.encode(item)
            line.append(SandboxTokens.newlineByte)
            buffer.append(line)
        }
        try buffer.write(to: fileURL, options: .atomic)
    }

    // MARK: - SessionEventStoring: Вынос крупных блобов (> 64 KB)

    /// Делегирует проверку размера и вынос блоба свыше `64 KB` в `SessionBlobStore` (`AC-7`).
    public func offloadBlobIfNeeded(text: String, sessionID: UUID) async throws -> SessionBlobReference? {
        let directoryURL = try ensureSessionDirectory(for: sessionID)
        return try blobStore.offloadIfNeeded(text: text, sessionDirectoryURL: directoryURL)
    }

    /// Загружает полный текст вынесенного блоба (`> 64 KB`) по ссылке `reference` или возвращает `nil`, если файл блоба отсутствует на диске (`AC-5`, `AC-7`).
    public func loadBlobText(reference: SessionBlobReference, sessionID: UUID) async throws -> String? {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        let blobURL = blobStore.blobFileURL(for: reference.sha256Hex, sessionDirectoryURL: directoryURL)
        guard FileManager.default.fileExists(atPath: blobURL.path) else {
            return nil
        }
        return try blobStore.loadBlobText(
            reference: reference,
            sessionDirectoryURL: directoryURL
        )
    }

    // MARK: - Приватные помощники

    private func ensureSessionDirectory(for sessionID: UUID) throws -> URL {
        let directoryURL = sessionsRootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        try SandboxTokens.ensureOwnerOnlyDirectory(at: directoryURL)
        return directoryURL
    }
}
