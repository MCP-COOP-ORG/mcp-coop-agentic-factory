// ABOUTME: EngineRuntime/Execution/Tools/EditFileToolExecutor.swift
// ROLE: Исполнитель инструмента edit_file для точечной атомарной замены фрагментов кода и инвалидации Read-Cache.
// BOUNDARIES: Разрешено редактирование только канонически проверенных путей внутри WorkspaceAuthority.
// CONTEXT: .context/entities/modules/mod-core-runtime.md, spec/phase-2-headless-engine-sdd.md (§4 Slice 2.6a).

package import Domain
import EngineSandbox
import Foundation
import SystemHarness

/// Исполнитель точечной замены фрагмента текста в существующем файле (`edit_file`).
package struct EditFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let fileNotFoundPrefix = "Target file does not exist or cannot be read: "
        static let targetNotFoundPrefix = "Exact target block was not found in "
        static let targetNotFoundHint = ". Re-read the file with read_file to verify exact whitespace."
        static let editFailedPrefix = "Failed to save edited file: "
        static let editFailedReasonOpen = " ("
        static let editFailedSuffix = ")"
        static let editSuccessPrefix = "Successfully updated "
    }

    package let kind: AgentToolKind = .editFile
    private let boundaryValidator: any WorkspaceBoundaryValidating
    private let readCacheStore: ToolOutputReadCacheStore?

    package init(
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer(),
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
        await withDecodedArguments(callID: callID, argumentsJSON: argumentsJSON) { args throws(AgentToolValidationError) in
            let rawPath = try AgentToolArgumentDecoder.requireString(AgentToolTokens.pathParam, in: args)
            let target = try AgentToolArgumentDecoder.requireString(AgentToolTokens.targetParam, in: args)
            let replacement = try AgentToolArgumentDecoder.requireString(
                AgentToolTokens.replacementParam,
                in: args,
                allowEmpty: true
            )

            let resolved = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: rawPath,
                intent: .write,
                context: context,
                boundaryValidator: boundaryValidator
            )

            guard let existingContent = try? String(contentsOf: resolved.canonicalURL, encoding: .utf8) else {
                return errorResult(callID: callID, content: "\(Tokens.fileNotFoundPrefix)\(rawPath)")
            }

            guard existingContent.contains(target) else {
                return errorResult(
                    callID: callID,
                    content: "\(Tokens.targetNotFoundPrefix)\(rawPath)\(Tokens.targetNotFoundHint)"
                )
            }

            let updatedContent = existingContent.replacingOccurrences(of: target, with: replacement)
            do {
                try Data(updatedContent.utf8).write(to: resolved.canonicalURL, options: .atomic)
                if let relativePath = resolved.relativeWorkspacePath {
                    readCacheStore?.invalidateFile(sessionID: context.sessionID, relativePath: relativePath)
                }
                let displayPath = resolved.relativeWorkspacePath ?? rawPath
                let modifiedPaths = resolved.relativeWorkspacePath.map { [$0] } ?? []

                return successResult(
                    callID: callID,
                    content: "\(Tokens.editSuccessPrefix)\(displayPath)",
                    modifiedRelativePaths: modifiedPaths
                )
            } catch {
                return errorResult(
                    callID: callID,
                    content: "\(Tokens.editFailedPrefix)\(rawPath)\(Tokens.editFailedReasonOpen)\(error.localizedDescription)\(Tokens.editFailedSuffix)"
                )
            }
        }
    }
}
