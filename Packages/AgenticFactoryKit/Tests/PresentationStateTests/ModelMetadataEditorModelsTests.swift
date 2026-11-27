// ABOUTME: PresentationStateTests/ModelMetadataEditorModelsTests.swift
// ROLE: Модульные тесты одиночного аккордеона моделей, драфта квот/тарифов (`.` и `,`) и компактной сводки строки.
// BOUNDARIES: Тестирует только чистые структуры PresentationState без SwiftUI, AppStrings и файлового ввода-вывода.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
import PresentationState
import Testing

@Suite("Settings Model Accordion & Metadata Editor Draft")
struct ModelMetadataEditorModelsTests {
    @Test
    func `ModelAccordionState enforces strict single-open invariant across add and row editing`() {
        let modelA = UUID()
        let modelB = UUID()

        var state: ModelAccordionState = .collapsed
        #expect(!state.isAddingNew)
        #expect(!state.isEditing(modelA))

        state.toggleAddNew()
        #expect(state == .addingNew)
        #expect(state.isAddingNew)

        // Открытие редактирования строки немедленно закрывает верхнюю форму создания.
        state.toggleEditing(modelA)
        #expect(state == .editing(modelA))
        #expect(!state.isAddingNew)
        #expect(state.isEditing(modelA))

        // Открытие второй модели сворачивает первую (строго 1 раскрытая строка).
        state.toggleEditing(modelB)
        #expect(state == .editing(modelB))
        #expect(!state.isEditing(modelA))
        #expect(state.isEditing(modelB))

        // Нажатие "+ Добавить модель" сворачивает открытую строку.
        state.toggleAddNew()
        #expect(state == .addingNew)
        #expect(!state.isEditing(modelB))

        // Повторное нажатие сворачивает всё обратно.
        state.toggleAddNew()
        #expect(state == .collapsed)

        state.toggleEditing(modelA)
        #expect(state == .editing(modelA))
        state.toggleEditing(modelA)
        #expect(state == .collapsed)
    }

    @Test
    func `ModelTelemetrySummaryFormatter renders concise non-cluttered metric line`() {
        #expect(ModelTelemetrySummaryFormatter.collapsedRowSummary(for: nil) == nil)
        #expect(
            ModelTelemetrySummaryFormatter.collapsedRowSummary(for: LLMModelTelemetryMetadata()) == nil
        )

