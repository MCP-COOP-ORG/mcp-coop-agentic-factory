// ABOUTME: EngineRuntime/Execution/Tools/WriteFileToolExecutor.swift
// ROLE: Исполнитель инструмента write_file с атомарной записью, защитой канонических путей и инвалидацией Read-Cache.
// BOUNDARIES: Запрещена мутация защищённых подпутей (.git/hooks, .env, .agents) и выход за пределы WorkspaceAuthority.
// CONTEXT: .context/entities/modules/mod-core-runtime.md, spec/phase-2-headless-engine-sdd.md (§4 Slice 2.6a).

package import Domain
import EngineSandbox
import Foundation
import SystemHarness

/// Исполнитель создания и перезаписи файлов внутри рабочей области (`write_file`).
package struct WriteFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let fileAlreadyExistsPrefix = "File already exists and overwrite is false: "
        static let writeFailedPrefix = "Failed to write file at path: "
        static let writeFailedSuffix = ")"
        static let writeFailedReasonOpen = " ("
        static let writeSuccessPrefix = "Successfully wrote "
        static let bytesInfix = " bytes to "
    }

    package let kind: AgentToolKind = .writeFile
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
            let content = try AgentToolArgumentDecoder.requireString(
                AgentToolTokens.contentParam,
                in: args,
                allowEmpty: true
            )
            let overwrite = AgentToolArgumentDecoder.optionalBool(
                AgentToolTokens.overwriteParam,
                in: args,
                default: true
            )

            let resolved = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: rawPath,
                intent: .write,
                context: context,
                boundaryValidator: boundaryValidator
            )

            let fileManager = FileManager.default
            if !overwrite && fileManager.fileExists(atPath: resolved.canonicalURL.path) {
                return errorResult(callID: callID, content: "\(Tokens.fileAlreadyExistsPrefix)\(rawPath)")
            }

            let parentDirectoryURL = resolved.canonicalURL.deletingLastPathComponent()
            do {
                try fileManager.createDirectory(
                    at: parentDirectoryURL,
                    withIntermediateDirectories: true
                )
                let data = Data(content.utf8)
                try data.write(to: resolved.canonicalURL, options: .atomic)
                if let relativePath = resolved.relativeWorkspacePath {
                    readCacheStore?.invalidateFile(sessionID: context.sessionID, relativePath: relativePath)
                }
                let displayPath = resolved.relativeWorkspacePath ?? rawPath
                let modifiedPaths = resolved.relativeWorkspacePath.map { [$0] } ?? []

                return successResult(
                    callID: callID,
                    content: "\(Tokens.writeSuccessPrefix)\(data.count)\(Tokens.bytesInfix)\(displayPath)",
                    modifiedRelativePaths: modifiedPaths
                )
            } catch {
                return errorResult(
                    callID: callID,
                    content: "\(Tokens.writeFailedPrefix)\(rawPath)\(Tokens.writeFailedReasonOpen)\(error.localizedDescription)\(Tokens.writeFailedSuffix)"
                )
            }
        }
    }
}
