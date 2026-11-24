// ABOUTME: EngineSandbox/Persistence/SecurityAuditLedgerStore.swift
// ROLE: Append-only JSONL-хранилище аудита безопасности с правами 0o600, ротацией <= 10 МБ и AsyncStream-подпиской.
// BOUNDARIES: Запрещены хранение открытых секретов в событиях, UI-зависимости и блокировки на @MainActor.
// CONTEXT: Модуль EngineSandbox (Persistence) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import CommonFoundation

/// Узкий порт записи событий аудита безопасности.
package protocol SecurityAuditLogging: Sendable {
    func record(_ event: SecurityAuditEvent) async
}

/// Акторное append-only хранилище журнала безопасности (`~/.mcp-coop/audit/security-audit.jsonl`).
package actor SecurityAuditLedgerStore: SecurityAuditLogging {
    package static let shared = SecurityAuditLedgerStore()

    package nonisolated let fileURL: URL
    package nonisolated let maxFileBytes: Int

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let continuations = MutexBox<[UUID: AsyncStream<SecurityAuditEvent>.Continuation]>([:])

    package init(
        fileURL: URL = SandboxTokens.securityAuditFileURL(),
        maxFileBytes: Int = SandboxTokens.securityAuditRotationMaxBytes
    ) {
        self.fileURL = fileURL
        self.maxFileBytes = max(1, maxFileBytes)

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

        let activeContinuations = continuations.read { Array($0.values) }
        for continuation in activeContinuations {
            continuation.yield(event)
        }
    }

    package func loadRecentEvents(
        limit: Int = SandboxTokens.securityAuditDefaultLoadLimit
    ) async -> [SecurityAuditEvent] {
        await Task.yield()
        guard limit > 0, FileManager.default.fileExists(atPath: fileURL.path),
              let fileData = try? Data(contentsOf: fileURL) else {
            return []
        }
        let lineSlices = fileData.split(separator: SandboxTokens.newlineByte, omittingEmptySubsequences: true)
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

    package nonisolated func observeEvents() -> AsyncStream<SecurityAuditEvent> {
        let subscriberID = UUID()
        return AsyncStream(
            SecurityAuditEvent.self,
            bufferingPolicy: .bufferingNewest(SandboxTokens.securityAuditStreamBufferCapacity)
        ) { continuation in
            continuations.withLock { $0[subscriberID] = continuation }
            continuation.onTermination = { [weak self] _ in
                _ = self?.continuations.withLock { $0.removeValue(forKey: subscriberID) }
            }
        }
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
    }
}
