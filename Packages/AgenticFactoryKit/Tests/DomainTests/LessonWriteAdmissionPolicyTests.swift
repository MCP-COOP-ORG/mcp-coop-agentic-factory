// ABOUTME: DomainTests/LessonWriteAdmissionPolicyTests.swift
// ROLE: Модульные тесты детерминированной политики приёма уроков LessonWriteAdmissionPolicy.
// BOUNDARIES: Чистый Domain без файлового I/O, UI и XCTest.
// CONTEXT: Верифицирует нормализацию, обрезку до 280 символов, SHA-256 дедупликацию, квоту 64 и принудительный статус .pendingReview.

import Domain
import Foundation
import Testing

@Suite("LessonWriteAdmissionPolicy")
struct LessonWriteAdmissionPolicyTests {
    private enum Fixtures {
        static let longTitleLength = 150
        static let longSymptomLength = 300
        static let longRuleLength = 340
        static let expectedMaxTitle = LessonWriteAdmissionPolicy.Tokens.maxTitleLength
        static let expectedMaxSymptom = LessonWriteAdmissionPolicy.Tokens.maxSymptomLength
        static let expectedMaxRule = LessonWriteAdmissionPolicy.Tokens.maxGuardrailLength
        static let expectedQuota = LessonWriteAdmissionPolicy.Tokens.maxLessonsPerProject
    }

    @Test
    func `Нормализует whitespace, обрезает поля до лимитов и принудительно ставит .pendingReview`() {
        let oversizedTitle = String(repeating: "A", count: Fixtures.longTitleLength)
        let oversizedSymptom = String(repeating: "B", count: Fixtures.longSymptomLength)
        let oversizedRule = "   First\n\nline\t\twith   spaces   " + String(
            repeating: "R",
            count: Fixtures.longRuleLength
        )

        let candidate = ProjectLessonRecord(
            title: "  \(oversizedTitle)  ",
            symptom: "  \(oversizedSymptom) ",
            guardrailRule: oversizedRule,
            scopedModuleIDs: [" mod-b ", "mod-a", "mod-a", "   "],
            source: .foremanAbort,
            status: .active
        )

        let decision = LessonWriteAdmissionPolicy.evaluate(candidate: candidate, existing: [])
        guard case let .admitted(admitted) = decision else {
            Issue.record("Expected candidate to be admitted")
            return
        }

        #expect(admitted.status == .pendingReview)
        #expect(admitted.title.count == Fixtures.expectedMaxTitle)
        #expect(admitted.symptom.count == Fixtures.expectedMaxSymptom)
        #expect(admitted.guardrailRule.count == Fixtures.expectedMaxRule)
        #expect(admitted.guardrailRule.hasPrefix("First line with spaces "))
        #expect(!admitted.guardrailRule.contains("\n"))
        #expect(admitted.scopedModuleIDs == ["mod-a", "mod-b"])
        #expect(!admitted.signatureSHA256.isEmpty)
    }

    @Test
    func `Отклоняет пустое или пробельное правило с .emptyGuardrail`() {
        let candidate = ProjectLessonRecord(
            title: "Empty",
            symptom: "Something failed",
            guardrailRule: "  \n\t   ",
            source: .userFlagged
        )

        let decision = LessonWriteAdmissionPolicy.evaluate(candidate: candidate, existing: [])
        #expect(decision == .rejected(.emptyGuardrail))
    }

    @Test
    func `Вычисляет детерминированный SHA-256 и отклоняет дубликат независимо от порядка модулей и регистра`() {
        let first = ProjectLessonRecord(
            title: "Use package visibility",
            guardrailRule: "Never expose public symbols outside AppComposition",
            scopedModuleIDs: ["mod-runtime", "mod-domain"],
            source: .verifierReject
        )
        let firstDecision = LessonWriteAdmissionPolicy.evaluate(candidate: first, existing: [])
        guard case let .admitted(stored) = firstDecision else {
            Issue.record("Expected first candidate to be admitted")
            return
        }

        let duplicate = ProjectLessonRecord(
            title: "Another title",
            guardrailRule: "  never  expose PUBLIC\nsymbols outside   AppComposition  ",
            scopedModuleIDs: ["mod-domain", "mod-runtime", "mod-domain"],
            source: .userFlagged
        )
        let secondDecision = LessonWriteAdmissionPolicy.evaluate(candidate: duplicate, existing: [stored])
        #expect(secondDecision == .rejected(.duplicateSignature))
    }

    @Test
    func `Отклоняет нового кандидата при достижении квоты 64 уроков на проект`() {
        var existing: [ProjectLessonRecord] = []
        for index in 0 ..< Fixtures.expectedQuota {
            let candidate = ProjectLessonRecord(
                title: "Lesson \(index)",
                guardrailRule: "Guardrail rule number \(index)",
                source: .foremanAbort
            )
            if case let .admitted(admitted) = LessonWriteAdmissionPolicy.evaluate(
                candidate: candidate,
                existing: existing
            ) {
                existing.append(admitted)
            }
        }
        #expect(existing.count == Fixtures.expectedQuota)

        let overflow = ProjectLessonRecord(
            title: "Overflow",
            guardrailRule: "Guardrail rule overflow",
            source: .userFlagged
        )
        let decision = LessonWriteAdmissionPolicy.evaluate(candidate: overflow, existing: existing)
        #expect(decision == .rejected(.quotaExceeded(limit: Fixtures.expectedQuota)))
    }
}
