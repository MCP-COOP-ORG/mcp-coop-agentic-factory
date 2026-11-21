// ABOUTME: CommonFoundation/Crypto/SHA256Digest.swift
// ROLE: Единый канонический вычислитель SHA-256 хешей для строк, бинарных данных и локальных файлов.
// BOUNDARIES: Запрещено дублировать алгоритмы хеширования и использовать нетипизированные магические числа длины дайджеста.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation
import CryptoKit

/// Канонические синтаксические токены и константы алгоритма SHA-256.
package enum SHA256DigestTokens: Sendable {
    package static let hexCharactersPerByte: Int = 2
    // periphery:ignore
    package static let fullDigestLength: Int = 64
    package static let shortDigestLength: Int = 12
    package static let highNibbleShift: UInt8 = 4
    package static let lowNibbleMask: UInt8 = 0x0F
    package static let hexDigits: [Character] = [
        "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f"
    ]
}

/// Высокопроизводительный единый калькулятор криптографических SHA-256 дайджестов в нижнем регистре.
package enum SHA256Digest: Sendable {
    /// Вычисляет полный 64-символьный шестнадцатеричный `SHA-256` хеш для бинарных данных `Data`.
    package static func hex(for data: Data) -> String {
        formatDigest(SHA256.hash(data: data))
    }

    /// Вычисляет полный 64-символьный шестнадцатеричный `SHA-256` хеш для UTF-8 строки.
    package static func hex(for text: String) -> String {
        hex(for: Data(text.utf8))
    }

    /// Вычисляет полный 64-символьный шестнадцатеричный `SHA-256` хеш для массива байтов `[UInt8]`.
    package static func hex(for bytes: [UInt8]) -> String {
        // Валидный сырой буфер существует только внутри синхронного замыкания `withUnsafeBytes`.
        bytes.withUnsafeBytes { rawBuffer in
            formatDigest(unsafe SHA256.hash(data: rawBuffer))
        }
    }

    private static func formatDigest(_ digest: SHA256.Digest) -> String {
        var characters: [Character] = []
        characters.reserveCapacity(SHA256.byteCount * SHA256DigestTokens.hexCharactersPerByte)
        for byte in digest {
            let highIndex = Int(byte >> SHA256DigestTokens.highNibbleShift)
            let lowIndex = Int(byte & SHA256DigestTokens.lowNibbleMask)
            characters.append(SHA256DigestTokens.hexDigits[highIndex])
            characters.append(SHA256DigestTokens.hexDigits[lowIndex])
        }
        return String(characters)
    }

    /// Возвращает короткий префикс `SHA-256` хеша (по умолчанию 12 символов) для логов, паспортов и кэшей.
    package static func shortHex(
        for text: String,
        length: Int = SHA256DigestTokens.shortDigestLength
    ) -> String {
        let full = hex(for: text)
        let safeLength = min(full.count, max(1, length))
        return String(full.prefix(safeLength))
    }

    /// Возвращает короткий префикс `SHA-256` хеша (по умолчанию 12 символов) для бинарных данных.
    // periphery:ignore
    package static func shortHex(
        for data: Data,
        length: Int = SHA256DigestTokens.shortDigestLength
    ) -> String {
        let full = hex(for: data)
        let safeLength = min(full.count, max(1, length))
        return String(full.prefix(safeLength))
    }

    /// Вычисляет шестнадцатеричный `SHA-256` хеш содержимого файла по указанному URL с использованием `mappedIfSafe`.
    package static func hex(forFileAt fileURL: URL) throws -> String {
        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        return hex(for: data)
    }

    /// Проверяет совпадение фактического хеша данных с ожидаемым шестнадцатеричным дайджестом без учёта регистра.
    // periphery:ignore
    package static func verify(data: Data, expectedHex: String) -> Bool {
        let actual = hex(for: data)
        return actual.caseInsensitiveCompare(expectedHex) == .orderedSame
    }

    /// Проверяет совпадение фактического хеша файла с ожидаемым дайджестом.
    // periphery:ignore
    package static func verify(fileAt fileURL: URL, expectedHex: String) throws -> Bool {
        let actual = try hex(forFileAt: fileURL)
        return actual.caseInsensitiveCompare(expectedHex) == .orderedSame
    }
}
