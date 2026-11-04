//
//  EditFileToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Изолированный исполнитель инструмента edit_file(path, target, replacement) для точечной атомарной замены кода внутри рабочей области (SDD AC-4 / SRP / OCP / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель точечной замены фрагмента текста в существующем файле (`edit_file` — `AC-4`).
nonisolated public struct EditFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Messages {
        static let fileNotFoundPrefix = "Target file does not exist or cannot be read: "
        static let targetNotFoundPrefix = "Exact target block was not found in "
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
        do {
            let args = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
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
                return AgentToolResult(
                    toolCallID: callID,
                    toolName: kind.rawValue,
                    content: "\(Messages.fileNotFoundPrefix)\(rawPath)",
                    isError: true
                )
            }

            guard existingContent.contains(target) else {
                return AgentToolResult(
                    toolCallID: callID,
                    toolName: kind.rawValue,
                    content: "\(Messages.targetNotFoundPrefix)\(rawPath). Re-read the file with read_file to verify exact whitespace.",
                    isError: true
                )
            }

            let updatedContent = existingContent.replacingOccurrences(of: target, with: replacement)
            do {
                try Data(updatedContent.utf8).write(to: resolved.canonicalURL, options: .atomic)
                let displayPath = resolved.relativeWorkspacePath ?? rawPath
                let modifiedPaths = resolved.relativeWorkspacePath.map { [$0] } ?? []

                return AgentToolResult(
                    toolCallID: callID,
                    toolName: kind.rawValue,
                    content: "\(Messages.editSuccessPrefix)\(displayPath)",
                    isError: false,
                    modifiedRelativePaths: modifiedPaths
                )
            } catch {
                return AgentToolResult(
                    toolCallID: callID,
                    toolName: kind.rawValue,
                    content: "\(Messages.editFailedPrefix)\(rawPath) (\(error.localizedDescription))",
                    isError: true
                )
            }
        } catch let validationError {
            return AgentToolResult(
                toolCallID: callID,
                toolName: kind.rawValue,
                content: validationError.message,
                isError: true
            )
        }
    }
}
