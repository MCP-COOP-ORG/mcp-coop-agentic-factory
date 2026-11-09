//
//  JSONLTelemetryStore.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/SessionStore
//  Акторное персистентное хранилище телеметрии расхода токенов с двойной записью (per-session JSONL и глобальный token-ledger.jsonl) (SDD AC-5, AC-6 / Actor Isolation / Clean Architecture / DIP / Sendable)
//

import Foundation

/// Акторное персистентное хранилище телеметрии токенов (`SDD AC-5, AC-6`).
/// Выполняет двойную запись каждого завершённого шага вызова LLM:
/// 1. В сессионный изолированный файл `<sessionsRootURL>/<sessionID>/telemetry-<agentCode>.jsonl` с правами `0o600`.
/// 2. В глобальный кросс-сессионный аналитический журнал `<telemetryRootURL>/token-ledger.jsonl` с правами `0o600`.
public actor JSONLTelemetryStore: SessionTelemetryStoring {
    // MARK: - Зависимости и конфигурация

    /// Корневая директория всех сессий (`~/.mcp-coop/sessions` по умолчанию).
    nonisolated public let sessionsRootURL: URL
    /// Корневая директория глобальной телеметрии (`~/.mcp-coop/telemetry` по умолчанию).
    nonisolated public let telemetryRootURL: URL

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(
        sessionsRootURL: URL? = nil,
        telemetryRootURL: URL? = nil
    ) {
        self.sessionsRootURL = sessionsRootURL ?? SandboxTokens.defaultSessionsRootDirectoryURL()
        self.telemetryRootURL = telemetryRootURL ?? SandboxTokens.defaultTelemetryRootDirectoryURL()

        let configuredEncoder = JSONEncoder()
        configuredEncoder.outputFormatting = [.sortedKeys]
        configuredEncoder.dateEncodingStrategy = .iso8601
        self.encoder = configuredEncoder

        let configuredDecoder = JSONDecoder()
        configuredDecoder.dateDecodingStrategy = .iso8601
        self.decoder = configuredDecoder
    }

    // MARK: - Канонические пути файлов телеметрии

    /// Возвращает URL сессионного файла телеметрии агента `<sessionsRootURL>/<sessionID>/telemetry-<agentCode>.jsonl`.
    nonisolated public func sessionTelemetryFileURL(for sessionID: UUID, agentActor: AgentActorTag) -> URL {
        sessionsRootURL
            .appendingPathComponent(sessionID.uuidString, isDirectory: true)
            .appendingPathComponent(SandboxTokens.sessionTelemetryFileName(for: agentActor), isDirectory: false)
    }

    /// Возвращает URL глобального аналитического журнала `<telemetryRootURL>/token-ledger.jsonl`.
    nonisolated public func globalTelemetryLedgerFileURL() -> URL {
        telemetryRootURL
            .appendingPathComponent(SandboxTokens.telemetryGlobalLedgerFileName, isDirectory: false)
    }

    // MARK: - SessionTelemetryStoring

    /// Атомарно дописывает запись шага телеметрии в сессионный JSONL-файл агента и глобальный аналитический `token-ledger.jsonl`.
    public func appendStepRecord(_ record: AgentTelemetryStepRecord) async throws {
        var encodedLine = try encoder.encode(record)
        encodedLine.append(SandboxTokens.newlineByte)

        // 1. Запись в индивидуальный сессионный файл агента
        let sessionDirURL = sessionsRootURL.appendingPathComponent(record.sessionID.uuidString, isDirectory: true)
        let sessionFileURL = sessionDirURL.appendingPathComponent(
            SandboxTokens.sessionTelemetryFileName(for: record.agentActor),
            isDirectory: false
        )
        try appendLine(encodedLine, to: sessionFileURL, inDirectory: sessionDirURL)

        // 2. Запись в сквозной глобальный аналитический журнал
        let ledgerFileURL = globalTelemetryLedgerFileURL()
        try appendLine(encodedLine, to: ledgerFileURL, inDirectory: telemetryRootURL)
    }

    /// Загружает все сохранённые записи шагов телеметрии указанного агента в рамках сессии.
    public func loadStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag
    ) async throws -> [AgentTelemetryStepRecord] {
        let fileURL = sessionTelemetryFileURL(for: sessionID, agentActor: agentActor)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }

        let fileData = try Data(contentsOf: fileURL)
        let lineSlices = fileData.split(separator: SandboxTokens.newlineByte, omittingEmptySubsequences: true)
        return try lineSlices.map { slice in
            try decoder.decode(AgentTelemetryStepRecord.self, from: Data(slice))
        }
    }

    /// Удаляет записи телеметрии по списку откаченных `turnID` при выполнении `Undo` из сессионного файла и глобального журнала.
    public func truncateStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag,
        removingTurnIDs: Set<UUID>
    ) async throws {
        guard !removingTurnIDs.isEmpty else { return }

        // 1. Фильтрация и перезапись сессионного файла агента
        let sessionFileURL = sessionTelemetryFileURL(for: sessionID, agentActor: agentActor)
        if FileManager.default.fileExists(atPath: sessionFileURL.path) {
            let existingRecords = try await loadStepRecords(sessionID: sessionID, agentActor: agentActor)
            let retainedRecords = existingRecords.filter { !removingTurnIDs.contains($0.turnID) }
            try writeRecordsAtomically(retainedRecords, to: sessionFileURL)
        }

        // 2. Фильтрация и перезапись глобального аналитического журнала
        try truncateGlobalLedger(
            sessionID: sessionID,
            agentActor: agentActor,
            removingTurnIDs: removingTurnIDs
        )
    }

    // MARK: - Вспомогательные приватные методы работы с файловой системой

    private func appendLine(_ lineData: Data, to fileURL: URL, inDirectory directoryURL: URL) throws {
        try SandboxTokens.ensureOwnerOnlyDirectory(at: directoryURL)

        if !FileManager.default.fileExists(atPath: fileURL.path) {
            let created = FileManager.default.createFile(
                atPath: fileURL.path,
                contents: nil,
                attributes: [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions]
            )
            if !created {
                throw CocoaError(.fileWriteUnknown)
            }
        }

        let fileHandle = try FileHandle(forWritingTo: fileURL)
        defer { try? fileHandle.close() }
        try fileHandle.seekToEnd()
        try fileHandle.write(contentsOf: lineData)
    }

    private func writeRecordsAtomically(_ records: [AgentTelemetryStepRecord], to fileURL: URL) throws {
        var data = Data()
        for record in records {
            var line = try encoder.encode(record)
            line.append(SandboxTokens.newlineByte)
            data.append(line)
        }
        try data.write(to: fileURL, options: .atomic)
        try? SandboxTokens.ensureOwnerOnlyFilePermissions(at: fileURL)
    }

    private func truncateGlobalLedger(
        sessionID: UUID,
        agentActor: AgentActorTag,
        removingTurnIDs: Set<UUID>
    ) throws {
        let ledgerFileURL = globalTelemetryLedgerFileURL()
        guard FileManager.default.fileExists(atPath: ledgerFileURL.path) else { return }

        let fileData = try Data(contentsOf: ledgerFileURL)
        let slices = fileData.split(separator: SandboxTokens.newlineByte, omittingEmptySubsequences: true)
        var retainedData = Data()

        for slice in slices {
            let lineData = Data(slice)
            if let record = try? decoder.decode(AgentTelemetryStepRecord.self, from: lineData) {
                if record.sessionID == sessionID && record.agentActor == agentActor && removingTurnIDs.contains(record.turnID) {
                    continue
                }
            }
            retainedData.append(lineData)
            retainedData.append(SandboxTokens.newlineByte)
        }

        try retainedData.write(to: ledgerFileURL, options: .atomic)
        try? SandboxTokens.ensureOwnerOnlyFilePermissions(at: ledgerFileURL)
    }
}
