//
//  EditFileToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Изолированный исполнитель инструмента edit_file(path, target, replacement) для точечной атомарной замены кода внутри рабочей области (SDD AC-4 / SRP / OCP / DRY / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель точечной замены фрагмента текста в существующем файле (`edit_file` — `AC-4`).
nonisolated public struct EditFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Messages {
        static let fileNotFoundPrefix = "Target file does not exist or cannot be read: "
        static let targetNotFoundPrefix = "Exact target block was not found in "
        static let targetNotFoundHint = ". Re-read the file with read_file to verify exact whitespace."
        static let editFailedPrefix = "Failed to save edited file: "
        static let editSuccessPrefix = "Successfully updated "
    }

    public let kind: AgentToolKind = .editFile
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
                return errorResult(callID: callID, content: "\(Messages.fileNotFoundPrefix)\(rawPath)")
            }

            guard existingContent.contains(target) else {
                return errorResult(
                    callID: callID,
                    content: "\(Messages.targetNotFoundPrefix)\(rawPath)\(Messages.targetNotFoundHint)"
                )
            }

            let updatedContent = existingContent.replacingOccurrences(of: target, with: replacement)
            do {
                try Data(updatedContent.utf8).write(to: resolved.canonicalURL, options: .atomic)
                let displayPath = resolved.relativeWorkspacePath ?? rawPath
                let modifiedPaths = resolved.relativeWorkspacePath.map { [$0] } ?? []

                return successResult(
                    callID: callID,
                    content: "\(Messages.editSuccessPrefix)\(displayPath)",
                    modifiedRelativePaths: modifiedPaths
                )
            } catch {
                return errorResult(
                    callID: callID,
                    content: "\(Messages.editFailedPrefix)\(rawPath) (\(error.localizedDescription))"
                )
            }
        }
    }
}
