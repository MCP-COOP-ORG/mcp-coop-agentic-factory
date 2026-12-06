// ABOUTME: FeaturesTests/ModelReadinessSettingsUITests.swift
// ROLE: Тесты интеграции проверки готовности в SettingsStore, EN/RU локализации и рендеринга ModelReadinessProbePanelView.
// BOUNDARIES: Pure Swift Testing поверх SettingsStore, DesignSystem и FeatureSettings без сетевого I/O.
// CONTEXT: Верифицирует потоковый прогресс, сохранение паспорта готовности и UI-отрисовку каталога в FeaturesTests.

import DesignSystem
import Domain
@testable import FeatureSettings
import Foundation
import PresentationState
import Testing

@Suite("Model Readiness Settings & UI Tests")
@MainActor
struct ModelReadinessSettingsUITests {
    private enum TestTokens {
        static let provider = "OpenRouter"
        static let modelID = "anthropic/claude-sonnet-4"
        static let sampleAPIKey = "sk-readiness-test-01"
        static let stepLatencyMs = 95
        static let cyrillicPattern = "[\\u0400-\\u04FF]"
    }

    @Test
    func `SettingsStore runModelReadinessProbe forwards request and streaming progress through port`() async {
        let model = LLMModelDescriptor(
            title: "Execution Probe",
            provider: TestTokens.provider,
            modelIdentifier: TestTokens.modelID,
            recommendedTag: .execution
        )
        let expectedSteps = [
            ModelReadinessProbeStepResult(kind: .connectivity, status: .passed, latencyMs: TestTokens.stepLatencyMs),
            ModelReadinessProbeStepResult(
                kind: .toolSchemaCompliance,
                status: .warning,
                latencyMs: TestTokens.stepLatencyMs,
                failureCode: .invalidToolArguments,
                diagnosticDetail: "Missing optional field"
            ),
            ModelReadinessProbeStepResult(
                kind: .parallelToolCalling,
                status: .passed,
                latencyMs: TestTokens.stepLatencyMs
            )
        ]
        let expectedPassport = ModelReadinessPassport.aggregate(role: .execution, steps: expectedSteps)
        var capturedRequest: ModelReadinessProbeRequest?

        var port = SettingsActionPort.noop
        port.runModelReadinessProbe = { request, onProgress in
            capturedRequest = request
            let runningSnapshot = ModelReadinessProbeProgress(
                role: request.model.recommendedTag,
                steps: [ModelReadinessProbeStepResult(kind: .connectivity, status: .running)]
            )
            onProgress(runningSnapshot)
            let completedSnapshot = ModelReadinessProbeProgress(
                role: request.model.recommendedTag,
                steps: expectedSteps,
                isCompleted: true,
                passport: expectedPassport
            )
            onProgress(completedSnapshot)
            return expectedPassport
        }

        let store = SettingsStore(port: port)
        let request = ModelReadinessProbeRequest(model: model, apiKeyOverride: TestTokens.sampleAPIKey)
        var progressUpdates: [ModelReadinessProbeProgress] = []

        let result = await store.runModelReadinessProbe(request: request) { progress in
            progressUpdates.append(progress)
        }

        #expect(capturedRequest == request)
        #expect(result == expectedPassport)
        #expect(progressUpdates.count == 2)
        #expect(progressUpdates.first?.isCompleted == false)
        #expect(progressUpdates.last?.isCompleted == true)
        #expect(progressUpdates.last?.passport == expectedPassport)
    }

    @Test
    func `SettingsStore upsertModel preserves valid passport on cosmetic edits and clears on role change`() async {
        let passport = ModelReadinessPassport(
            role: .thinking,
            status: .passed,
            averageLatencyMs: TestTokens.stepLatencyMs
        )
        let initialModel = LLMModelDescriptor(
            title: "Thinking Model",
            provider: TestTokens.provider,
            modelIdentifier: TestTokens.modelID,
            recommendedTag: .thinking,
            readinessPassport: passport
        )
        var savedCatalogs: [LLMModelCatalogConfiguration] = []
        var port = SettingsActionPort.noop
        port.saveModelCatalog = { savedCatalogs.append($0) }

        let store = SettingsStore(
            initialSnapshot: SettingsSnapshot(modelCatalog: LLMModelCatalogConfiguration(models: [initialModel])),
            port: port
        )

        var cosmeticEdit = initialModel
        cosmeticEdit.title = "Thinking Model Renamed"
        cosmeticEdit.isDefault = true
        cosmeticEdit.readinessPassport = nil
        await store.upsertModel(cosmeticEdit)

        #expect(store.models.first?.readinessPassport == passport)
        #expect(savedCatalogs.last?.models.first?.readinessPassport == passport)

        var roleChangeEdit = initialModel
        roleChangeEdit.recommendedTag = .decision
        roleChangeEdit.readinessPassport = nil
        await store.upsertModel(roleChangeEdit)

        #expect(store.models.first?.readinessPassport == nil)

        let decisionPassport = ModelReadinessPassport(
            role: .decision,
            status: .warning,
            averageLatencyMs: TestTokens.stepLatencyMs
        )
        roleChangeEdit.readinessPassport = decisionPassport
        await store.upsertModel(roleChangeEdit)

        #expect(store.models.first?.readinessPassport == decisionPassport)
    }

