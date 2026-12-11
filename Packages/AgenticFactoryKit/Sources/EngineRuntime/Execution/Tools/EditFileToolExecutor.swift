// ABOUTME: EngineRuntime/Execution/Tools/EditFileToolExecutor.swift
// ROLE: Исполнитель инструмента edit_file для точечной атомарной замены фрагментов кода и инвалидации Read-Cache.
// BOUNDARIES: Nonisolated-структура; разрешено редактирование только канонически проверенных путей внутри WorkspaceAuthority без зависимостей от UI.
// CONTEXT: Регистрируется в AgentToolDispatcher, используя AgentToolArgumentDecoder и инвалидируя записи ToolOutputReadCacheStore при мутации.

package import Domain
package import EngineSandbox
import Foundation
import SystemHarness

/// Исполнитель точечной замены фрагмента текста в существующем файле (`edit_file`).
package struct EditFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let fileNotFoundPrefix = "Target file does not exist or cannot be read: "
        static let steeringWriteBlockedPrefix = "Access denied: path is outside writable mission steering scope: "
        static let targetNotFoundPrefix = "Exact target block was not found in "
        static let targetNotFoundHint = ". Re-read the file with read_file to verify exact whitespace."
        static let editFailedPrefix = "Failed to save edited file: "
        static let editFailedReasonOpen = " ("
        static let editFailedSuffix = ")"
        static let editSuccessPrefix = "Successfully updated "
    }

    package let kind: AgentToolKind = .editFile
    private let boundaryValidator: PathCanonicalizer
    private let readCacheStore: ToolOutputReadCacheStore?

    package init(
        boundaryValidator: PathCanonicalizer = PathCanonicalizer(),
        readCacheStore: ToolOutputReadCacheStore? = nil
    ) {
        self.boundaryValidator = boundaryValidator
        self.readCacheStore = readCacheStore
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(
            callID: callID,
            argumentsJSON: argumentsJSON
        ) { args throws(AgentToolValidationError) in
            try executeDecodedEdit(callID: callID, args: args, context: context)
        }
    }

    private func executeDecodedEdit(
        callID: String,
        args: [String: Any],
        context: AgentToolExecutionContext
    ) throws(AgentToolValidationError) -> AgentToolResult {
        let target = try AgentToolArgumentDecoder.requireString(AgentToolTokens.targetParam, in: args)
        let replacement = try AgentToolArgumentDecoder.requireString(
            AgentToolTokens.replacementParam,
            in: args,
            allowEmpty: true
        )
        let resolved = try AgentToolArgumentDecoder.resolveValidatedPathParameter(
            in: args,
            intent: .write,
            context: context,
            boundaryValidator: boundaryValidator
        )

        if let relativePath = resolved.relativeWorkspacePath,
           let steeringScope = context.steeringScope,
           !steeringScope.isWriteAllowed(relativePath: relativePath, in: context.contextGraphSnapshot) {
            return errorResult(
                callID: callID,
                content: "\(Tokens.steeringWriteBlockedPrefix)\(relativePath)"
            )
        }

        guard let existingContent = try? String(contentsOf: resolved.canonicalURL, encoding: .utf8) else {
            return errorResult(callID: callID, content: "\(Tokens.fileNotFoundPrefix)\(resolved.rawPath)")
        }

        guard existingContent.contains(target) else {
            return errorResult(
                callID: callID,
                content: "\(Tokens.targetNotFoundPrefix)\(resolved.rawPath)\(Tokens.targetNotFoundHint)"
            )
        }

        let updatedContent = existingContent.replacingOccurrences(of: target, with: replacement)
        do {
            try Data(updatedContent.utf8).write(to: resolved.canonicalURL, options: .atomic)
            if let relativePath = resolved.relativeWorkspacePath {
                readCacheStore?.invalidateFile(sessionID: context.sessionID, relativePath: relativePath)
            }
            let displayPath = resolved.relativeWorkspacePath ?? resolved.rawPath
            let modifiedPaths = resolved.relativeWorkspacePath.map { [$0] } ?? []

            return successResult(
                callID: callID,
                content: "\(Tokens.editSuccessPrefix)\(displayPath)",
                modifiedRelativePaths: modifiedPaths
            )
        } catch {
            return errorResult(
                callID: callID,
                content: "\(Tokens.editFailedPrefix)\(resolved.rawPath)\(Tokens.editFailedReasonOpen)\(error.localizedDescription)\(Tokens.editFailedSuffix)"
            )
        }
    }
}
