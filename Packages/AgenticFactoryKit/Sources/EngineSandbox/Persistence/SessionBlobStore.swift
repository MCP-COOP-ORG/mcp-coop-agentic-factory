// ABOUTME: EngineSandbox/Persistence/SessionBlobStore.swift
// ROLE: Контентно-адресуемое хранилище крупных текстовых блобов (> 64 KB) с проверкой целостности SHA256Digest.
// BOUNDARIES: nonisolated; запрещены дублирование алгоритмов хеширования CryptoKit и хранение сырых событий JSONL.
// CONTEXT: Выгружает и валидирует крупные полезные нагрузки по SHA-256 для JSONLSessionEventStore в каталоге сессии.

package import Domain
package import Foundation
import CommonFoundation

/// Ошибки целостности контентно-адресуемого хранилища блобов (`blobs/<sha256>.blob`).
package enum SessionBlobStoreError: Error, Sendable, Equatable {
    case digestMismatch(expectedSHA256: String, actualSHA256: String)
    case invalidUTF8Payload(sha256Hex: String)
    case invalidDigestFormat(sha256Hex: String)
}

/// Сервис выноса крупных полезных нагрузок (`> SandboxTokens.inlineBlobThresholdBytes`) в файлы `blobs/<sha256>.blob`.
package struct SessionBlobStore: Sendable {
    package let thresholdBytes: Int

    package init(thresholdBytes: Int = SandboxTokens.inlineBlobThresholdBytes) {
        self.thresholdBytes = max(0, thresholdBytes)
    }

    /// При превышении `thresholdBytes` атомарно сохраняет `<sha256>.blob` в папке с правами `0o700` и возвращает
    /// `SessionBlobReference`.
    package func offloadIfNeeded(
        text: String,
        sessionDirectoryURL: URL
    ) throws -> SessionBlobReference? {
        let data = Data(text.utf8)
        guard data.count > thresholdBytes else {
            return nil
        }

        let digest = SHA256Digest.hex(for: data)
        let blobsDirURL = blobsDirectoryURL(in: sessionDirectoryURL)
        try SandboxTokens.ensureOwnerOnlyDirectory(at: blobsDirURL)

        let targetURL = try blobFileURL(for: digest, sessionDirectoryURL: sessionDirectoryURL)
        try data.write(to: targetURL, options: .atomic)
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: targetURL)

        let preview = String(text.prefix(SandboxTokens.previewMaxCharacters))
        return SessionBlobReference(
            sha256Hex: digest,
            byteCount: data.count,
            previewText: preview
        )
    }

    /// Читает блоб с диска, верифицирует `SHA-256` дайджест и возвращает UTF-8 строку.
    package func loadBlobText(
        reference: SessionBlobReference,
        sessionDirectoryURL: URL
    ) throws -> String {
        let targetURL = try blobFileURL(for: reference.sha256Hex, sessionDirectoryURL: sessionDirectoryURL)
        let data = try Data(contentsOf: targetURL)
        let actualDigest = SHA256Digest.hex(for: data)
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

    package func blobsDirectoryURL(in sessionDirectoryURL: URL) -> URL {
        sessionDirectoryURL.appendingPathComponent(SandboxTokens.blobsFolderName, isDirectory: true)
    }

    package func blobFileURL(for sha256Hex: String, sessionDirectoryURL: URL) throws -> URL {
        let normalized = sha256Hex.lowercased()
        guard Self.isValidSHA256Hex(normalized) else {
            throw SessionBlobStoreError.invalidDigestFormat(sha256Hex: sha256Hex)
        }
        return blobsDirectoryURL(in: sessionDirectoryURL)
            .appendingPathComponent(normalized, isDirectory: false)
            .appendingPathExtension(SandboxTokens.blobFileExtension)
    }

    package static func isValidSHA256Hex(_ sha256Hex: String) -> Bool {
        sha256Hex.count == AgentCacheTokens.sha256HexLength
            && sha256Hex.allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}
