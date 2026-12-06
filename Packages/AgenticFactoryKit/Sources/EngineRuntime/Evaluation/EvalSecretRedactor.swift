// ABOUTME: EngineRuntime/Evaluation/EvalSecretRedactor.swift
// ROLE: Детерминированный редактор секретов и API-ключей для очистки кейсов Golden Dataset перед сохранением на диск.
// BOUNDARIES: Чистый nonisolated Sendable-перечислитель без сетевого и файлового I/O и без UI-зависимостей.
// CONTEXT: Повторно использует OutputDLPScrubber из EngineSandbox и дополняет его очисткой заголовков Bearer/Google и явных секретов.

package import Domain
import EngineSandbox
import Foundation

/// Редактор секретов, очищающий текстовые поля и трассы `EvalGoldenCase` от ключей и токенов доступа.
package enum EvalSecretRedactor: Sendable {
    private enum Tokens {
        static let redactedPlaceholder = "[REDACTED]"
        static let bearerPattern = #"(?i)\bBearer\s+[A-Za-z0-9._\-+/=]{8,}"#
        static let googleHeaderPattern = #"(?i)\bx-goog-api-key\s*:\s*[^\s,;\"']+"#
    }

    private static let dlpScrubber = OutputDLPScrubber()

    private static let headerPatterns: [NSRegularExpression] = [
        Tokens.bearerPattern,
        Tokens.googleHeaderPattern
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    /// Заменяет известные секреты, DLP-паттерны `OutputDLPScrubber` и заголовки `Bearer`/`x-goog-api-key`.
    package static func redact(_ text: String, knownSecrets: [String] = []) -> String {
        guard !text.isEmpty else { return text }

        let uniqueSecrets = Set(knownSecrets.compactMap(\.trimmedNonEmpty))
            .sorted { $0.count > $1.count }

        var output = dlpScrubber.scrub(text, sessionSecrets: uniqueSecrets).text

        for secret in uniqueSecrets where output.contains(secret) {
            output = output.replacingOccurrences(of: secret, with: Tokens.redactedPlaceholder)
        }

        for regex in headerPatterns {
            let fullRange = NSRange(output.startIndex ..< output.endIndex, in: output)
            output = regex.stringByReplacingMatches(
                in: output,
                options: [],
                range: fullRange,
                withTemplate: Tokens.redactedPlaceholder
            )
        }
        return output
    }

    /// Очищает все пользовательские и диагностические поля `EvalGoldenCase`, включая шаги трассы инструментов.
    package static func redact(_ goldenCase: EvalGoldenCase, knownSecrets: [String] = []) -> EvalGoldenCase {
        let sanitizedTrace = goldenCase.toolTrace.map { step in
            EvalToolTraceStep(
                toolName: step.toolName,
                argumentsSummary: redact(step.argumentsSummary, knownSecrets: knownSecrets),
                succeeded: step.succeeded,
                errorCode: step.errorCode
            )
        }
        return EvalGoldenCase(
            id: goldenCase.id,
            origin: goldenCase.origin,
            createdAt: goldenCase.createdAt,
            metadata: goldenCase.metadata,
            promptSummary: redact(goldenCase.promptSummary, knownSecrets: knownSecrets),
            toolTrace: sanitizedTrace,
            diagnosticSummary: redact(goldenCase.diagnosticSummary, knownSecrets: knownSecrets),
            userNote: goldenCase.userNote.map { redact($0, knownSecrets: knownSecrets) },
            deduplicationKey: goldenCase.deduplicationKey
        )
    }
}
