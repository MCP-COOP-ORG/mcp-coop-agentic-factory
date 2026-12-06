// ABOUTME: EngineRuntime/Evaluation/EvalGoldenCaseStore.swift
// ROLE: Актор персистентного JSONL-хранилища локального Golden Dataset с редакцией секретов и дедупликацией.
// BOUNDARIES: Nonisolated actor без синхронного I/O в init() и без UI-зависимостей; атомарная запись JSONL.
// CONTEXT: Хранит проблемные ходы агента в ~/.mcp-coop/evals/golden-cases.jsonl и экспортирует датасет для EvalCLI.

package import Domain
package import Foundation

/// Потокобезопасное JSONL-хранилище кейсов Golden Dataset с дедупликацией и фильтрацией секретов.
package actor EvalGoldenCaseStore {
    private enum Tokens {
        static let profileDirectoryName = ".mcp-coop"
        static let evalsDirectoryName = "evals"
        static let goldenCasesFileName = "golden-cases.jsonl"
        static let newline = "\n"
    }

    private let storageURL: URL
    private var autoCaptureEnabled: Bool
    private let onAutoCaptureChanged: (@Sendable (Bool) -> Void)?

    /// Возвращает стандартный путь `~/.mcp-coop/evals/golden-cases.jsonl` внутри профиля пользователя.
    package static func defaultStorageURL(homeDirectoryURL: URL) -> URL {
        homeDirectoryURL
            .appendingPathComponent(Tokens.profileDirectoryName, isDirectory: true)
            .appendingPathComponent(Tokens.evalsDirectoryName, isDirectory: true)
            .appendingPathComponent(Tokens.goldenCasesFileName, isDirectory: false)
    }

    package init(
        storageURL: URL,
        autoCaptureEnabled: Bool = true,
        onAutoCaptureChanged: (@Sendable (Bool) -> Void)? = nil
    ) {
        self.storageURL = storageURL
        self.autoCaptureEnabled = autoCaptureEnabled
        self.onAutoCaptureChanged = onAutoCaptureChanged
    }

    /// Загружает все сохранённые кейсы Golden Dataset, отсортированные от новых к старым.
    package func loadAll() -> [EvalGoldenCase] {
        readCasesFromDisk().sorted { $0.createdAt > $1.createdAt }
    }

    /// Очищает кейс от секретов, проверяет дубликаты по `deduplicationKey` и атомарно дописывает в JSONL.
    package func append(_ candidate: EvalGoldenCase, knownSecrets: [String] = []) throws -> EvalGoldenCase {
        let sanitized = EvalSecretRedactor.redact(candidate, knownSecrets: knownSecrets)
        var cases = readCasesFromDisk()
        if let existing = cases.first(where: { $0.deduplicationKey == sanitized.deduplicationKey }) {
            return existing
        }
        cases.append(sanitized)
        cases.sort { $0.createdAt > $1.createdAt }
        try writeCasesAtomically(cases, to: storageURL)
        return sanitized
    }

    /// Удаляет кейс по идентификатору и атомарно обновляет JSONL-файл.
    package func delete(id: UUID) throws {
        var cases = readCasesFromDisk()
        cases.removeAll { $0.id == id }
        try writeCasesAtomically(cases, to: storageURL)
    }

    /// Полностью очищает локальный Golden Dataset на диске.
    package func clearAll() throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: storageURL.path) {
            try fileManager.removeItem(at: storageURL)
        }
    }

    /// Экспортирует актуальный Golden Dataset в указанный JSONL-файл и возвращает его URL.
    package func exportJSONL(to destinationURL: URL) throws -> URL {
        let cases = readCasesFromDisk().sorted { $0.createdAt > $1.createdAt }
        try writeCasesAtomically(cases, to: destinationURL)
        return destinationURL
    }

    /// Включает или отключает фоновый авто-захват проблемных ходов.
    package func setAutoCaptureEnabled(_ enabled: Bool) {
        autoCaptureEnabled = enabled
        onAutoCaptureChanged?(enabled)
    }

    /// Возвращает текущее состояние флага фонового авто-захвата кейсов.
    package func isAutoCaptureEnabled() -> Bool {
        autoCaptureEnabled
    }

    // MARK: - Внутренний JSONL I/O

    private func readCasesFromDisk() -> [EvalGoldenCase] {
        guard let data = try? Data(contentsOf: storageURL),
              let content = String(data: data, encoding: .utf8),
              !content.isEmpty else {
            return []
        }
        let decoder = Self.makeDecoder()
        var decoded: [EvalGoldenCase] = []
        for rawLine in content.components(separatedBy: .newlines) {
            guard let trimmed = rawLine.trimmedNonEmpty,
                  let lineData = trimmed.data(using: .utf8),
                  let item = try? decoder.decode(EvalGoldenCase.self, from: lineData) else {
                continue
            }
            decoded.append(item)
        }
        return decoded
    }

    private func writeCasesAtomically(_ cases: [EvalGoldenCase], to targetURL: URL) throws {
        let directoryURL = targetURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let encoder = Self.makeEncoder()
        let lines = try cases.map { item -> String in
            let lineData = try encoder.encode(item)
            return String(decoding: lineData, as: UTF8.self)
        }
        let payload = lines.isEmpty ? "" : (lines.joined(separator: Tokens.newline) + Tokens.newline)
        try Data(payload.utf8).write(to: targetURL, options: .atomic)
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
