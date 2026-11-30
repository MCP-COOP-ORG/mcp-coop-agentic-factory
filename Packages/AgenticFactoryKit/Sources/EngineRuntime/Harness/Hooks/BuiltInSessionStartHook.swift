// ABOUTME: EngineRuntime/Harness/Hooks/BuiltInSessionStartHook.swift
// ROLE: Встроенный системный Swift-хук SessionStart для верификации границ рабочей области и чтения превью корневого индекса контекста.
// BOUNDARIES: Nonisolated-структура; запрещены обращения к AppStrings, @MainActor, порождение внешних процессов и UI-фреймворки.
// CONTEXT: Выполняется первым в HookPipelineDispatcher при запуске сессии, обеспечивая быструю валидацию workspace до внешних скриптов.

package import Domain
package import EngineSandbox
import Foundation

/// Встроенный системный хук старта сессии, выполняемый нативно в Swift без запуска внешнего процесса:
/// проверяет канонический корень через `PathCanonicalizer`, считывает превью `.context/index.md`
/// в проектных сессиях и выпускает детерминированную диагностическую запись через `RuntimeDiagnosticCode`.
package struct BuiltInSessionStartHook: Sendable {
    private let boundaryValidator: PathCanonicalizer

    package init(boundaryValidator: PathCanonicalizer = PathCanonicalizer()) {
        self.boundaryValidator = boundaryValidator
    }

    /// Выполняет проверку `SessionStart` и возвращает структурированное решение хука (`AgentHookDecision`).
    package func execute(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> AgentHookDecision { // swiftlint:disable:this async_without_await
        let canonicalRootURL = try boundaryValidator.validatePath(
            authority.rootDirectoryURL,
            intent: .read,
            authority: authority
        )

        let contextSummary = resolveContextSummary(
            canonicalRootURL: canonicalRootURL,
            authority: authority
        )

        return .allow(
            hookID: AgentHookTokens.builtInSessionStartID,
            eventKind: payload.eventKind,
            contextSummary: contextSummary,
            emittedLogs: []
        )
    }

    // MARK: - Извлечение сводки графа контекста (.context/index.md)

    private func resolveContextSummary(
        canonicalRootURL: URL,
        authority: WorkspaceAuthority
    ) -> String {
        guard !authority.mode.isScratch else {
            return canonicalRootURL.path
        }

        let contextIndexURL = canonicalRootURL
            .appendingPathComponent(SandboxTokens.contextDirectoryName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.contextIndexFileName, isDirectory: false)

        guard FileManager.default.fileExists(atPath: contextIndexURL.path),
              let content = try? String(contentsOf: contextIndexURL, encoding: .utf8) else {
            return canonicalRootURL.path
        }

        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= SandboxTokens.previewMaxCharacters {
            return trimmed
        }
        return String(trimmed.prefix(SandboxTokens.previewMaxCharacters))
    }
}
