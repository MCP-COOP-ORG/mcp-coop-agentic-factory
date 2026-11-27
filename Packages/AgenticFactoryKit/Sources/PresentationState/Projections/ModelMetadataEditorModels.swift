// ABOUTME: PresentationState/Projections/ModelMetadataEditorModels.swift
// ROLE: Состояние аккордеона моделей настроек, драфт валидации метаданных/тарифов и форматтер сводки строки.
// BOUNDARIES: Чистые non-UI типы поверх CommonFoundation и Domain; без SwiftUI, AppStrings и дискового ввода-вывода.
// CONTEXT: Обеспечивает единый источник истины редактирования квот/тарифов и строкового резюме для FeatureSettings.

package import Domain
package import Foundation
import CommonFoundation

/// Одиночное состояние раскрытия аккордеона подключённых моделей в настройках.
package enum ModelAccordionState: Equatable, Sendable {
    case collapsed
    case addingNew
    case editing(UUID)

    /// Истина, если открыта инлайн-форма создания новой модели.
    package var isAddingNew: Bool {
        self == .addingNew
    }

    /// Истина, если раскрыта форма редактирования конкретной модели.
    package func isEditing(_ modelID: UUID) -> Bool {
        self == .editing(modelID)
    }

    /// Переключает верхнюю инлайн-форму создания новой модели, сворачивая любую открытую строку.
    package mutating func toggleAddNew() {
        self = (self == .addingNew) ? .collapsed : .addingNew
    }

    /// Переключает редактирование выбранной модели, гарантируя не более одной открытой формы.
    package mutating func toggleEditing(_ modelID: UUID) {
        self = (self == .editing(modelID)) ? .collapsed : .editing(modelID)
    }
}

/// Чистый форматтер компактной однострочной сводки метаданных модели на свёрнутой строке каталога.
package enum ModelTelemetrySummaryFormatter: Sendable {
    private enum Tokens {
        static let bulletSeparator = " · "
        static let rpmUnit = "RPM"
        static let tpmUnit = "TPM"
        static let rpdUnit = "RPD"
        static let currencyPrefix = "$"
        static let priceSeparator = "/"
        static let decimalMaxFractionDigits = 4
    }

    private static let posixLocale = Locale(identifier: SharedUnitTokens.posixLocaleIdentifier)

    /// Возвращает компактную сводку заданных метрик (например, `200K · 100 RPM · 1K RPD`), либо `nil`.
    package static func collapsedRowSummary(for metadata: LLMModelTelemetryMetadata?) -> String? {
        guard let metadata, metadata.hasAnyConfiguredMetric else { return nil }
        var segments: [String] = []
        if let contextWindow = metadata.contextWindowTokens {
            segments.append(MetricFormatters.formatCompactCount(contextWindow))
        }
        if let rpm = metadata.rateLimitRequestsPerMinute {
            segments.append("\(MetricFormatters.formatCompactCount(rpm)) \(Tokens.rpmUnit)")
        }
        if let tpm = metadata.rateLimitTokensPerMinute {
            segments.append("\(MetricFormatters.formatCompactCount(tpm)) \(Tokens.tpmUnit)")
        }
        if let rpd = metadata.rateLimitRequestsPerDay {
            segments.append("\(MetricFormatters.formatCompactCount(rpd)) \(Tokens.rpdUnit)")
        }
        if let pricing = metadata.pricingPerMillionTokens {
            let inputStr = formatEditableDecimal(pricing.uncachedInputUSD)
            let outputStr = formatEditableDecimal(pricing.outputUSD)
            segments.append(
                "\(Tokens.currencyPrefix)\(inputStr)\(Tokens.priceSeparator)\(Tokens.currencyPrefix)\(outputStr)"
            )
        }
        return segments.isEmpty ? nil : segments.joined(separator: Tokens.bulletSeparator)
    }

    /// Форматирует неотрицательное число в компактную десятичную строку с точкой без лишних нулей.
    package static func formatEditableDecimal(_ value: Double) -> String {
        let clamped = max(0, value)
        return clamped.formatted(
            .number
                .locale(posixLocale)
                .grouping(.never)
                .precision(.fractionLength(0 ... Tokens.decimalMaxFractionDigits))
        )
    }
}

/// Результат разбора опционального числового поля формы настроек.
package enum ParsedOptionalNumericField<Value: Equatable & Sendable>: Equatable, Sendable {
    case empty
    case value(Value)
    case invalid

    package var isValid: Bool {
        self != .invalid
    }

    package var resolvedValue: Value? {
        if case let .value(parsed) = self {
            return parsed
        }
        return nil
    }
}

