// ABOUTME: EngineRuntime/Evaluation/EvalRuntimeSupport.swift
// ROLE: Общие nonisolated-утилиты контура оценки: разрешение API-ключа, структурный таймаут и DLP-санитизация текста.
// BOUNDARIES: Внутренний stateless-хелпер EngineRuntime; запрещены UI-импорты, сетевые клиенты и print/NSLog.
// CONTEXT: Единый источник правды (DRY/SSOT) для ModelReadinessProbeService, ModelReadinessProbeCatalog и EvalLiveReplayRunner.

import Domain
import Foundation

/// Общие строительные блоки выполнения и санитизации для сервисов оценки LLM-моделей.
enum EvalRuntimeSupport: Sendable {
    /// Ошибка истечения структурного таймаута операции оценки.
    struct TimeoutError: Error {}

    /// Разрешает API-ключ по приоритету: явный override -> Keychain -> placeholder для локального провайдера.
    static func resolveAPIKey(
        for model: LLMModelDescriptor,
        override: String?,
        keychainStore: any LLMKeychainStoring
    ) -> String? {
        if let overrideKey = override?.trimmedNonEmpty {
            return overrideKey
        }
        if let storedKey = (try? keychainStore.loadAPIKey(forModelID: model.id))?.trimmedNonEmpty {
            return storedKey
        }
        if ModelReadinessProbeCatalog.isLocalProvider(model.provider) {
            return ModelReadinessProbeCatalog.EndpointTokens.localPlaceholderAPIKey
        }
        return nil
    }

    /// Выполняет асинхронную операцию с жёстким таймаутом и немедленной отменой проигравшей ветки.
    static func runWithTimeout<T: Sendable>(
        seconds: Double,
        timeoutSleep: @escaping @Sendable (Duration) async throws -> Void,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try Task.checkCancellation()
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await timeoutSleep(.seconds(seconds))
                throw TimeoutError()
            }
            guard let first = try await group.next() else {
                throw CancellationError()
            }
            group.cancelAll()
            return first
        }
    }

    /// Очищает текст от известных секретов и DLP-паттернов через `EvalSecretRedactor` и ограничивает его длину.
    static func sanitize(
        _ raw: String,
        apiKey: String,
        maxLength: Int,
        truncationSuffix: String = "…"
    ) -> String {
        let knownSecrets = apiKey.trimmedNonEmpty.map { [$0] } ?? []
        let cleaned = EvalSecretRedactor.redact(
            raw.trimmingCharacters(in: .whitespacesAndNewlines),
            knownSecrets: knownSecrets
        )
        guard cleaned.count > maxLength else {
            return cleaned
        }
        let prefixLength = max(0, maxLength - truncationSuffix.count)
        return String(cleaned.prefix(prefixLength)) + truncationSuffix
    }
}
