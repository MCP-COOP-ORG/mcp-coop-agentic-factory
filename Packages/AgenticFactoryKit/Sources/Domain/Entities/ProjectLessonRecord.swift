// ABOUTME: Domain/Entities/ProjectLessonRecord.swift
// ROLE: Доменные сущности эпизодической памяти проекта и детерминированная политика приёма уроков (Write Admission).
// BOUNDARIES: Чистый nonisolated Domain без UI, дискового I/O и зависимостей от Engine-слоёв.
// CONTEXT: Определяет ProjectLessonRecord и LessonWriteAdmissionPolicy для безопасного накопления проектных правил без галлюцинаций.

package import Foundation
import CommonFoundation

/// Источник происхождения кандидата в проектный урок эпизодической памяти.
package enum LessonSourceKind: String, Sendable, Equatable, Codable, CaseIterable {
    case foremanAbort
    case verifierReject
    case userFlagged
}

/// Статус допуска урока в контекст промпта: при создании всегда `.pendingReview`.
package enum LessonAdmissionStatus: String, Sendable, Equatable, Codable, CaseIterable {
    case pendingReview
    case active
    case dismissed
}

/// Запись проектного урока эпизодической памяти с детерминированной сигнатурой и скоупом модулей.
package struct ProjectLessonRecord: Sendable, Equatable, Codable, Identifiable {
    package let id: UUID
    package var signatureSHA256: String
    package var title: String
    package var symptom: String
    package var guardrailRule: String
    package var scopedModuleIDs: [String]
    package var source: LessonSourceKind
    package var status: LessonAdmissionStatus
    package var createdAt: Date

    package init(
        id: UUID = UUID(),
        signatureSHA256: String = "",
        title: String,
        symptom: String = "",
        guardrailRule: String,
        scopedModuleIDs: [String] = [],
        source: LessonSourceKind,
        status: LessonAdmissionStatus = .pendingReview,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.signatureSHA256 = signatureSHA256
        self.title = title
        self.symptom = symptom
        self.guardrailRule = guardrailRule
        self.scopedModuleIDs = scopedModuleIDs
        self.source = source
        self.status = status
        self.createdAt = createdAt
    }
}

/// Причина детерминированного отклонения кандидата политикой приёма `LessonWriteAdmissionPolicy`.
package enum LessonAdmissionRejectionReason: Sendable, Equatable {
    case emptyGuardrail
    case duplicateSignature
    case quotaExceeded(limit: Int)
}

/// Результат прогона кандидата в урок через `LessonWriteAdmissionPolicy`.
package enum LessonAdmissionDecision: Sendable, Equatable {
    case admitted(ProjectLessonRecord)
    case rejected(LessonAdmissionRejectionReason)
}

/// Чистая детерминированная политика Write Admission для эпизодической памяти проекта.
package enum LessonWriteAdmissionPolicy: Sendable {
    package enum Tokens {
        package static let maxTitleLength: Int = 120
        package static let maxSymptomLength: Int = 240
        package static let maxGuardrailLength: Int = 280
        package static let maxLessonsPerProject: Int = 64
        static let singleSpace = " "
        static let signatureSeparator = "|"
        static let moduleListSeparator = ","
    }

    /// Нормализует кандидата, вычисляет `SHA-256` сигнатуру, проверяет дубликаты и квоту проекта.
    package static func evaluate(
        candidate: ProjectLessonRecord,
        existing: [ProjectLessonRecord]
    ) -> LessonAdmissionDecision {
        let normalizedGuardrail = boundedText(candidate.guardrailRule, maxLength: Tokens.maxGuardrailLength)
        guard !normalizedGuardrail.isEmpty else {
            return .rejected(.emptyGuardrail)
        }

        let rawTitle = boundedText(candidate.title, maxLength: Tokens.maxTitleLength)
        let normalizedTitle = rawTitle.isEmpty
            ? String(normalizedGuardrail.prefix(Tokens.maxTitleLength))
            : rawTitle
        let normalizedSymptom = boundedText(candidate.symptom, maxLength: Tokens.maxSymptomLength)
        let canonicalModules = canonicalizeModules(candidate.scopedModuleIDs)
        let signature = canonicalSignatureSHA256(
            guardrailRule: normalizedGuardrail,
            scopedModuleIDs: canonicalModules
        )

        if existing.contains(where: { $0.signatureSHA256 == signature }) {
            return .rejected(.duplicateSignature)
        }
        if existing.count >= Tokens.maxLessonsPerProject {
            return .rejected(.quotaExceeded(limit: Tokens.maxLessonsPerProject))
        }

        let normalizedRecord = ProjectLessonRecord(
            id: candidate.id,
            signatureSHA256: signature,
            title: normalizedTitle,
            symptom: normalizedSymptom,
            guardrailRule: normalizedGuardrail,
            scopedModuleIDs: canonicalModules,
            source: candidate.source,
            status: .pendingReview,
            createdAt: candidate.createdAt
        )
        return .admitted(normalizedRecord)
    }

    /// Вычисляет детерминированный `SHA-256` ключ дедупликации по нормализованному правилу и каноническому списку
    /// модулей.
    package static func canonicalSignatureSHA256(
        guardrailRule: String,
        scopedModuleIDs: [String] = []
    ) -> String {
        let normalizedRule = boundedText(guardrailRule, maxLength: Tokens.maxGuardrailLength).lowercased()
        let canonicalModules = canonicalizeModules(scopedModuleIDs)
        let canonicalKey = [
            normalizedRule,
            canonicalModules.joined(separator: Tokens.moduleListSeparator)
        ].joined(separator: Tokens.signatureSeparator)
        return SHA256Digest.hex(for: canonicalKey)
    }

    private static func collapseWhitespace(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: Tokens.singleSpace)
    }

    private static func boundedText(_ text: String, maxLength: Int) -> String {
        let collapsed = collapseWhitespace(text)
        guard collapsed.count > maxLength else {
            return collapsed
        }
        return String(collapsed.prefix(maxLength))
    }

    private static func canonicalizeModules(_ moduleIDs: [String]) -> [String] {
        var unique: Set<String> = []
        unique.reserveCapacity(moduleIDs.count)
        for moduleID in moduleIDs {
            let cleaned = collapseWhitespace(moduleID)
            if !cleaned.isEmpty {
                unique.insert(cleaned)
            }
        }
        return unique.sorted()
    }
}