/// Редактируемый драфт опциональных квот, контекстного окна и тарифов модели LLM.
package struct ModelTelemetryFormDraft: Equatable, Sendable {
    package var rpmText: String
    package var tpmText: String
    package var rpdText: String
    package var contextWindowText: String
    package var inputPriceText: String
    package var outputPriceText: String
    package var cacheReadPriceText: String
    package var cacheWritePriceText: String

    private var preservedReasoningOutputUSD: Double?

    package init(metadata: LLMModelTelemetryMetadata? = nil) {
        self.rpmText = metadata?.rateLimitRequestsPerMinute.map(String.init) ?? ""
        self.tpmText = metadata?.rateLimitTokensPerMinute.map(String.init) ?? ""
        self.rpdText = metadata?.rateLimitRequestsPerDay.map(String.init) ?? ""
        self.contextWindowText = metadata?.contextWindowTokens.map(String.init) ?? ""

        if let pricing = metadata?.pricingPerMillionTokens {
            self.inputPriceText = ModelTelemetrySummaryFormatter.formatEditableDecimal(pricing.uncachedInputUSD)
            self.outputPriceText = ModelTelemetrySummaryFormatter.formatEditableDecimal(pricing.outputUSD)
            self.cacheReadPriceText = ModelTelemetrySummaryFormatter.formatEditableDecimal(pricing.cacheReadInputUSD)
            self.cacheWritePriceText = pricing.cacheCreationInputUSD > 0
                ? ModelTelemetrySummaryFormatter.formatEditableDecimal(pricing.cacheCreationInputUSD)
                : ""
            self.preservedReasoningOutputUSD = pricing.reasoningOutputUSD
        } else {
            self.inputPriceText = ""
            self.outputPriceText = ""
            self.cacheReadPriceText = ""
            self.cacheWritePriceText = ""
            self.preservedReasoningOutputUSD = nil
        }
    }

    /// Истина, если все заполненные поля валидны (пустые поля всегда валидны).
    package var isValid: Bool {
        parsedRPM.isValid
            && parsedTPM.isValid
            && parsedRPD.isValid
            && parsedContextWindow.isValid
            && parsedPricingResult.isValid
    }

    /// Собирает итоговые метаданные модели (либо `nil`, если ни одна метрика не задана).
    package func buildMetadata() -> LLMModelTelemetryMetadata? {
        guard isValid else { return nil }
        let candidate = LLMModelTelemetryMetadata(
            contextWindowTokens: parsedContextWindow.resolvedValue,
            rateLimitRequestsPerMinute: parsedRPM.resolvedValue,
            rateLimitTokensPerMinute: parsedTPM.resolvedValue,
            rateLimitRequestsPerDay: parsedRPD.resolvedValue,
            pricingPerMillionTokens: parsedPricingResult.pricing
        )
        return candidate.hasAnyConfiguredMetric ? candidate : nil
    }

    package var parsedRPM: ParsedOptionalNumericField<Int> {
        Self.parsePositiveCapacityInteger(rpmText)
    }

    package var parsedTPM: ParsedOptionalNumericField<Int> {
        Self.parsePositiveCapacityInteger(tpmText)
    }

    package var parsedRPD: ParsedOptionalNumericField<Int> {
        Self.parsePositiveCapacityInteger(rpdText)
    }

    package var parsedContextWindow: ParsedOptionalNumericField<Int> {
        Self.parsePositiveCapacityInteger(contextWindowText)
    }

    package static func parsePositiveCapacityInteger(_ rawText: String) -> ParsedOptionalNumericField<Int> {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        guard trimmed.unicodeScalars.allSatisfy({ $0 >= "0" && $0 <= "9" }),
              let parsed = Int(trimmed) else {
            return .invalid
        }
        return parsed > 0 ? .value(parsed) : .invalid
    }

    package static func parseNonNegativeDecimal(_ rawText: String) -> ParsedOptionalNumericField<Double> {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        var dotCount = 0
        var hasDigit = false
        for scalar in normalized.unicodeScalars {
            if scalar >= "0", scalar <= "9" {
                hasDigit = true
            } else if scalar == "." {
                dotCount += 1
                if dotCount > 1 {
                    return .invalid
                }
            } else {
                return .invalid
            }
        }
        guard hasDigit, let parsed = Double(normalized), parsed.isFinite, parsed >= 0 else {
            return .invalid
        }
        return .value(parsed)
    }

    private var parsedPricingResult: (isValid: Bool, pricing: LLMModelTokenPricing?) {
        let inputResult = Self.parseNonNegativeDecimal(inputPriceText)
        let outputResult = Self.parseNonNegativeDecimal(outputPriceText)
        let cacheReadResult = Self.parseNonNegativeDecimal(cacheReadPriceText)
        let cacheWriteResult = Self.parseNonNegativeDecimal(cacheWritePriceText)

        let allValid = inputResult.isValid
            && outputResult.isValid
            && cacheReadResult.isValid
            && cacheWriteResult.isValid
        guard allValid else {
            return (false, nil)
        }

        let allEmpty = inputResult == .empty
            && outputResult == .empty
            && cacheReadResult == .empty
            && cacheWriteResult == .empty
        guard !allEmpty else {
            return (true, nil)
        }

        let pricing = LLMModelTokenPricing(
            uncachedInputUSD: inputResult.resolvedValue ?? 0,
            cacheReadInputUSD: cacheReadResult.resolvedValue ?? 0,
            cacheCreationInputUSD: cacheWriteResult.resolvedValue ?? 0,
            outputUSD: outputResult.resolvedValue ?? 0,
            reasoningOutputUSD: preservedReasoningOutputUSD
        )
        return (true, pricing)
    }
}
