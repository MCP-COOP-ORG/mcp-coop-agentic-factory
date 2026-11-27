// ABOUTME: EngineSandboxTests/ModelDailyQuotaStoreTests.swift
// ROLE: Юнит-тесты персистентного суточного хранилища квот RPD (инкремент, UTC rollover, ручной сброс, конкурентность).
// BOUNDARIES: Запрещены @MainActor, сетевые запросы и запись в реальный пользовательский профиль ~/.mcp-coop.
// CONTEXT: Тестовый сьют EngineSandboxTests для проверки ModelDailyQuotaStore.

import Darwin
import Domain
import EngineSandbox
import Foundation
import Testing

@Suite("ModelDailyQuotaStore Persistent UTC RPD Counter Tests")
struct ModelDailyQuotaStoreTests {
    private enum Fixtures {
        static let tempDirPrefix = "afkit-daily-quota-tests-"
        static let permissionMask: mode_t = 0o777
        static let ownerOnlyFileMode: mode_t = 0o600
    }

    private static func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Fixtures.tempDirPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func utcDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int = 0
    ) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return try #require(calendar.date(from: components))
    }

    @Test
    func `Сохраняет RPD на диск, нормализует ключи и ставит права 0o600`() throws {
        let tempDir = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let now = try Self.utcDate(year: 2026, month: 11, day: 27, hour: 15, minute: 30)
        let store = ModelDailyQuotaStore(telemetryRootURL: tempDir)
        let modelKey = "OpenRouter::Anthropic/Claude-Sonnet"

        #expect(store.dailyUsedCount(for: modelKey, at: now) == 0)
        #expect(store.incrementDailyUsage(for: modelKey, at: now) == 1)
        #expect(store.incrementDailyUsage(for: "  openrouter::anthropic/claude-sonnet ", at: now) == 2)

        let reloaded = ModelDailyQuotaStore(storageFileURL: store.storageFileURL)
        #expect(reloaded.dailyUsedCount(for: modelKey, at: now) == 2)

        let attributes = try FileManager.default.attributesOfItem(atPath: store.storageFileURL.path)
        let permissions = (attributes[.posixPermissions] as? NSNumber)?.uint16Value ?? 0
        #expect(mode_t(permissions) & Fixtures.permissionMask == Fixtures.ownerOnlyFileMode)
    }

    @Test
    func `Автоматически сбрасывает счётчик при переходе календарной даты UTC и поддерживает ручной сброс`() throws {
        let tempDir = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dayOne = try Self.utcDate(year: 2026, month: 11, day: 27, hour: 23, minute: 59)
        let dayTwo = try Self.utcDate(year: 2026, month: 11, day: 28, hour: 0, minute: 1)
        let expectedReset = try Self.utcDate(year: 2026, month: 11, day: 28, hour: 0, minute: 0)

        let store = ModelDailyQuotaStore(telemetryRootURL: tempDir)
        let primaryKey = "openai::gpt-5"
        let secondaryKey = "anthropic::claude-haiku"

        #expect(store.nextUTCResetDate(after: dayOne) == expectedReset)
        #expect(store.incrementDailyUsage(for: primaryKey, at: dayOne) == 1)
        #expect(store.incrementDailyUsage(for: primaryKey, at: dayOne) == 2)
        #expect(store.incrementDailyUsage(for: secondaryKey, at: dayOne) == 1)

        // Ручной сброс затрагивает только указанную модель
        store.resetDailyUsage(for: primaryKey, at: dayOne)
        #expect(store.dailyUsedCount(for: primaryKey, at: dayOne) == 0)
        #expect(store.dailyUsedCount(for: secondaryKey, at: dayOne) == 1)

        // Смена дня UTC автоматически обнуляет оставшиеся счётчики (включая на диске)
        #expect(store.dailyUsedCount(for: secondaryKey, at: dayTwo) == 0)
        let reloadedDayTwo = ModelDailyQuotaStore(telemetryRootURL: tempDir)
        #expect(reloadedDayTwo.dailyUsedCount(for: secondaryKey, at: dayTwo) == 0)
    }

    @Test
    func `Потокобезопасно инкрементирует счётчик из параллельных задач`() async throws {
        let tempDir = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let now = try Self.utcDate(year: 2026, month: 11, day: 27, hour: 12)
        let store = ModelDailyQuotaStore(telemetryRootURL: tempDir)
        let modelKey = "google::gemini-2.5-pro"

        await withTaskGroup(of: Void.self) { group in
            for idx in 0 ..< 24 {
                group.addTask {
                    if idx.isMultiple(of: 4) {
                        _ = store.dailyUsedCount(for: modelKey, at: now)
                    }
                    store.incrementDailyUsage(for: modelKey, at: now)
                }
            }
        }

        #expect(store.dailyUsedCount(for: modelKey, at: now) == 24)
        let reloaded = ModelDailyQuotaStore(storageFileURL: store.storageFileURL)
        #expect(reloaded.dailyUsedCount(for: modelKey, at: now) == 24)

        let attributes = try FileManager.default.attributesOfItem(atPath: store.storageFileURL.path)
        let permissions = (attributes[.posixPermissions] as? NSNumber)?.uint16Value ?? 0
        #expect(mode_t(permissions) & Fixtures.permissionMask == Fixtures.ownerOnlyFileMode)
    }
}
