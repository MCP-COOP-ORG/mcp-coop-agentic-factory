// ABOUTME: EngineRuntime/Evaluation/EvalSecretRedactor.swift
// ROLE: Детерминированный редактор секретов и API-ключей для очистки кейсов Golden Dataset перед сохранением на диск.
// BOUNDARIES: Чистый nonisolated Sendable-перечислитель без сетевого и файлового I/O и без UI-зависимостей.
// CONTEXT: Гарантирует нулевую утечку токенов OpenAI/Anthropic/Google/GitHub и Bearer-заголовков в JSONL Golden Dataset.

package import Domain
import Foundation

/// Редактор секретов, очищающий текстовые поля и трассы `EvalGoldenCase` от ключей и токенов доступа.
package enum EvalSecretRedactor: Sendable {
    private enum Tokens {
        static let redactedPlaceholder = "[REDACTED]"
        static let bearerPattern = #"(?i)\bBearer\s+[A-Za-z0-9._\-+/=]{8,}"#
        static let googleHeaderPattern = #"(?i)\bx-goog-api-key\s*:\s*[^\s,;\"']+"#
        static let openAIAndAnthropicKeyPattern = #"\bsk-(?:ant-)?[A-Za-z0-9_\-]{8,}"#
        static let googleAPIKeyPattern = #"\bAIza[0-9A-Za-z_\-]{12,}"#
        static let githubPATPattern = #"\bghp_[A-Za-z0-9]{12,}"#
    }

    private static let compiledPatterns: [NSRegularExpression] = [
        Tokens.bearerPattern,
        Tokens.googleHeaderPattern,
        Tokens.openAIAndAnthropicKeyPattern,
        Tokens.googleAPIKeyPattern,
        Tokens.githubPATPattern
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    /// Заменяет известные секреты и распознанные паттерны API-ключей/заголовков на `[REDACTED]`.
    package static func redact(_ text: String, knownSecrets: [String] = []) -> String {
        guard !text.isEmpty else { return text }
        var output = text

        let uniqueSecrets = Set(knownSecrets.compactMap(\.trimmedNonEmpty))
            .sorted { $0.count > $1.count }
        for secret in uniqueSecrets {
            output = output.replacingOccurrences(of: secret, with: Tokens.redactedPlaceholder)
        }

        for regex in compiledPatterns {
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
