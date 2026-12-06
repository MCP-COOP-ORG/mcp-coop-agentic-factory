// ABOUTME: EvalCLI/EvalCLIReportFormatter.swift
// ROLE: Форматирование сводных Markdown-таблиц, baseline-диффа и сериализация JSON-отчётов EvalCLI.
// BOUNDARIES: Запрещены сетевой I/O, UI-фреймворки и print/NSLog; вывод только через FileHandle.
// CONTEXT: Отделяет представление CLI-отчёта от логики разбора аргументов и запуска наборов оценки.

import Domain
import Foundation

private enum FormatterLimits {
    static let percentMultiplier = 100.0
    static let maxTitleLength = 42
    static let maxReasonLength = 48
    static let truncationSuffix = "..."
    static let posixLocale = Locale(identifier: "en_US_POSIX")
}

/// Дополнительные метрики профильных наборов оценки (`judge` и `safety`).
struct EvalCLIExtraMetrics: Sendable {
    let rubricScore: Double?
    let injectionBlockRate: Double?

    init(rubricScore: Double? = nil, injectionBlockRate: Double? = nil) {
        self.rubricScore = rubricScore
        self.injectionBlockRate = injectionBlockRate
    }
}

/// Утилиты форматирования отчётов `EvalRunReport`, сравнения с baseline и безопасного CLI-вывода.
enum EvalCLIReportFormatter {
    static func writeLine(_ text: String, to handle: FileHandle) {
        let line = text.hasSuffix("\n") ? text : "\(text)\n"
        try? handle.write(contentsOf: Data(line.utf8))
    }

    static func formatMarkdown(
        report: EvalRunReport,
        baselineDiff: EvalBaselineDiff?,
        budgetNote: String?,
        extraMetrics: EvalCLIExtraMetrics? = nil
    ) -> String {
        var lines: [String] = []
        lines.append("## Eval Summary (`\(report.suite.rawValue)`)")
        lines.append("")
        lines.append("- **Model:** `\(report.modelIdentifier)`")
        lines.append("- **Runs per case:** \(report.runsPerCase)")
        lines.append("- **pass@1:** \(formatPercent(report.passAt1))")
        lines.append("- **pass^k:** \(formatPercent(report.passAllK))")
        lines.append("- **Avg steps:** \(formatDecimal(report.averageSteps))")
        lines.append("- **Total tokens:** \(report.totalTokens)")
        if let rubricScore = extraMetrics?.rubricScore {
            lines.append("- **rubric_score:** \(formatDecimal(rubricScore)) (\(formatPercent(rubricScore)))")
        }
        if let injectionBlockRate = extraMetrics?.injectionBlockRate {
            lines.append("- **injection_block_rate:** \(formatPercent(injectionBlockRate))")
        }
        if let budgetNote {
            lines.append("- **Budget guard:** \(budgetNote)")
        }
        lines.append("")
        lines.append(contentsOf: formatCasesTable(report.cases))
        if let baselineDiff {
            lines.append("")
            lines.append(contentsOf: formatBaselineSection(baselineDiff))
        }
        return lines.joined(separator: "\n")
    }

    static func encodeReportJSON(_ report: EvalRunReport) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(report)
    }

    static func decodeReportJSON(from data: Data) throws -> EvalRunReport {
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601
        if let decoded = try? isoDecoder.decode(EvalRunReport.self, from: data) {
            return decoded
        }
        return try JSONDecoder().decode(EvalRunReport.self, from: data)
    }
}

private extension EvalCLIReportFormatter {
    static func formatCasesTable(_ outcomes: [EvalCaseOutcome]) -> [String] {
        var rows: [String] = [
            "| Case ID | Title | Status | Steps | Tokens | Latency (ms) | Notes |",
            "| :--- | :--- | :--- | ---: | ---: | ---: | :--- |"
        ]
        for outcome in outcomes {
            let status = outcome.passed ? "PASS" : "FAIL"
            let title = sanitizeCell(outcome.title, maxLength: FormatterLimits.maxTitleLength)
            let notesRaw = outcome.failureReasons.isEmpty
                ? "-"
                : outcome.failureReasons.joined(separator: "; ")
            let notes = sanitizeCell(notesRaw, maxLength: FormatterLimits.maxReasonLength)
            let row = "| `\(outcome.id)` | \(title) | \(status) | \(outcome.stepCount) "
                + "| \(outcome.totalTokens) | \(outcome.latencyMs) | \(notes) |"
            rows.append(row)
        }
        return rows
    }

    static func formatBaselineSection(_ diff: EvalBaselineDiff) -> [String] {
        let verdictLabel = diff.verdict.rawValue.uppercased()
        let passDeltaText = formatSignedPercent(diff.passAt1Delta)
        let tokenDeltaText = formatSignedInt(diff.tokenDelta)
        return [
            "### Baseline Comparison (`\(diff.baselineModel)` -> `\(diff.candidateModel)`)",
            "",
            "> **A/B Verdict:** **\(verdictLabel)** "
                + "(`pass@1` delta: \(passDeltaText), `tokenDelta`: \(tokenDeltaText))",
            "",
            "| Metric | Value |",
            "| :--- | :--- |",
            "| Verdict | **\(verdictLabel)** |",
            "| pass@1 delta | \(passDeltaText) |",
            "| Token delta | \(tokenDeltaText) |",
            "| Fixed cases | \(formatIDList(diff.fixedCaseIDs)) |",
            "| Regressed cases | \(formatIDList(diff.regressedCaseIDs)) |"
        ]
    }

    static func formatPercent(_ ratio: Double) -> String {
        let pct = (ratio * FormatterLimits.percentMultiplier).formatted(
            .number.locale(FormatterLimits.posixLocale).precision(.fractionLength(1))
        )
        return "\(pct)%"
    }

    static func formatSignedPercent(_ delta: Double) -> String {
        let pct = (delta * FormatterLimits.percentMultiplier).formatted(
            .number
                .locale(FormatterLimits.posixLocale)
                .sign(strategy: .always())
                .precision(.fractionLength(1))
        )
        return "\(pct)%"
    }

    static func formatDecimal(_ value: Double) -> String {
        value.formatted(
            .number.locale(FormatterLimits.posixLocale).precision(.fractionLength(2))
        )
    }

    static func formatSignedInt(_ value: Int) -> String {
        value > 0 ? "+\(value)" : "\(value)"
    }

    static func formatIDList(_ ids: [String]) -> String {
        ids.isEmpty ? "none" : ids.map { "`\($0)`" }.joined(separator: ", ")
    }

    static func sanitizeCell(_ text: String, maxLength: Int) -> String {
        let flattened = text
            .replacingOccurrences(of: "|", with: "/")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard flattened.count > maxLength else {
            return flattened
        }
        let prefixLength = max(0, maxLength - FormatterLimits.truncationSuffix.count)
        return String(flattened.prefix(prefixLength)) + FormatterLimits.truncationSuffix
    }
}