    @Test
    func `Readiness localization strings provide EN and Cyrillic RU parity for all steps and failures`() {
        let en = LanguageManager(defaultLanguage: .english)
        let ru = LanguageManager(defaultLanguage: .russian)

        var pairs: [(String, String)] = [
            (
                AppStrings.Settings.readinessCheckingHeader("Thinking", manager: en),
                AppStrings.Settings.readinessCheckingHeader("Мышление", manager: ru)
            ),
            (
                AppStrings.Settings.readinessApplyButton(manager: en),
                AppStrings.Settings.readinessApplyButton(manager: ru)
            ),
            (
                AppStrings.Settings.readinessApplyAnywayButton(manager: en),
                AppStrings.Settings.readinessApplyAnywayButton(manager: ru)
            ),
            (
                AppStrings.Settings.readinessRetryButton(manager: en),
                AppStrings.Settings.readinessRetryButton(manager: ru)
            ),
            (
                AppStrings.Settings.readinessCatalogVerified(manager: en),
                AppStrings.Settings.readinessCatalogVerified(manager: ru)
            ),
            (
                AppStrings.Settings.readinessCatalogNotVerified(manager: en),
                AppStrings.Settings.readinessCatalogNotVerified(manager: ru)
            )
        ]

        for kind in ModelReadinessProbeStepKind.allCases {
            pairs.append((
                AppStrings.Settings.readinessStepTitle(kind, manager: en),
                AppStrings.Settings.readinessStepTitle(kind, manager: ru)
            ))
        }

        let failureCodes: [ModelReadinessProbeFailureCode] = [
            .missingAPIKey, .invalidEndpoint, .authenticationFailed, .rateLimited,
            .timeout, .networkError, .emptyResponse, .invalidToolArguments,
            .missingParallelToolCalls, .invalidDecisionOutput, .invalidPlanFormat,
            .cancelled, .providerError
        ]
        for code in failureCodes {
            pairs.append((
                AppStrings.Settings.readinessFailureReason(code, manager: en),
                AppStrings.Settings.readinessFailureReason(code, manager: ru)
            ))
        }

        for (enText, ruText) in pairs {
            #expect(!enText.isEmpty)
            #expect(!ruText.isEmpty)
            #expect(enText != ruText)
            #expect(ruText.range(of: TestTokens.cyrillicPattern, options: .regularExpression) != nil)
        }
    }

    @Test
    func `ModelReadinessProbePanelView and ModelsCatalogSectionView render cleanly in Light and Dark themes`() {
        let state = WorkbenchStateContainer.previewMock()
        let steps = [
            ModelReadinessProbeStepResult(kind: .connectivity, status: .passed, latencyMs: TestTokens.stepLatencyMs),
            ModelReadinessProbeStepResult(
                kind: .decisionRouting,
                status: .failed,
                latencyMs: TestTokens.stepLatencyMs,
                failureCode: .invalidDecisionOutput,
                diagnosticDetail: "Expected JSON route object"
            )
        ]
        let passport = ModelReadinessPassport.aggregate(role: .decision, steps: steps)
        let progress = ModelReadinessProbeProgress(role: .decision, steps: steps)

        renderFeatureViewInHost(
            ModelReadinessProbePanelView(mode: .probing(progress), onCancel: {}, onRetry: {}, onApply: { _ in }),
            state: state,
            palette: .light
        )
        renderFeatureViewInHost(
            ModelReadinessProbePanelView(mode: .review(passport), onCancel: {}, onRetry: {}, onApply: { _ in }),
            state: state,
            palette: .warmGraphite
        )
        renderFeatureViewInHost(ModelsCatalogSectionView(), state: state, palette: .warmGraphite)
    }
}
