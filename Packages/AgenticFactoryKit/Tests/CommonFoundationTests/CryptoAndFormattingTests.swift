// ABOUTME: CommonFoundationTests/CryptoAndFormattingTests.swift
// ROLE: Модульные тесты криптографического дайджеста SHA256Digest и платформо-независимых форматтеров метрик MetricFormatters.
// BOUNDARIES: Запрещено обращаться к UI-бандлам, AppStrings, локализации и устаревшему XCTest.
// CONTEXT: .context/entities/modules/mod-domain.md

import CommonFoundation
import Foundation
import Testing

@Suite("SHA256Digest Verification & Determinism")
struct SHA256DigestTests {
    @Test
    func `Совпадает с каноническими эталонными векторами SHA-256`() {
        let emptyHex = SHA256Digest.hex(for: "")
        #expect(emptyHex == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")

        let abcHex = SHA256Digest.hex(for: "abc")
        #expect(abcHex == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test
    func `Обеспечивает консистентность между перегрузками String, Data и [UInt8]`() {
        let text = "AgenticFactoryKit 2026 Core"
        let data = Data(text.utf8)
        let bytes = Array(data)

        let stringHex = SHA256Digest.hex(for: text)
        let dataHex = SHA256Digest.hex(for: data)
        let bytesHex = SHA256Digest.hex(for: bytes)

        #expect(stringHex == dataHex)
        #expect(dataHex == bytesHex)
        #expect(stringHex.count == SHA256DigestTokens.fullDigestLength)
    }

    @Test
    func `Генерирует префиксы shortHex с корректным усечением и защитой границ`() {
        let text = "sample_test_string"
        let fullHex = SHA256Digest.hex(for: text)

        let defaultShort = SHA256Digest.shortHex(for: text)
        #expect(defaultShort.count == SHA256DigestTokens.shortDigestLength)
        #expect(fullHex.hasPrefix(defaultShort))

        let customShort = SHA256Digest.shortHex(for: text, length: 8)
        #expect(customShort.count == 8)
        #expect(fullHex.hasPrefix(customShort))

        let clampedOversize = SHA256Digest.shortHex(for: text, length: 100)
        #expect(clampedOversize == fullHex)

        let clampedZero = SHA256Digest.shortHex(for: text, length: 0)
        #expect(clampedZero.count == 1)

        let dataShort = SHA256Digest.shortHex(for: Data(text.utf8), length: 12)
        #expect(dataShort == defaultShort)
    }

    @Test
    func `Верифицирует дайджесты без учёта регистра символов`() {
        let data = Data("test_payload".utf8)
        let lowerHex = SHA256Digest.hex(for: data)
        let upperHex = lowerHex.uppercased()

        #expect(SHA256Digest.verify(data: data, expectedHex: lowerHex))
        #expect(SHA256Digest.verify(data: data, expectedHex: upperHex))
        #expect(!SHA256Digest.verify(
            data: data,
            expectedHex: "0000000000000000000000000000000000000000000000000000000000000000"
        ))
    }

    @Test
    func `Хеширует и верифицирует содержимое файла по URL`() throws {
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent("sha256_test_\(UUID().uuidString).txt")
        let content = "File content to hash for verification."
        try content.write(to: fileURL, atomically: true, encoding: .utf8)

        defer {
            try? FileManager.default.removeItem(at: fileURL)
        }

        let computedHex = try SHA256Digest.hex(forFileAt: fileURL)
        let expectedHex = SHA256Digest.hex(for: content)
        #expect(computedHex == expectedHex)

        let isValid = try SHA256Digest.verify(fileAt: fileURL, expectedHex: expectedHex)
        #expect(isValid)
    }
}

@Suite("MetricFormatters Boundary & Pure Formatting")
struct MetricFormattersTests {
    @Test
    func `Форматирует размер в байтах в человекочитаемые единицы B, KB, MB, GB`() {
        #expect(MetricFormatters.formatByteCount(0) == "0 B")
        #expect(MetricFormatters.formatByteCount(512) == "512 B")
        #expect(MetricFormatters.formatByteCount(1024) == "1.0 KB")
        #expect(MetricFormatters.formatByteCount(1536) == "1.5 KB")
        #expect(MetricFormatters.formatByteCount(1_048_576) == "1.0 MB")
        #expect(MetricFormatters.formatByteCount(2_684_354_560) == "2.5 GB")
        #expect(MetricFormatters.formatByteCount(-100) == "0 B")
    }

