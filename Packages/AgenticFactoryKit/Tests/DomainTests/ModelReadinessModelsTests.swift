// ABOUTME: DomainTests/ModelReadinessModelsTests.swift
// ROLE: Тесты доменных моделей паспорта готовности LLM и обратной совместимости декодирования LLMModelDescriptor.
// BOUNDARIES: Только pure Domain типы и Swift Testing; без сетевых или файловых зависимостей.
// CONTEXT: Гарантирует корректную агрегацию шагов проб и валидность паспорта по когнитивным ролям.

import Domain
import Foundation
import Testing

@Suite("Model Readiness Domain Models")
struct ModelReadinessModelsTests {
    @Test
    func `Maps each cognitive role to its expected ordered probe steps`() {
        #expect(ModelReadinessProbeStepKind.steps(for: .thinking) == [.connectivity, .structuredPlanning])
        #expect(ModelReadinessProbeStepKind.steps(for: .decision) == [.connectivity, .decisionRouting])
        #expect(
            ModelReadinessProbeStepKind.steps(for: .execution)
                == [.connectivity, .toolSchemaCompliance, .parallelToolCalling]
        )
    }

    @Test
    func `Aggregates passed, warning, and failed statuses with average latency`() {
        let passed = ModelReadinessPassport.aggregate(
            role: .thinking,
            steps: [
                ModelReadinessProbeStepResult(kind: .connectivity, status: .passed, latencyMs: 200),
                ModelReadinessProbeStepResult(kind: .structuredPlanning, status: .passed, latencyMs: 400)
            ]
        )
        #expect(passed.status == .passed)
        #expect(passed.averageLatencyMs == 300)
        #expect(passed.isValid(for: .thinking))
        #expect(!passed.isValid(for: .execution))

        let warning = ModelReadinessPassport.aggregate(
            role: .execution,
            steps: [
                ModelReadinessProbeStepResult(kind: .connectivity, status: .passed, latencyMs: 150),
                ModelReadinessProbeStepResult(
                    kind: .parallelToolCalling,
                    status: .warning,
                    latencyMs: 350,
                    failureCode: .missingParallelToolCalls
                )
            ]
        )
        #expect(warning.status == .warning)
        #expect(warning.averageLatencyMs == 250)

        let failed = ModelReadinessPassport.aggregate(
            role: .decision,
            steps: [
                ModelReadinessProbeStepResult(
                    kind: .connectivity,
                    status: .failed,
                    failureCode: .authenticationFailed
                )
            ]
        )
        #expect(failed.status == .failed)
        #expect(failed.averageLatencyMs == nil)
    }

    @Test
    func `Decodes legacy LLMModelDescriptor JSON without readinessPassport`() throws {
        let legacyJSON = """
        {
          "id": "11111111-2222-3333-4444-555555555555",
          "title": "Legacy Model",
          "provider": "OpenRouter",
          "modelIdentifier": "google/gemini-2.5-pro",
          "recommendedTag": "\(AgentModelModuleKind.thinking.rawValue)",
          "isDefault": false,
          "createdAt": 0,
          "updatedAt": 0
        }
        """
        let decoded = try JSONDecoder().decode(LLMModelDescriptor.self, from: Data(legacyJSON.utf8))
        #expect(decoded.title == "Legacy Model")
        #expect(decoded.readinessPassport == nil)
    }
}
