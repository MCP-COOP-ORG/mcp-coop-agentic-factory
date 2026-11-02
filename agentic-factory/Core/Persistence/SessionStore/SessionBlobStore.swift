//
//  SessionBlobStore.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/SessionStore
//  Контентно-адресуемое хранилище крупных текстовых блобов (> 64 KB) на базе SHA-256 для разгрузки JSONL-журналов сессий с верификацией целостности при чтении (AC-7 / CryptoKit / Sendable / Zero Magic)
//

import Foundation

// MARK: - Ошибки верификации и чтения блобов сессии (AC-7)

/// Ошибки целостности контентно-адресуемого хранилища блобов (`blobs/<sha256>.blob`).
nonisolated public enum SessionBlobStoreError: Error, Sendable, Equatable {
    /// Контрольная сумма `SHA-256` прочитанного с диска файла не совпадает с ожидаемой ссылкой `SessionBlobReference`.
    case digestMismatch(expectedSHA256: String, actualSHA256: String)
    /// Содержимое блоба повреждено и не может быть декодировано как валидная строка `UTF-8`.
    case invalidUTF8Payload(sha256Hex: String)
}

// MARK: - Хранилище крупных блобов сессии (AC-7: Blob Offloading > 64 KB)

/// Сервис выноса крупных полезных нагрузок (`> SandboxTokens.inlineBlobThresholdBytes`)
/// в индивидуальные файлы `Sessions/<SessionUUID>/blobs/<sha256>.blob` (`AC-7`),
/// чтобы строки журнала `events-<agentCode>.jsonl` оставались компактными.
nonisolated public struct SessionBlobStore: Sendable {
    /// Порог в байтах (`64 KB` по умолчанию), превышение которого запускает сохранение текста в `.blob`.
    public let thresholdBytes: Int

    public init(thresholdBytes: Int = SandboxTokens.inlineBlobThresholdBytes) {
        self.thresholdBytes = max(0, thresholdBytes)
    }

    // MARK: - Выгрузка и загрузка блобов

    /// Проверяет размер UTF-8 представления `text`: если он не превышает `thresholdBytes`, возвращает `nil`.
    /// Если превышает — создаёт директорию `blobs` с правами `0o700`, атомарно записывает `<sha256>.blob`
    /// и возвращает `SessionBlobReference` с превью первых `SandboxTokens.previewMaxCharacters` символов (`AC-7`).
    public func offloadIfNeeded(
        text: String,
        sessionDirectoryURL: URL
    ) throws -> SessionBlobReference? {
        let data = Data(text.utf8)
        guard data.count > thresholdBytes else {
            return nil
        }

        let digest = SandboxTokens.sha256Hex(for: data)
        let blobsDirURL = blobsDirectoryURL(in: sessionDirectoryURL)
        try SandboxTokens.ensureOwnerOnlyDirectory(at: blobsDirURL)

        let targetURL = blobFileURL(for: digest, sessionDirectoryURL: sessionDirectoryURL)
        try data.write(to: targetURL, options: .atomic)

        let preview = String(text.prefix(SandboxTokens.previewMaxCharacters))
        return SessionBlobReference(
            sha256Hex: digest,
            byteCount: data.count,
            previewText: preview
        )
    }

    /// Читает блоб с диска по ссылке `reference`, проверяет совпадение `SHA-256` дайджеста и возвращает исходный текст (`AC-7`).
    public func loadBlobText(
        reference: SessionBlobReference,
        sessionDirectoryURL: URL
    ) throws -> String {
        let targetURL = blobFileURL(for: reference.sha256Hex, sessionDirectoryURL: sessionDirectoryURL)
        let data = try Data(contentsOf: targetURL)
        let actualDigest = SandboxTokens.sha256Hex(for: data)
        let expectedDigest = reference.sha256Hex.lowercased()

        guard actualDigest == expectedDigest else {
            throw SessionBlobStoreError.digestMismatch(
                expectedSHA256: expectedDigest,
                actualSHA256: actualDigest
            )
        }

        guard let decodedText = String(data: data, encoding: .utf8) else {
            throw SessionBlobStoreError.invalidUTF8Payload(sha256Hex: expectedDigest)
        }
        return decodedText
    }

    // MARK: - Пути к блобам сессии

    /// Возвращает URL поддиректории `blobs` внутри директории сессии.
    public func blobsDirectoryURL(in sessionDirectoryURL: URL) -> URL {
        sessionDirectoryURL.appendingPathComponent(SandboxTokens.blobsFolderName, isDirectory: true)
    }

    /// Возвращает URL конкретного файла `<sha256Hex>.blob` внутри директории сессии.
    public func blobFileURL(for sha256Hex: String, sessionDirectoryURL: URL) -> URL {
        blobsDirectoryURL(in: sessionDirectoryURL)
            .appendingPathComponent(sha256Hex.lowercased(), isDirectory: false)
            .appendingPathExtension(SandboxTokens.blobFileExtension)
    }
}
