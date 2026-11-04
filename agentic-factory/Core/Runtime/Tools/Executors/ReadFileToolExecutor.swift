//
//  ReadFileToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Изолированный исполнитель инструмента read_file(path, start_line?, end_line?) с нумерацией строк, лимитами пагинации и поддержкой чтения активных SKILL.md (SDD AC-2, AC-4 / SRP / OCP / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель чтения файлов рабочей области и активных навыков (`read_file` — `AC-2`, `AC-4`).
nonisolated public struct ReadFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Messages {
        static let fileNotFoundPrefix = "File not found or unreadable at path: "
        static let emptyFileNotice = "[Empty file]"
        static let rangeHeaderPrefix = "Showing lines "
        static let rangeHeaderInfix = "-"
        static let rangeHeaderTotalPrefix = " of "
        static let linePrefixSeparator = ": "
    }

    public let kind: AgentToolKind = .readFile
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
            let resolved = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: rawPath,
                intent: .read,
                context: context,
                boundaryValidator: boundaryValidator
            )

            guard let content = try? String(contentsOf: resolved.canonicalURL, encoding: .utf8) else {
                return AgentToolResult(
                    toolCallID: callID,
                    toolName: kind.rawValue,
                    content: "\(Messages.fileNotFoundPrefix)\(rawPath)",
                    isError: true
                )
            }

            if content.isEmpty {
                return AgentToolResult(
                    toolCallID: callID,
                    toolName: kind.rawValue,
                    content: Messages.emptyFileNotice,
                    isError: false
                )
            }

            let allLines = content.components(separatedBy: .newlines)
            let totalLines = allLines.count
            let requestedStart = max(1, AgentToolArgumentDecoder.optionalInt(AgentToolTokens.startLineParam, in: args) ?? 1)
            let clampedStart = min(requestedStart, totalLines)
            let defaultEnd = min(totalLines, clampedStart + AgentToolTokens.maxReadLines - 1)
            let requestedEnd = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.endLineParam, in: args) ?? defaultEnd
            let clampedEnd = max(clampedStart, min(totalLines, min(requestedEnd, clampedStart + AgentToolTokens.maxReadLines - 1)))

            var formattedLines: [String] = [
                "\(Messages.rangeHeaderPrefix)\(clampedStart)\(Messages.rangeHeaderInfix)\(clampedEnd)\(Messages.rangeHeaderTotalPrefix)\(totalLines)"
            ]

            for lineNumber in clampedStart...clampedEnd {
                let lineText = allLines[lineNumber - 1]
                formattedLines.append("\(lineNumber)\(Messages.linePrefixSeparator)\(lineText)")
            }

            let joined = formattedLines.joined(separator: "\n")
            let output = AgentToolArgumentDecoder.truncateOutputIfNeeded(joined)

            return AgentToolResult(
                toolCallID: callID,
                toolName: kind.rawValue,
                content: output,
                isError: false
            )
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
