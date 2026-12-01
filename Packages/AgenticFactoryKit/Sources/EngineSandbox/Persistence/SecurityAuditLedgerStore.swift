// ABOUTME: EngineSandbox/Persistence/SecurityAuditLedgerStore.swift
// ROLE: Append-only JSONL-хранилище аудита безопасности с правами 0o600, ротацией <= 10 МБ и AsyncStream-подпиской.
// BOUNDARIES: nonisolated; запрещены хранение открытых секретов в событиях, UI-зависимости и блокировки на @MainActor.
// CONTEXT: Реализует SecurityAuditLogging для OutputDLPScrubber, ZeroSecretGatewayService, BrowserSandbox и диагностики безопасности.

package import Domain
package import Foundation

/// Узкий порт записи событий аудита безопасности.
package protocol SecurityAuditLogging: Sendable {
    func record(_ event: SecurityAuditEvent) async
}

/// Акторное append-only хранилище журнала безопасности (`~/.mcp-coop/audit/security-audit.jsonl`).
package actor SecurityAuditLedgerStore: SecurityAuditLogging {
    package nonisolated let fileURL: URL
    package nonisolated let maxFileBytes: Int

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let eventBus: AgentEventBus?

    package init(
        fileURL: URL = SandboxTokens.securityAuditFileURL(),
        maxFileBytes: Int = SandboxTokens.securityAuditRotationMaxBytes,
        eventBus: AgentEventBus? = nil
    ) {
        self.fileURL = fileURL
        self.maxFileBytes = max(1, maxFileBytes)
        self.eventBus = eventBus

        let configuredEncoder = JSONEncoder()
        configuredEncoder.outputFormatting = []
        configuredEncoder.dateEncodingStrategy = .iso8601
        self.encoder = configuredEncoder

        let configuredDecoder = JSONDecoder()
        configuredDecoder.dateDecodingStrategy = .iso8601
        self.decoder = configuredDecoder
    }

    // swiftlint:disable:next async_without_await
    package func record(_ event: SecurityAuditEvent) async {
        do {
            try ensureAuditFileReady()
            try rotateIfNeeded()
            var encodedLine = try encoder.encode(event)
            encodedLine.append(SandboxTokens.newlineByte)

            let handle = try FileHandle(forWritingTo: fileURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: encodedLine)
        } catch {
            // Ошибка записи на диск не должна ронять основной контур исполнения.
        }

        eventBus?.publishSecurityAudit(event)
    }

    package func loadRecentEvents(
        limit: Int = SandboxTokens.securityAuditDefaultLoadLimit
    ) async -> [SecurityAuditEvent] {
        await Task.yield()
        let lineSlices = readAuditLineSlices(limit: limit)
        let tailSlices = lineSlices.suffix(limit)
        var events: [SecurityAuditEvent] = []
        events.reserveCapacity(tailSlices.count)
        for slice in tailSlices {
            if let decoded = try? decoder.decode(SecurityAuditEvent.self, from: Data(slice)) {
                events.append(decoded)
            }
        }
        return events
    }

    /// Загружает последние события строго для указанной сессии (обратный проход с конца файла без вытеснения чужими
    /// сессиями и без подмешивания событий с `sessionID == nil`).
    package func loadRecentEvents(
        forSessionID sessionID: UUID,
        after clearedAfter: Date? = nil,
        limit: Int = SandboxTokens.securityAuditDefaultLoadLimit
    ) async -> [SecurityAuditEvent] {
        await Task.yield()
        let lineSlices = readAuditLineSlices(limit: limit)
        var matchedReversed: [SecurityAuditEvent] = []
        matchedReversed.reserveCapacity(min(limit, lineSlices.count))
        for slice in lineSlices.reversed() {
            guard let decoded = try? decoder.decode(SecurityAuditEvent.self, from: Data(slice)),
                  decoded.sessionID == sessionID else {
                continue
            }
            if let clearedAfter, decoded.timestamp <= clearedAfter {
                continue
            }
            matchedReversed.append(decoded)
            if matchedReversed.count >= limit {
                break
            }
        }
        return matchedReversed.reversed()
    }

    private func readAuditLineSlices(limit: Int) -> [Data.SubSequence] {
        guard limit > 0, FileManager.default.fileExists(atPath: fileURL.path),
              let fileData = try? Data(contentsOf: fileURL) else {
            return []
        }
        return fileData.split(separator: SandboxTokens.newlineByte, omittingEmptySubsequences: true)
    }

    private func ensureAuditFileReady() throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        try SandboxTokens.ensureOwnerOnlyDirectory(at: directoryURL)
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: fileURL.path) {
            _ = fileManager.createFile(
                atPath: fileURL.path,
                contents: nil,
                attributes: [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions]
            )
        } else {
            try? fileManager.setAttributes(
                [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions],
                ofItemAtPath: fileURL.path
            )
        }
    }

    private func rotateIfNeeded() throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: fileURL.path) else { return }
        let attributes = try fileManager.attributesOfItem(atPath: fileURL.path)
        let currentSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard currentSize >= maxFileBytes else { return }

        let stamp = Int(Date().timeIntervalSince1970)
        let rotatedName = "\(SandboxTokens.securityAuditRotatedFilePrefix)\(stamp).\(SandboxTokens.jsonlFileExtension)"
        let rotatedURL = fileURL.deletingLastPathComponent().appendingPathComponent(rotatedName, isDirectory: false)
        if fileManager.fileExists(atPath: rotatedURL.path) {
            try? fileManager.removeItem(at: rotatedURL)
        }
        try fileManager.moveItem(at: fileURL, to: rotatedURL)
        _ = fileManager.createFile(
            atPath: fileURL.path,
            contents: nil,
            attributes: [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions]
        )
        pruneOldRotatedArchives(in: fileURL.deletingLastPathComponent(), using: fileManager)
    }

    private func pruneOldRotatedArchives(in directoryURL: URL, using fileManager: FileManager) {
        guard let entries = try? fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let rotatedFiles = entries.filter { url in
            let name = url.lastPathComponent
            return name.hasPrefix(SandboxTokens.securityAuditRotatedFilePrefix)
                && name.hasSuffix(".\(SandboxTokens.jsonlFileExtension)")
        }
        guard rotatedFiles.count > SandboxTokens.securityAuditMaxRotatedArchives else { return }
        let sortedNewestFirst = rotatedFiles.sorted { lhs, rhs in
            let lhsDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                ?? .distantPast
            let rhsDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                ?? .distantPast
            if lhsDate != rhsDate {
                return lhsDate > rhsDate
            }
            return lhs.lastPathComponent > rhs.lastPathComponent
        }
        for obsoleteURL in sortedNewestFirst.dropFirst(SandboxTokens.securityAuditMaxRotatedArchives) {
            try? fileManager.removeItem(at: obsoleteURL)
        }
    }
}