    @Test
    func `Форматирует число токенов в компактный вид (K, M)`() {
        #expect(MetricFormatters.formatCompactTokens(0) == "0")
        #expect(MetricFormatters.formatCompactTokens(420) == "420")
        #expect(MetricFormatters.formatCompactTokens(999) == "999")
        #expect(MetricFormatters.formatCompactTokens(1000) == "1.0K")
        #expect(MetricFormatters.formatCompactTokens(1450) == "1.5K")
        #expect(MetricFormatters.formatCompactTokens(24000) == "24.0K")
        #expect(MetricFormatters.formatCompactTokens(1_200_000) == "1.2M")
        #expect(MetricFormatters.formatCompactTokens(-10) == "0")
    }

    @Test
    func `Форматирует лимиты и квоты компактно без лишнего нуля после запятой`() {
        #expect(MetricFormatters.formatCompactCount(0) == "0")
        #expect(MetricFormatters.formatCompactCount(100) == "100")
        #expect(MetricFormatters.formatCompactCount(1000) == "1K")
        #expect(MetricFormatters.formatCompactCount(1500) == "1.5K")
        #expect(MetricFormatters.formatCompactCount(200_000) == "200K")
        #expect(MetricFormatters.formatCompactCount(1_000_000) == "1M")
        #expect(MetricFormatters.formatCompactCount(1_200_000) == "1.2M")
        #expect(MetricFormatters.formatCompactCount(-5) == "0")
    }

    @Test
    func `Форматирует кэшированные токены с процентом попадания`() {
        #expect(MetricFormatters.formatCachedTokens(cached: 0, totalInput: 0) == "0 (0%)")
        #expect(MetricFormatters.formatCachedTokens(cached: 760, totalInput: 1000) == "760 (76%)")
        #expect(MetricFormatters.formatCachedTokens(cached: 1500, totalInput: 2000) == "1.5K (75%)")
        #expect(MetricFormatters.formatCachedTokens(cached: 0, totalInput: 500) == "0 (0%)")
        #expect(MetricFormatters.formatCachedTokens(cached: -10, totalInput: -20) == "0 (0%)")
    }

    @Test
    func `Форматирует длительность в миллисекундах и секундах`() {
        #expect(MetricFormatters.formatDuration(milliseconds: 0) == "0s")
        #expect(MetricFormatters.formatDuration(milliseconds: 420) == "420ms")
        #expect(MetricFormatters.formatDuration(milliseconds: 999) == "999ms")
        #expect(MetricFormatters.formatDuration(milliseconds: 1000) == "1.0s")
        #expect(MetricFormatters.formatDuration(milliseconds: 1800) == "1.8s")
        #expect(MetricFormatters.formatDuration(milliseconds: -50) == "0s")
    }

    @Test
    func `Форматирует скорость генерации токенов в секунду`() {
        #expect(MetricFormatters.formatTokensPerSecond(outputTokens: 0, durationMilliseconds: 1000) == "0 tok/s")
        #expect(MetricFormatters.formatTokensPerSecond(outputTokens: 100, durationMilliseconds: 0) == "0 tok/s")
        #expect(MetricFormatters.formatTokensPerSecond(outputTokens: 100, durationMilliseconds: 2000) == "50.0 tok/s")
        #expect(MetricFormatters.formatTokensPerSecond(outputTokens: 75, durationMilliseconds: 1500) == "50.0 tok/s")
    }

    @Test
    func `Выполняет взаимно-однозначный round-trip для дат в формате ISO-8601`() throws {
        let originalDate = Date(timeIntervalSince1970: 1_700_000_000)
        let formattedString = MetricFormatters.formatISO8601Date(originalDate)
        let parsedDate = try #require(MetricFormatters.parseISO8601Date(formattedString))
        #expect(abs(parsedDate.timeIntervalSince(originalDate)) < 1.0)
    }
}
