//
//  AtMentionPassportBuilders.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/AtMentions
//  Специализированные генераторы прогрессивных паспортов контекста At-Mentions: файлы, AST-срезы, паспорта директорий, узлы .context/, Git-диффы и директивы саб-агентов (SDD AC-4, AC-5 / Clean Architecture / SRP / Sendable / Zero Magic)
//

import Foundation

/// Чистые генераторы XML-блоков и паспортов прогрессивного раскрытия меншенов (`AC-4`, `AC-5`).
nonisolated public enum AtMentionPassportBuilders: Sendable {
    private enum Constants {
        static let colonSeparator = ": "
        static let newline = "\n"
        static let defaultStartLine = 1
    }

    /// Форматирует текстовые строки с 1-базированной нумерацией в стиле `ReadFileToolExecutor` (`Showing lines 1-N of N\n1: ...`).
    public static func formatNumberedLines(lines: [String], startLineIndex: Int = 1, totalLinesInFile: Int? = nil) -> String {
        let total = totalLinesInFile ?? (startLineIndex + lines.count - 1)
        let endLineIndex = startLineIndex + lines.count - 1
        var buffer: [String] = []
        buffer.append("Showing lines \(startLineIndex)-\(endLineIndex) of \(total)")

        for (offset, line) in lines.enumerated() {
            let lineNumber = startLineIndex + offset
            buffer.append("\(lineNumber)\(Constants.colonSeparator)\(line)")
        }
        return buffer.joined(separator: Constants.newline)
    }

    /// Формирует полезную нагрузку меншена для файла: полный текст при `<= 32 KB / 400 строк` или структурный паспорт при превышении лимитов (`AC-4`).
    public static func buildFileMention(
        token: String,
        relativePath: String,
        fileURL: URL
    ) -> (xml: String, mode: AtMentionInjectionMode, sha256Hex: String, fullContent: String, isTruncated: Bool)? {
        guard let data = try? Data(contentsOf: fileURL),
              let content = String(data: data, encoding: .utf8) else {
            return nil
        }

        let rawSHA256Hex = LLMPromptCacheWirePolicy.sha256Hex(content)
        let lines = content.components(separatedBy: .newlines)

        if data.count <= AtMentionTokens.maxFullFileBytes && lines.count <= AtMentionTokens.maxFullFileLines {
            let formatted = content.isEmpty
                ? "[Empty file]"
                : AgentToolArgumentDecoder.truncateOutputIfNeeded(
                    formatNumberedLines(lines: lines, startLineIndex: 1, totalLinesInFile: lines.count)
                )
            let outputSHA256Hex = LLMPromptCacheWirePolicy.sha256Hex(formatted)
            let shortSHA = String(outputSHA256Hex.prefix(AgentCacheTokens.shortHashPrefixLength))
            let xml = """
            <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="file" \(AtMentionTokens.attributeToken)="@\(token)" \(AtMentionTokens.attributePath)="\(relativePath)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.full.rawValue)" \(AtMentionTokens.attributeLines)="1-\(lines.count)" \(AtMentionTokens.attributeSHA256)="\(shortSHA)">
            \(formatted)
            \(AtMentionTokens.mentionCloseTag)
            """
            return (xml: xml, mode: .full, sha256Hex: outputSHA256Hex, fullContent: formatted, isTruncated: false)
        }

        // Превышение лимита: структурный паспорт с первыми строками и AST-сигнатурами
        let previewCount = min(lines.count, AtMentionTokens.oversizedFilePreviewLines)
        let previewLines = Array(lines.prefix(previewCount))
        let previewNumbered = formatNumberedLines(lines: previewLines, startLineIndex: 1, totalLinesInFile: lines.count)

        var outlineSection = ""
        if relativePath.hasSuffix(".swift") {
            let symbols = SwiftASTSymbolScanner().scanSymbols(in: content, relativeFilePath: relativePath)
            if !symbols.isEmpty {
                let signatures = symbols.map { "- \($0.formattedSignature)" }
                outlineSection = "\n[Swift AST Declarations Outline — \(symbols.count) symbols]:\n" + signatures.joined(separator: "\n")
            }
        }

        let passportBody = """
        [File Structural Passport — \(lines.count) lines, \(data.count) bytes. File exceeds inline injection limit (\(AtMentionTokens.maxFullFileBytes) bytes / \(AtMentionTokens.maxFullFileLines) lines). Use read_file(path: "\(relativePath)", start_line: N, end_line: M) to inspect specific sections.]
        \(previewNumbered)\(outlineSection)
        """

        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="file" \(AtMentionTokens.attributeToken)="@\(token)" \(AtMentionTokens.attributePath)="\(relativePath)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.structuralPassport.rawValue)" \(AtMentionTokens.attributeLines)="1-\(previewCount)">
        \(passportBody)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .structuralPassport, sha256Hex: rawSHA256Hex, fullContent: passportBody, isTruncated: true)
    }

    /// Формирует точечный срез AST-символа с номерами строк `[line - 10 ... line + 45]` (`AC-4`).
    public static func buildSymbolSliceMention(
        token: String,
        relativeFilePath: String,
        symbolName: String,
        line: Int,
        workspaceAuthority: WorkspaceAuthority
    ) -> (xml: String, mode: AtMentionInjectionMode)? {
        let fileURL = workspaceAuthority.rootDirectoryURL.appendingPathComponent(relativeFilePath).standardizedFileURL
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return nil
        }
        let allLines = content.components(separatedBy: .newlines)
        guard !allLines.isEmpty else { return nil }

        let targetLine = max(1, line)
        let startLine = max(1, targetLine - AtMentionTokens.symbolContextLeadingLines)
        let endLine = min(allLines.count, targetLine + AtMentionTokens.symbolContextTrailingLines)

        let slice = Array(allLines[(startLine - 1)..<endLine])
        let formatted = formatNumberedLines(lines: slice, startLineIndex: startLine, totalLinesInFile: allLines.count)

        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="symbol" \(AtMentionTokens.attributeToken)="@\(token)" \(AtMentionTokens.attributePath)="\(relativeFilePath)" \(AtMentionTokens.attributeLines)="\(startLine)-\(endLine)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.symbolSlice.rawValue)">
        \(formatted)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .symbolSlice)
    }

    /// Формирует компактный структурный паспорт каталога (`[DIR]` — `AC-4`).
    public static func buildDirectoryPassport(
        token: String,
        relativePath: String,
        workspaceAuthority: WorkspaceAuthority
    ) -> (xml: String, mode: AtMentionInjectionMode) {
        let directoryURL = workspaceAuthority.rootDirectoryURL.appendingPathComponent(relativePath).standardizedFileURL
        let entries = WorkspaceSafeFileWalker.childEntries(
            in: directoryURL,
            workspaceAuthority: workspaceAuthority,
            maxEntries: AtMentionTokens.maxDirectoryPassportEntries
        )

        var linesBuffer: [String] = [
            "[Directory Structural Passport — \(entries.count) items. Use read_file(path, start_line, end_line) for specific sections.]"
        ]

        for entry in entries {
            let indicator = entry.isDirectory ? "/" : ""
            let sizeInfo = entry.isDirectory ? "" : " (\(entry.byteCount) bytes)"
            linesBuffer.append("- \(entry.url.lastPathComponent)\(indicator)\(sizeInfo)")
        }

        let body = linesBuffer.joined(separator: "\n")
        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="directory" \(AtMentionTokens.attributeToken)="@\(token)" \(AtMentionTokens.attributePath)="\(relativePath)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.structuralPassport.rawValue)">
        \(body)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .structuralPassport)
    }

    /// Формирует полезную нагрузку узла графа контекста `.context/` (`[CTX]` — `AC-4`),
    /// переиспользуя канонический форматтер `QueryContextToolExecutor.formatSliceResponse` (`100% DRY`),
    /// чтобы последующие вызовы `query_context(node_id:)` получали точное совпадение `SHA-256` в Контуре #4.
    public static func buildContextNodeMention(
        token: String,
        node: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot
    ) -> (xml: String, mode: AtMentionInjectionMode, seedContent: String) {
        let sliceContent = QueryContextToolExecutor.formatSliceResponse(
            target: node,
            snapshot: snapshot,
            depth: ContextGraphTokens.defaultQueryDepth,
            includeAST: true
        )
        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="context_node" \(AtMentionTokens.attributeToken)="@\(token)" id="\(node.id)" \(AtMentionTokens.attributePath)="\(node.relativeDisplayPath)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.full.rawValue)">
        \(sliceContent)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .full, seedContent: sliceContent)
    }

    /// Формирует инжекцию Git-контекста (полный diff или усечённый паспорт коммита — `AC-4`).
    public static func buildGitContextMention(
        token: String,
        target: AtMentionTarget,
        workspaceAuthority: WorkspaceAuthority
    ) -> (xml: String, mode: AtMentionInjectionMode, isTruncated: Bool)? {
        let runner = SafeGitCommandRunner()
        let rootURL = workspaceAuthority.rootDirectoryURL

        guard runner.isGitRepository(at: rootURL) else {
            return nil
        }

        let output: SafeGitCommandRunner.CommandOutput
        switch target {
        case .gitWorkingDiff:
            output = runner.runGit(subcommandArguments: ["diff", "HEAD"], in: rootURL)
        case let .gitCommit(_, fullSHA, _):
            let resolvedHash = fullSHA.isEmpty ? token.replacingOccurrences(of: AtMentionTokens.gitCommitPrefix, with: "") : fullSHA
            output = runner.runGit(subcommandArguments: ["show", "--stat", "--patch", resolvedHash], in: rootURL)
        default:
            return nil
        }

        guard output.isSuccess else {
            return nil
        }

        let diffText = output.stdoutUTF8
        guard !diffText.isEmpty else {
            let xml = """
            <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="git" \(AtMentionTokens.attributeToken)="@\(token)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.gitDiff.rawValue)">
            [Git working tree has no uncommitted changes.]
            \(AtMentionTokens.mentionCloseTag)
            """
            return (xml: xml, mode: .gitDiff, isTruncated: false)
        }

        if diffText.utf8.count <= AtMentionTokens.maxFullGitDiffBytes {
            let xml = """
            <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="git" \(AtMentionTokens.attributeToken)="@\(token)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.gitDiff.rawValue)">
            \(diffText)
            \(AtMentionTokens.mentionCloseTag)
            """
            return (xml: xml, mode: .gitDiff, isTruncated: false)
        }

        // Превышение лимита: обрезка до stat + ключевых первых ханков
        let statOutput = runner.runGit(subcommandArguments: ["diff", "--stat", "HEAD"], in: rootURL).stdoutUTF8
        let prefixSlice = String(diffText.prefix(AtMentionTokens.maxGitPassportHunkBytes))
        let body = """
        [Git Diff Passport — Diff exceeds inline injection limit (\(diffText.utf8.count) bytes). Showing diff --stat and key hunks.]
        \(statOutput)

        \(prefixSlice)
        """
        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="git" \(AtMentionTokens.attributeToken)="@\(token)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.gitPassport.rawValue)">
        \(body)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .gitPassport, isTruncated: true)
    }

    /// Формирует полезную нагрузку сессионного артефакта (`[ART]` — `AC-4`).
    public static func buildArtifactMention(
        token: String,
        fileName: String,
        kind: AgentArtifactKind,
        filePath: String?
    ) -> (xml: String, mode: AtMentionInjectionMode)? {
        guard let filePath, FileManager.default.fileExists(atPath: filePath) else {
            return nil
        }

        let fileURL = URL(fileURLWithPath: filePath)
        if kind == .image {
            let byteCount = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let body = "[Image Artifact: \(fileName), size: \(byteCount) bytes. Visual preview available in Inspector -> Artifacts.]"
            let xml = """
            <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="artifact" \(AtMentionTokens.attributeToken)="@\(token)" name="\(fileName)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.artifactMetadata.rawValue)">
            \(body)
            \(AtMentionTokens.mentionCloseTag)
            """
            return (xml: xml, mode: .artifactMetadata)
        }

        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return nil
        }

        if content.utf8.count <= AtMentionTokens.maxArtifactInlineBytes {
            let xml = """
            <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="artifact" \(AtMentionTokens.attributeToken)="@\(token)" name="\(fileName)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.artifactContent.rawValue)">
            \(content)
            \(AtMentionTokens.mentionCloseTag)
            """
            return (xml: xml, mode: .artifactContent)
        }

        let truncated = String(content.prefix(AtMentionTokens.maxArtifactInlineBytes))
        let body = "[Artifact content preview (\(content.utf8.count) bytes total)]:\n" + truncated
        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="artifact" \(AtMentionTokens.attributeToken)="@\(token)" name="\(fileName)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.artifactContent.rawValue)">
        \(body)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .artifactContent)
    }

    /// Формирует директиву делегирования саб-агентам `<subagent_delegation_directive ...>` (`AC-5`).
    public static func buildSubagentDirective(
        delegatedSubagents: [AtMentionTarget],
        isReadOnlyTurn: Bool
    ) -> String {
        var roleNames: [String] = []
        var hasMutatingRole = false

        for target in delegatedSubagents {
            if case let .subagent(actorTag, roleSlug, _, allowsWrite) = target {
                roleNames.append("@\(roleSlug) (\(actorTag.code))")
                if allowsWrite {
                    hasMutatingRole = true
                }
            }
        }

        guard !roleNames.isEmpty else { return "" }

        let readOnlyAttr = isReadOnlyTurn ? AtMentionTokens.readOnlyTrue : AtMentionTokens.readOnlyFalse
        var lines: [String] = [
            "<\(AtMentionTokens.subagentDirectiveTagName) \(AtMentionTokens.attributeReadOnly)=\"\(readOnlyAttr)\">",
            "The user explicitly mentioned subagent role(s): \(roleNames.joined(separator: ", ")).",
            "You MUST delegate the corresponding subtasks to these subagents via `delegate_subagent` (dispatching independent read-only tasks in parallel within the same step when appropriate)."
        ]

        if isReadOnlyTurn {
            lines.append("CRITICAL: The current turn is running under Sticky Read-Only mode. Read-only research subagents (e.g. @explorer, @reviewer) are permitted, but mutating subagents (e.g. @implementer write actions) are gated. Direct file mutations will be blocked.")
        } else if hasMutatingRole {
            lines.append("Subagents with write permissions may perform modifications within their designated boundaries.")
        }

        lines.append(AtMentionTokens.subagentDirectiveCloseTag)
        return lines.joined(separator: "\n")
    }
}
