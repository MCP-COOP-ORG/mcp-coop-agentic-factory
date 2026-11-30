// ABOUTME: Domain/ValueObjects/SessionBlobReference.swift
// ROLE: Легковесная ссылка на вынесенный контент-адресуемый блоб крупного текста или данных.
// BOUNDARIES: Запрещены файловые I/O операции и зависимости от хранилища диска.
// CONTEXT: Контент-адресуемая ссылка на крупногабаритные бинарные или текстовые данные, вынесенные из памяти сессии.

import Foundation

/// Легковесная ссылка на крупный текстовый или бинарный объект, вынесенный в блоб-хранилище по SHA-256.
package struct SessionBlobReference: Sendable, Equatable, Hashable, Codable {
    /// Криптографический SHA-256 дайджест содержимого блоба в нижнем регистре (hex).
    package let sha256Hex: String
    /// Оригинальный размер данных в байтах.
    package let byteCount: Int
    /// Короткое превью текста для быстрого отображения без чтения блоба с диска.
    package let previewText: String

    package init(
        sha256Hex: String,
        byteCount: Int,
        previewText: String
    ) {
        self.sha256Hex = sha256Hex
        self.byteCount = max(0, byteCount)
        self.previewText = previewText
    }
}