        let compactQuotaMeta = LLMModelTelemetryMetadata(
            contextWindowTokens: 200_000,
            rateLimitRequestsPerMinute: 100,
            rateLimitRequestsPerDay: 1000
        )
        #expect(
            ModelTelemetrySummaryFormatter.collapsedRowSummary(for: compactQuotaMeta)
                == "200K · 100 RPM · 1K RPD"
        )

        let fullMeta = LLMModelTelemetryMetadata(
            contextWindowTokens: 1_000_000,
            rateLimitRequestsPerMinute: 60,
            rateLimitTokensPerMinute: 250_000,
            rateLimitRequestsPerDay: 5000,
            pricingPerMillionTokens: LLMModelTokenPricing(
                uncachedInputUSD: 3.0,
                cacheReadInputUSD: 0.3,
                cacheCreationInputUSD: 3.75,
                outputUSD: 15.0
            )
        )
        #expect(
            ModelTelemetrySummaryFormatter.collapsedRowSummary(for: fullMeta)
                == "1M · 60 RPM · 250K TPM · 5K RPD · $3/$15"
        )
    }

    @Test
    func `ModelTelemetryFormDraft parses dot and comma decimals, accepts empty as nil, and preserves reasoning pricing`(
    ) throws {
        let initialPricing = LLMModelTokenPricing(
            uncachedInputUSD: 3.0,
            cacheReadInputUSD: 0.3,
            cacheCreationInputUSD: 3.75,
            outputUSD: 15.0,
            reasoningOutputUSD: 25.0
        )
        let existingMetadata = LLMModelTelemetryMetadata(
            contextWindowTokens: 200_000,
            rateLimitRequestsPerMinute: 100,
            rateLimitTokensPerMinute: 150_000,
            rateLimitRequestsPerDay: 1000,
            pricingPerMillionTokens: initialPricing
        )

        // При редактировании модели без открытия доп. полей исходные метаданные не теряются.
        var draft = ModelTelemetryFormDraft(metadata: existingMetadata)
        #expect(draft.isValid)
        #expect(draft.buildMetadata() == existingMetadata)

        // Поддерживаются оба разделителя `.` и `,` и необязательность Cache Write.
        draft.cacheReadPriceText = " 0,45 "
        draft.cacheWritePriceText = ""
        draft.outputPriceText = "12.50"
        let updated = try #require(draft.buildMetadata())
        #expect(updated.pricingPerMillionTokens?.cacheReadInputUSD == 0.45)
        #expect(updated.pricingPerMillionTokens?.cacheCreationInputUSD == 0)
        #expect(updated.pricingPerMillionTokens?.outputUSD == 12.5)
        #expect(updated.pricingPerMillionTokens?.reasoningOutputUSD == 25.0)
        #expect(updated.rateLimitRequestsPerDay == 1000)

        // Очистка всех полей даёт nil без блокировки сохранения, а бесплатный тариф $0 валиден.
        draft = ModelTelemetryFormDraft()
        #expect(draft.isValid)
        #expect(draft.buildMetadata() == nil)

        draft.inputPriceText = "0"
        draft.outputPriceText = "0,25"
        #expect(draft.isValid)
        let freeTierMeta = try #require(draft.buildMetadata())
        #expect(freeTierMeta.rateLimitRequestsPerMinute == nil)
        #expect(freeTierMeta.pricingPerMillionTokens?.uncachedInputUSD == 0)
        #expect(freeTierMeta.pricingPerMillionTokens?.outputUSD == 0.25)
    }

    @Test
    func `ModelTelemetryFormDraft rejects zero in positive capacity fields, negative numbers, and malformed pricing`() {
        #expect(ModelTelemetryFormDraft.parsePositiveCapacityInteger("") == .empty)
        #expect(ModelTelemetryFormDraft.parsePositiveCapacityInteger("0") == .invalid)
        #expect(ModelTelemetryFormDraft.parsePositiveCapacityInteger("000") == .invalid)
        #expect(ModelTelemetryFormDraft.parsePositiveCapacityInteger("12") == .value(12))

        var draft = ModelTelemetryFormDraft()
        draft.rpmText = "0"
        #expect(!draft.isValid)
        #expect(draft.buildMetadata() == nil)

        draft = ModelTelemetryFormDraft()
        draft.tpmText = "0"
        #expect(!draft.isValid)

        draft = ModelTelemetryFormDraft()
        draft.rpdText = "0"
        #expect(!draft.isValid)

        draft = ModelTelemetryFormDraft()
        draft.contextWindowText = "0"
        #expect(!draft.isValid)

        draft = ModelTelemetryFormDraft()
        draft.rpmText = "-10"
        #expect(!draft.isValid)
        #expect(draft.buildMetadata() == nil)

        draft = ModelTelemetryFormDraft()
        draft.contextWindowText = "12.5"
        #expect(!draft.isValid)

        draft = ModelTelemetryFormDraft()
        draft.tpmText = "100k"
        #expect(!draft.isValid)

        draft = ModelTelemetryFormDraft()
        draft.inputPriceText = "-1.5"
        #expect(!draft.isValid)

        draft = ModelTelemetryFormDraft()
        draft.cacheReadPriceText = "1,2,3"
        #expect(!draft.isValid)

        draft = ModelTelemetryFormDraft()
        draft.outputPriceText = "nan"
        #expect(!draft.isValid)

        draft = ModelTelemetryFormDraft()
        draft.cacheWritePriceText = "0x10"
        #expect(!draft.isValid)
    }
}
