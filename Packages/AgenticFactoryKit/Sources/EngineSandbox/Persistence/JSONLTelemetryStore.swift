// ABOUTME: EngineSandbox/Persistence/JSONLTelemetryStore.swift
// ROLE: Акторное хранилище телеметрии расхода токенов с двойной записью в сессионный JSONL и глобальный token-ledger.jsonl.
// BOUNDARIES: nonisolated; запрещены вычисления агрегатов для UI-витрины и зависимости от @MainActor/AppStrings.
// CONTEXT: Персистит шаговые записи AgentTelemetryStepRecord для аналитики расходов и дашборда телеметрии через порты AppComposition.

package import Domain
package import Foundation

/// Акторное персистентное хранилище телеметрии токенов с двойной записью (per-session и глобальный
/// `token-ledger.jsonl`).
package actor JSONLTelemetryStore {
    private enum LedgerTokens {
        static let archiveFileName = "token-ledger.prev.jsonl"
    }

    package nonisolated let sessionsRootURL: URL
    package nonisolated let telemetryRootURL: URL
    package nonisolated let maxGlobalLedgerBytes: Int

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    package init(
        sessionsRootURL: URL? = nil,
        telemetryRootURL: URL? = nil,
        maxGlobalLedgerBytes: Int = SandboxTokens.globalTelemetryLedgerMaxBytes
    ) {
        self.sessionsRootURL = sessionsRootURL ?? SandboxTokens.sessionsRootURL()
        self.telemetryRootURL = telemetryRootURL ?? SandboxTokens.telemetryRootURL()
        self.maxGlobalLedgerBytes = max(1, maxGlobalLedgerBytes)

        let configuredEncoder = JSONEncoder()
        configuredEncoder.outputFormatting = [.sortedKeys]
        configuredEncoder.dateEncodingStrategy = .iso8601
        self.encoder = configuredEncoder

        let configuredDecoder = JSONDecoder()
        configuredDecoder.dateDecodingStrategy = .iso8601
        self.decoder = configuredDecoder
    }

    package nonisolated func sessionTelemetryFileURL(for sessionID: UUID, agentActor: AgentActorTag) -> URL {
        sessionsRootURL
            .appendingPathComponent(sessionID.uuidString, isDirectory: true)
            .appendingPathComponent(SandboxTokens.sessionTelemetryFileName(for: agentActor), isDirectory: false)
    }

    package nonisolated func globalTelemetryLedgerFileURL() -> URL {
        telemetryRootURL
            .appendingPathComponent(SandboxTokens.telemetryGlobalLedgerFileName, isDirectory: false)
    }

    // swiftlint:disable:next async_without_await
    package func appendStepRecord(_ record: AgentTelemetryStepRecord) async throws {
        var encodedLine = try encoder.encode(record)
        encodedLine.append(SandboxTokens.newlineByte)

        let sessionDirURL = sessionsRootURL.appendingPathComponent(record.sessionID.uuidString, isDirectory: true)
        let sessionFileURL = sessionDirURL.appendingPathComponent(
            SandboxTokens.sessionTelemetryFileName(for: record.agentActor),
            isDirectory: false
        )
        try appendLine(encodedLine, to: sessionFileURL, inDirectory: sessionDirURL)

        let ledgerFileURL = globalTelemetryLedgerFileURL()
        try rotateGlobalLedgerIfNeeded(at: ledgerFileURL)
        try appendLine(encodedLine, to: ledgerFileURL, inDirectory: telemetryRootURL)
    }

    // swiftlint:disable async_without_await
    package func loadStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag
    ) async throws -> [AgentTelemetryStepRecord] {
        // swiftlint:enable async_without_await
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

    package func truncateStepRecords(
        sessionID: UUID,
        agentActor: AgentActorTag,
        removingTurnIDs: Set<UUID>
    ) async throws {
        guard !removingTurnIDs.isEmpty else { return }

        let sessionFileURL = sessionTelemetryFileURL(for: sessionID, agentActor: agentActor)
        if FileManager.default.fileExists(atPath: sessionFileURL.path) {
            let existingRecords = try await loadStepRecords(sessionID: sessionID, agentActor: agentActor)
            let retainedRecords = existingRecords.filter { !removingTurnIDs.contains($0.turnID) }
            try writeRecordsAtomically(retainedRecords, to: sessionFileURL)
        }

        try truncateGlobalLedger(
            sessionID: sessionID,
            agentActor: agentActor,
            removingTurnIDs: removingTurnIDs
        )
    }

    // MARK: - Приватные помощники файлового I/O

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
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: fileURL)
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
            if let record = try? decoder.decode(AgentTelemetryStepRecord.self, from: lineData),
               record.sessionID == sessionID,
               record.agentActor == agentActor,
               removingTurnIDs.contains(record.turnID) {
                continue
            }
            retainedData.append(lineData)
            retainedData.append(SandboxTokens.newlineByte)
        }

        try retainedData.write(to: ledgerFileURL, options: .atomic)
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: ledgerFileURL)
    }

    private func rotateGlobalLedgerIfNeeded(at ledgerFileURL: URL) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: ledgerFileURL.path) else { return }
        let attributes = try fileManager.attributesOfItem(atPath: ledgerFileURL.path)
        let currentSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard currentSize >= maxGlobalLedgerBytes else { return }

        let archiveURL = telemetryRootURL.appendingPathComponent(LedgerTokens.archiveFileName, isDirectory: false)
        if fileManager.fileExists(atPath: archiveURL.path) {
            try? fileManager.removeItem(at: archiveURL)
        }
        try fileManager.moveItem(at: ledgerFileURL, to: archiveURL)
        _ = fileManager.createFile(
            atPath: ledgerFileURL.path,
            contents: nil,
            attributes: [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions]
        )
    }
}
