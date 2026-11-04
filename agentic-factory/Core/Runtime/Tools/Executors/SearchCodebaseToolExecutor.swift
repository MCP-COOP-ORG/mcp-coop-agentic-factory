//
//  SearchCodebaseToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Изолированный исполнитель инструмента search_codebase(query, path?, file_pattern?, mode: grep|glob) для быстрого поиска по коду и именам файлов рабочей области (SDD AC-4 / SRP / OCP / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель поиска по файлам и содержимому внутри `WorkspaceAuthority` (`search_codebase` — `AC-4`).
nonisolated public struct SearchCodebaseToolExecutor: AgentToolExecuting, Sendable {
    private enum Messages {
        static let noMatchesFound = "No matches found."
        static let rootDirectoryDefault = "."
        static let matchSeparator = ":"
        static let matchTextSeparator = ": "
    }

    public let kind: AgentToolKind = .searchCodebase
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
            let query = try AgentToolArgumentDecoder.requireString(AgentToolTokens.queryParam, in: args)
            let rawPath = AgentToolArgumentDecoder.optionalString(AgentToolTokens.pathParam, in: args)
                ?? Messages.rootDirectoryDefault
            let filePattern = AgentToolArgumentDecoder.optionalString(AgentToolTokens.filePatternParam, in: args)
            let mode = (AgentToolArgumentDecoder.optionalString(AgentToolTokens.modeParam, in: args)
                ?? AgentToolTokens.searchModeGrep).lowercased()

            let resolvedRoot = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: rawPath,
                intent: .read,
                context: context,
                boundaryValidator: boundaryValidator
            )

            let workspaceRootPath = context.workspaceAuthority.rootDirectoryURL
                .resolvingSymlinksInPath()
                .standardizedFileURL
                .path

            let candidateFiles = collectCandidateFiles(
                under: resolvedRoot.canonicalURL,
                workspaceRootPath: workspaceRootPath,
                filePattern: filePattern
            )

            var matches: [String] = []
            let isGlobMode = (mode == AgentToolTokens.searchModeGlob)

            for file in candidateFiles {
                if matches.count >= AgentToolTokens.maxSearchMatches { break }

                if isGlobMode {
                    if file.relativePath.localizedCaseInsensitiveContains(query)
                        || file.url.lastPathComponent.localizedCaseInsensitiveContains(query) {
                        matches.append(file.relativePath)
                    }
                } else {
                    guard let content = try? String(contentsOf: file.url, encoding: .utf8) else { continue }
                    let lines = content.components(separatedBy: .newlines)
                    for (idx, line) in lines.enumerated() {
                        if matches.count >= AgentToolTokens.maxSearchMatches { break }
                        if line.localizedCaseInsensitiveContains(query) {
                            let preview = String(line.prefix(AgentToolTokens.maxSearchLinePreviewLength))
                            matches.append("\(file.relativePath)\(Messages.matchSeparator)\(idx + 1)\(Messages.matchTextSeparator)\(preview)")
                        }
                    }
                }
            }

            if matches.isEmpty {
                return AgentToolResult(
                    toolCallID: callID,
                    toolName: kind.rawValue,
                    content: Messages.noMatchesFound,
                    isError: false
                )
            }

            let joined = matches.joined(separator: "\n")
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

    // MARK: - Обход файлов внутри рабочей области

    private func collectCandidateFiles(
        under searchRootURL: URL,
        workspaceRootPath: String,
        filePattern: String?
    ) -> [(url: URL, relativePath: String)] {
        let fileManager = FileManager.default
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: searchRootURL.path, isDirectory: &isDir) else {
            return []
        }

        if !isDir.boolValue {
            let rel = AgentToolArgumentDecoder.makeRelativePath(from: workspaceRootPath, to: searchRootURL.path)
            return [(searchRootURL, rel.isEmpty ? searchRootURL.lastPathComponent : rel)]
        }

        guard let enumerator = fileManager.enumerator(
            at: searchRootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsPackageDescendants]
        ) else {
            return []
        }

        var files: [(url: URL, relativePath: String)] = []
        let normalizedFilter = filePattern?
            .replacingOccurrences(of: "*", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        while let itemURL = enumerator.nextObject() as? URL {
            let name = itemURL.lastPathComponent
            if AgentToolTokens.ignoredSearchDirectories.contains(name) {
                enumerator.skipDescendants()
                continue
            }

            let values = try? itemURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true { continue }
            guard values?.isRegularFile == true else { continue }

            let canonicalURL = itemURL.resolvingSymlinksInPath().standardizedFileURL
            guard SandboxTokens.isSubpath(canonicalURL.path, withinRoot: workspaceRootPath) else { continue }

            let relPath = AgentToolArgumentDecoder.makeRelativePath(from: workspaceRootPath, to: canonicalURL.path)
            if let filter = normalizedFilter, !filter.isEmpty {
                guard relPath.localizedCaseInsensitiveContains(filter)
                    || canonicalURL.lastPathComponent.localizedCaseInsensitiveContains(filter) else {
                    continue
                }
            }

            files.append((canonicalURL, relPath))
        }

        return files.sorted { $0.relativePath < $1.relativePath }
    }
}
