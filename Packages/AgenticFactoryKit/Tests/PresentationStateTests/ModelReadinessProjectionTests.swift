// ABOUTME: PresentationStateTests/ModelReadinessProjectionTests.swift
// ROLE: Модульные тесты чистых правил ModelReadinessProjection для save-gated проверки готовности и паспортов ролей.
// BOUNDARIES: Pure Swift Testing поверх PresentationState и Domain; без SwiftUI, сети и дискового ввода-вывода.
// CONTEXT: Верифицирует триггеры запуска ModelReadinessProbe и валидацию паспорта в PresentationStateTests.

import Domain
import Foundation
import PresentationState
import Testing

@Suite("ModelReadinessProjection Rules")
struct ModelReadinessProjectionTests {
    private enum TestTokens {
        static let provider = "OpenRouter"
        static let alternateProvider = "Anthropic"
        static let modelID = "anthropic/claude-sonnet-4"
        static let alternateModelID = "openai/gpt-4.1"
        static let sampleLatencyMs = 145
    }

    private func makeExistingModel(
        role: AgentModelModuleKind = .thinking,
        passport: ModelReadinessPassport? = nil
    ) -> LLMModelDescriptor {
        LLMModelDescriptor(
            title: "Primary Model",
            provider: TestTokens.provider,
            modelIdentifier: TestTokens.modelID,
            recommendedTag: role,
            isDefault: false,
            telemetryMetadata: LLMModelTelemetryMetadata(contextWindowTokens: 128_000),
            readinessPassport: passport
        )
    }

    @Test
    func `requiresReadinessProbe returns true for new model without existing descriptor`() {
        let result = ModelReadinessProjection.requiresReadinessProbe(
            existing: nil,
            draftProvider: TestTokens.provider,
            draftModelID: TestTokens.modelID,
            draftRole: .thinking,
            hasNewAPIKey: false
        )

        #expect(result)
    }

    @Test
    func `requiresReadinessProbe returns false when only cosmetic fields or whitespace change`() {
        let existing = makeExistingModel(role: .execution)

        let result = ModelReadinessProjection.requiresReadinessProbe(
            existing: existing,
            draftProvider: "  \(TestTokens.provider)  ",
            draftModelID: " \(TestTokens.modelID)\n",
            draftRole: .execution,
            hasNewAPIKey: false
        )

        #expect(!result)
    }

    @Test
    func `requiresReadinessProbe returns true when provider, modelID, role, or API key changes`() {
        let existing = makeExistingModel(role: .thinking)

        let providerChanged = ModelReadinessProjection.requiresReadinessProbe(
            existing: existing,
            draftProvider: TestTokens.alternateProvider,
            draftModelID: TestTokens.modelID,
            draftRole: .thinking,
            hasNewAPIKey: false
        )
        let modelIDChanged = ModelReadinessProjection.requiresReadinessProbe(
            existing: existing,
            draftProvider: TestTokens.provider,
            draftModelID: TestTokens.alternateModelID,
            draftRole: .thinking,
            hasNewAPIKey: false
        )
        let roleChanged = ModelReadinessProjection.requiresReadinessProbe(
            existing: existing,
            draftProvider: TestTokens.provider,
            draftModelID: TestTokens.modelID,
            draftRole: .decision,
            hasNewAPIKey: false
        )
        let apiKeyChanged = ModelReadinessProjection.requiresReadinessProbe(
            existing: existing,
            draftProvider: TestTokens.provider,
            draftModelID: TestTokens.modelID,
            draftRole: .thinking,
            hasNewAPIKey: true
        )

        #expect(providerChanged)
        #expect(modelIDChanged)
        #expect(roleChanged)
        #expect(apiKeyChanged)
    }

    @Test
    func `validPassport returns passport only when role matches model recommendedTag`() {
        let matchingPassport = ModelReadinessPassport(
            role: .execution,
            status: .passed,
            averageLatencyMs: TestTokens.sampleLatencyMs
        )
        let validModel = makeExistingModel(role: .execution, passport: matchingPassport)
        let mismatchedModel = makeExistingModel(role: .thinking, passport: matchingPassport)
        let missingPassportModel = makeExistingModel(role: .execution, passport: nil)

        #expect(ModelReadinessProjection.validPassport(for: validModel) == matchingPassport)
        #expect(ModelReadinessProjection.validPassport(for: mismatchedModel) == nil)
        #expect(ModelReadinessProjection.validPassport(for: missingPassportModel) == nil)
    }

    @Test
    @MainActor
    func `SettingsStore deleteAPIKey clears model readinessPassport and persists updated catalog`() async {
        let passport = ModelReadinessPassport(
            role: .thinking,
            status: .passed,
            averageLatencyMs: TestTokens.sampleLatencyMs
        )
        let model = makeExistingModel(role: .thinking, passport: passport)
        var deletedKeyModelIDs: [UUID] = []
        var savedCatalogs: [LLMModelCatalogConfiguration] = []

        var port = SettingsActionPort.noop
        port.deleteAPIKey = { deletedKeyModelIDs.append($0) }
        port.saveModelCatalog = { savedCatalogs.append($0) }

        let store = SettingsStore(
            initialSnapshot: SettingsSnapshot(
                modelCatalog: LLMModelCatalogConfiguration(models: [model]),
                configuredAPIKeyModelIDs: [model.id]
            ),
            port: port
        )

        await store.deleteAPIKey(forModelID: model.id)

        #expect(deletedKeyModelIDs == [model.id])
        #expect(!store.configuredAPIKeyModelIDs.contains(model.id))
        #expect(store.models.first?.readinessPassport == nil)
        #expect(savedCatalogs.last?.models.first?.readinessPassport == nil)
        #expect(store.lastErrorMessage == nil)
    }
}
