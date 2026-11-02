//
//  BuiltInSessionStartHook.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Hooks
//  Встроенный типобезопасный системный Swift-хук SessionStart: верификация границы рабочей области (Scratch 0o700 / Project Folder), проверка наличия графа контекста (.context/index.md) и выпуск диагностической записи для Inspector -> Logs (AC-9, AC-10 / Clean Architecture / Sendable)
//

import Foundation

/// Встроенный системный хук старта сессии (`AC-9`, `AC-10`).
/// Выполняется нативно внутри Swift-рантайма без порождения внешнего процесса:
/// 1. Проверяет канонический корень рабочей области и полномочия чтения через `WorkspaceBoundaryValidating`.
/// 2. В режиме `Project` проверяет наличие графа контекста `.context/index.md` внутри рабочей папки.
/// 3. Формирует локализованную диагностическую запись (`AgentRuntimeLogRecord`) для `Inspector -> Logs`.
nonisolated public struct BuiltInSessionStartHook: Sendable {
    private let boundaryValidator: any WorkspaceBoundaryValidating

    public init(boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer()) {
        self.boundaryValidator = boundaryValidator
    }

    /// Выполняет встроенную проверку `SessionStart` и возвращает структурированное решение хука (`AgentHookDecision`).
    public func execute(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> AgentHookDecision {
        let canonicalRootURL = try boundaryValidator.validatePath(
            authority.rootDirectoryURL,
            intent: .read,
            authority: authority
        )

        let contextSummary = resolveContextSummary(
            canonicalRootURL: canonicalRootURL,
            authority: authority
        )

        let localizedMessage = await MainActor.run {
            authority.mode.isScratch
                ? AppStrings.runtimeSessionStartScratchVerified
                : AppStrings.runtimeSessionStartProjectVerified
        }

        let logRecord = AgentRuntimeLogRecord(
            level: .info,
            actorTag: payload.actorTag,
            message: localizedMessage
        )

        return .allow(
            hookID: AgentHookTokens.builtInSessionStartID,
            eventKind: payload.eventKind,
            contextSummary: contextSummary,
            emittedLogs: [logRecord]
        )
    }

    // MARK: - Проверка графа контекста проекта (.context/index.md)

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
