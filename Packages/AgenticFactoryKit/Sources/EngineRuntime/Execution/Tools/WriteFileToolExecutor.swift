// ABOUTME: EngineRuntime/Execution/Tools/WriteFileToolExecutor.swift
// ROLE: Исполнитель инструмента write_file с атомарной записью, защитой канонических путей и инвалидацией Read-Cache.
// BOUNDARIES: Nonisolated-структура; запрещена мутация защищённых подпутей (.git/hooks, .env, .agents), выход за WorkspaceAuthority и UI.
// CONTEXT: Регистрируется в AgentToolDispatcher, проверяя пути через AgentToolArgumentDecoder и сбрасывая устаревший кеш в ToolOutputReadCacheStore.

package import Domain
package import EngineSandbox
import Foundation
import SystemHarness

/// Исполнитель создания и перезаписи файлов внутри рабочей области (`write_file`).
package struct WriteFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let fileAlreadyExistsPrefix = "File already exists and overwrite is false: "
        static let steeringWriteBlockedPrefix = "Access denied: path is outside writable mission steering scope: "
        static let writeFailedPrefix = "Failed to write file at path: "
        static let writeFailedSuffix = ")"
        static let writeFailedReasonOpen = " ("
        static let writeSuccessPrefix = "Successfully wrote "
        static let bytesInfix = " bytes to "
    }

    package let kind: AgentToolKind = .writeFile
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
            try executeDecodedWrite(callID: callID, args: args, context: context)
        }
    }

    private func executeDecodedWrite(
        callID: String,
        args: [String: Any],
        context: AgentToolExecutionContext
    ) throws(AgentToolValidationError) -> AgentToolResult {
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

        let fileManager = FileManager.default
        if !overwrite, fileManager.fileExists(atPath: resolved.canonicalURL.path) {
            return errorResult(callID: callID, content: "\(Tokens.fileAlreadyExistsPrefix)\(resolved.rawPath)")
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
            let displayPath = resolved.relativeWorkspacePath ?? resolved.rawPath
            let modifiedPaths = resolved.relativeWorkspacePath.map { [$0] } ?? []

            return successResult(
                callID: callID,
                content: "\(Tokens.writeSuccessPrefix)\(data.count)\(Tokens.bytesInfix)\(displayPath)",
                modifiedRelativePaths: modifiedPaths
            )
        } catch {
            return errorResult(
                callID: callID,
                content: "\(Tokens.writeFailedPrefix)\(resolved.rawPath)\(Tokens.writeFailedReasonOpen)\(error.localizedDescription)\(Tokens.writeFailedSuffix)"
            )
        }
    }
}
