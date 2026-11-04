//
//  WriteFileToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Изолированный исполнитель инструмента write_file(path, content, overwrite?) с защитой границ PathCanonicalizer (CVE-2026-48124) и атомарной записью (SDD AC-4 / SRP / OCP / DRY / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель создания и перезаписи файлов внутри рабочей области (`write_file` — `AC-4`).
nonisolated public struct WriteFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Messages {
        static let fileAlreadyExistsPrefix = "File already exists and overwrite is false: "
        static let writeFailedPrefix = "Failed to write file at path: "
        static let writeSuccessPrefix = "Successfully wrote "
        static let bytesInfix = " bytes to "
    }

    public let kind: AgentToolKind = .writeFile
    private let boundaryValidator: any WorkspaceBoundaryValidating

    public init(boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer()) {
        self.boundaryValidator = boundaryValidator
    }

    public func execute(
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
                return errorResult(callID: callID, content: "\(Messages.fileAlreadyExistsPrefix)\(rawPath)")
            }

            let parentDirectoryURL = resolved.canonicalURL.deletingLastPathComponent()
            do {
                try fileManager.createDirectory(
                    at: parentDirectoryURL,
                    withIntermediateDirectories: true
                )
                let data = Data(content.utf8)
                try data.write(to: resolved.canonicalURL, options: .atomic)
                let displayPath = resolved.relativeWorkspacePath ?? rawPath
                let modifiedPaths = resolved.relativeWorkspacePath.map { [$0] } ?? []

                return successResult(
                    callID: callID,
                    content: "\(Messages.writeSuccessPrefix)\(data.count)\(Messages.bytesInfix)\(displayPath)",
                    modifiedRelativePaths: modifiedPaths
                )
            } catch {
                return errorResult(
                    callID: callID,
                    content: "\(Messages.writeFailedPrefix)\(rawPath) (\(error.localizedDescription))"
                )
            }
        }
    }
}
