// ABOUTME: EngineRuntime/Harness/ProjectLessonMemoryStore.swift
// ROLE: Персистентный actor-реестр эпизодических уроков проекта (~/.mcp-coop/memory/<project-hash>/lessons.jsonl) с DLP-очисткой.
// BOUNDARIES: Nonisolated actor; запрещён синхронный I/O на @MainActor, запись в корень репозитория проекта и прямые UI-зависимости.
// CONTEXT: Реализует безопасное чтение, Write Admission, обновление статуса и удаление уроков в профиле приложения с правами 0o700/0o600.

package import Domain
package import EngineSandbox
package import Foundation
import CommonFoundation

/// Потокобезопасный `JSONL`-реестр эпизодических уроков проекта в профиле
/// `~/.mcp-coop/memory/<project-hash>/lessons.jsonl`.
package actor ProjectLessonMemoryStore {
    private enum Tokens {
        static let mcpCoopDirectoryName = ".mcp-coop"
        static let memoryDirectoryName = "memory"
        static let lessonsFileName = "lessons.jsonl"
        static let newline = "\n"
    }

    private let memoryRootURL: URL
    private let dlpScrubber: OutputDLPScrubber

    package init(
        memoryRootURL: URL,
        dlpScrubber: OutputDLPScrubber = OutputDLPScrubber()
    ) {
        self.memoryRootURL = memoryRootURL.standardizedFileURL
        self.dlpScrubber = dlpScrubber
    }

    /// Возвращает базовую директорию хранилища эпизодической памяти `<home>/.mcp-coop/memory`.
    package static func defaultMemoryRootURL(homeDirectoryURL: URL) -> URL {
        homeDirectoryURL
            .standardizedFileURL
            .appendingPathComponent(Tokens.mcpCoopDirectoryName, isDirectory: true)
            .appendingPathComponent(Tokens.memoryDirectoryName, isDirectory: true)
    }

    /// Возвращает канонический путь `<memoryRootURL>/<project-hash>/lessons.jsonl` без создания файлов в папке проекта.
    package static func lessonsFileURL(memoryRootURL: URL, projectRootURL: URL) -> URL {
        let canonicalPath = projectRootURL.standardizedFileURL.path
        let projectHash = SHA256Digest.hex(for: canonicalPath)
        return memoryRootURL
            .standardizedFileURL
            .appendingPathComponent(projectHash, isDirectory: true)
            .appendingPathComponent(Tokens.lessonsFileName, isDirectory: false)
    }

    /// Загружает сохранённые уроки проекта с устойчивой сортировкой от новых к старым.
    package func loadLessons(projectRootURL: URL) -> [ProjectLessonRecord] {
        let fileURL = lessonsFileURL(for: projectRootURL)
        return Self.sortedLessons(readLessonsFromDisk(at: fileURL))
    }

    /// Очищает кандидата от секретов через `OutputDLPScrubber`, прогоняет через `LessonWriteAdmissionPolicy` и пишет
    /// на диск при допуске.
    package func proposeLesson(
        _ candidate: ProjectLessonRecord,
        projectRootURL: URL,
        sessionSecrets: [String] = []
    ) throws -> LessonAdmissionDecision {
        let scrubbedTitle = dlpScrubber.scrub(candidate.title, sessionSecrets: sessionSecrets).text
        let scrubbedSymptom = dlpScrubber.scrub(candidate.symptom, sessionSecrets: sessionSecrets).text
        let scrubbedRule = dlpScrubber.scrub(candidate.guardrailRule, sessionSecrets: sessionSecrets).text
        let scrubbedCandidate = ProjectLessonRecord(
            id: candidate.id,
            signatureSHA256: candidate.signatureSHA256,
            title: scrubbedTitle,
            symptom: scrubbedSymptom,
            guardrailRule: scrubbedRule,
            scopedModuleIDs: candidate.scopedModuleIDs,
            source: candidate.source,
            status: .pendingReview,
            createdAt: candidate.createdAt
        )

        let fileURL = lessonsFileURL(for: projectRootURL)
        var current = readLessonsFromDisk(at: fileURL)
        let candidateSignature = LessonWriteAdmissionPolicy.canonicalSignatureSHA256(
            guardrailRule: scrubbedRule,
            scopedModuleIDs: candidate.scopedModuleIDs
        )
        if let dismissedIndex = current.firstIndex(where: {
            $0.signatureSHA256 == candidateSignature && $0.status == .dismissed
        }) {
            current[dismissedIndex].status = .pendingReview
            current[dismissedIndex].createdAt = candidate.createdAt
            let restored = current[dismissedIndex]
            let sorted = Self.sortedLessons(current)
            try writeLessonsAtomically(sorted, to: fileURL)
            return .admitted(restored)
        }

        let decision = LessonWriteAdmissionPolicy.evaluate(candidate: scrubbedCandidate, existing: current)
        guard case let .admitted(admittedRecord) = decision else {
            return decision
        }

        current.append(admittedRecord)
        let sorted = Self.sortedLessons(current)
        try writeLessonsAtomically(sorted, to: fileURL)
        return .admitted(admittedRecord)
    }

    /// Обновляет статус допуска урока (`pendingReview` / `active` / `dismissed`) и атомарно сохраняет реестр.
    package func updateStatus(
        lessonID: UUID,
        status: LessonAdmissionStatus,
        projectRootURL: URL
    ) throws -> [ProjectLessonRecord] {
        let fileURL = lessonsFileURL(for: projectRootURL)
        var current = readLessonsFromDisk(at: fileURL)
        if let index = current.firstIndex(where: { $0.id == lessonID }) {
            current[index].status = status
            let sorted = Self.sortedLessons(current)
            try writeLessonsAtomically(sorted, to: fileURL)
            return sorted
        }
        return Self.sortedLessons(current)
    }

    /// Удаляет урок по идентификатору и атомарно перезаписывает `lessons.jsonl`.
    package func deleteLesson(
        lessonID: UUID,
        projectRootURL: URL
    ) throws -> [ProjectLessonRecord] {
        let fileURL = lessonsFileURL(for: projectRootURL)
        var current = readLessonsFromDisk(at: fileURL)
        let initialCount = current.count
        current.removeAll { $0.id == lessonID }
        let sorted = Self.sortedLessons(current)
        if current.count != initialCount {
            try writeLessonsAtomically(sorted, to: fileURL)
        }
        return sorted
    }

    // MARK: - Внутренний JSONL I/O

    private func lessonsFileURL(for projectRootURL: URL) -> URL {
        Self.lessonsFileURL(memoryRootURL: memoryRootURL, projectRootURL: projectRootURL)
    }

    private func readLessonsFromDisk(at fileURL: URL) -> [ProjectLessonRecord] {
        guard let data = try? Data(contentsOf: fileURL),
              let content = String(data: data, encoding: .utf8),
              !content.isEmpty else {
            return []
        }
        let decoder = Self.makeDecoder()
        var decoded: [ProjectLessonRecord] = []
        for rawLine in content.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let lineData = trimmed.data(using: .utf8),
                  let record = try? decoder.decode(ProjectLessonRecord.self, from: lineData) else {
                continue
            }
            decoded.append(record)
        }
        return decoded
    }

    private func writeLessonsAtomically(_ lessons: [ProjectLessonRecord], to targetURL: URL) throws {
        let fileManager = FileManager.default
        let memoryDirectoryURL = targetURL.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: memoryDirectoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions]
        )
        try? fileManager.setAttributes(
            [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions],
            ofItemAtPath: memoryDirectoryURL.path
        )

        let encoder = Self.makeEncoder()
        let lines = try lessons.map { record -> String in
            let data = try encoder.encode(record)
            return String(decoding: data, as: UTF8.self)
        }
        let payload = lines.isEmpty ? "" : (lines.joined(separator: Tokens.newline) + Tokens.newline)
        try Data(payload.utf8).write(to: targetURL, options: .atomic)
        try fileManager.setAttributes(
            [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions],
            ofItemAtPath: targetURL.path
        )
    }

    private static func sortedLessons(_ lessons: [ProjectLessonRecord]) -> [ProjectLessonRecord] {
        lessons.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt > rhs.createdAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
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
