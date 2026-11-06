//
//  WorkspaceFileDiffProvider.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Безопасный провайдер построения документов диффа (AgentFileDiffDocument) с единым источником правды git diff --unified=0 для Git-репозиториев и Anchored Myers для APFS CoW / Scratch (AC-1, AC-3 / SRP / DRY / Zero Magic Strings)
//

import Foundation

/// Безопасный провайдер построения документов диффа (`AgentFileDiffDocument`) для изменённых файлов рабочей области (`AC-1`, `AC-3`).
/// Поддерживает:
/// 1. Git-репозитории и связанные `git worktree` (чтение базовой версии из `HEAD:<relativePath>` и точных изменённых номеров строк из `git diff --unified=0` для 100% консистентности с `Inspector -> Changes`).
/// 2. Изолированные APFS CoW-снапшоты без Git (чтение базовой версии из родительской папки проекта).
/// 3. `Scratch`-песочницы (показ новых текстовых файлов с проверкой на бинарность и лимитом `<= 1 MB`).
nonisolated public struct WorkspaceFileDiffProvider: WorkspaceFileDiffProviding, Sendable {
    private let gitRunner: SafeGitCommandRunner
    private let canonicalizer: PathCanonicalizer

    public init(
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner(),
        canonicalizer: PathCanonicalizer = PathCanonicalizer()
    ) {
        self.gitRunner = gitRunner
        self.canonicalizer = canonicalizer
    }

    /// Строит упорядоченный по алфавиту (`A -> Z`) массив документов диффа для всех переданных файлов рабочей области (`AC-1`).
    public func buildDiffDocuments(
        for files: [AgentChangedFileItem],
        authority: WorkspaceAuthority
    ) -> [AgentFileDiffDocument] {
        let sortedFiles = AgentChangedFileItem.sortDeterministically(files)
        return sortedFiles.map { fileItem in
            buildDiffDocument(for: fileItem, authority: authority)
        }
    }

    /// Строит структурированный документ диффа `AgentFileDiffDocument` для одного изменённого файла (`AC-3`).
    public func buildDiffDocument(
        for fileItem: AgentChangedFileItem,
        authority: WorkspaceAuthority
    ) -> AgentFileDiffDocument {
        let rootURL = authority.effectiveRootURL(for: fileItem)
        let isGitRepo = gitRunner.isGitRepository(at: rootURL)

        let oldContent = loadOldFileContent(
            for: fileItem,
            rootURL: rootURL,
            isGitRepo: isGitRepo,
            authority: authority
        )
        let newContent = loadNewFileContent(
            for: fileItem,
            rootURL: rootURL,
            authority: authority
        )

        let isBinary = oldContent.isBinary || newContent.isBinary
        let gitLineEdits: (removedOld: Set<Int>, insertedNew: Set<Int>)?
        if !isBinary,
           isGitRepo,
           fileItem.kind == .modified,
           !oldContent.lines.isEmpty,
           !newContent.lines.isEmpty {
            gitLineEdits = collectGitModifiedLineNumbers(
                relativePath: fileItem.relativePath,
                in: rootURL
            )
        } else {
            gitLineEdits = nil
        }

        return AgentFileDiffDocument.build(
            for: fileItem,
            oldLines: oldContent.lines,
            newLines: newContent.lines,
            knownRemovedOldLineNumbers: gitLineEdits?.removedOld,
            knownInsertedNewLineNumbers: gitLineEdits?.insertedNew,
            isBinary: isBinary
        )
    }

    // MARK: - Приватные помощники чтения версий файла и получения номеров строк из Git

    private func collectGitModifiedLineNumbers(
        relativePath: String,
        in rootURL: URL
    ) -> (removedOld: Set<Int>, insertedNew: Set<Int>)? {
        guard !relativePath.isEmpty else {
            return nil
        }

        let headDiff = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandDiff,
                SandboxTokens.gitFlagUnifiedZero,
                SandboxTokens.gitHeadRefLiteral,
                SandboxTokens.gitPathspecSeparator,
                relativePath
            ],
            in: rootURL
        )
        if headDiff.isSuccess {
            return SandboxTokens.parseGitUnifiedZeroLineNumbers(from: headDiff.stdoutUTF8)
        }

        let unstagedDiff = gitRunner.runGit(
            subcommandArguments: [
                SandboxTokens.gitSubcommandDiff,
                SandboxTokens.gitFlagUnifiedZero,
                SandboxTokens.gitPathspecSeparator,
                relativePath
            ],
            in: rootURL
        )
        if unstagedDiff.isSuccess {
            return SandboxTokens.parseGitUnifiedZeroLineNumbers(from: unstagedDiff.stdoutUTF8)
        }

        return nil
    }

    private func loadOldFileContent(
        for fileItem: AgentChangedFileItem,
        rootURL: URL,
        isGitRepo: Bool,
        authority: WorkspaceAuthority
    ) -> SandboxTokens.TextFileInspectionResult {
        guard fileItem.kind != .added else {
            return .empty
        }

        let relativePath = fileItem.relativePath
        guard !relativePath.isEmpty else {
            return .empty
        }

        if isGitRepo {
            let headObjectSpec = "\(SandboxTokens.gitHeadRefLiteral)\(SandboxTokens.gitRevisionSeparator)\(relativePath)"
            let headShow = gitRunner.runGit(
                subcommandArguments: [SandboxTokens.gitSubcommandShow, headObjectSpec],
                in: rootURL
            )
            if headShow.isSuccess {
                return SandboxTokens.inspectRawTextData(headShow.stdout)
            }

            let indexObjectSpec = "\(SandboxTokens.gitIndexObjectPrefix)\(relativePath)"
            let indexShow = gitRunner.runGit(
                subcommandArguments: [SandboxTokens.gitSubcommandShow, indexObjectSpec],
                in: rootURL
            )
            if indexShow.isSuccess {
                return SandboxTokens.inspectRawTextData(indexShow.stdout)
            }
            return .empty
        }

        let projectRootURL = authority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        if authority.isIsolatedWorktreeActive,
           projectRootURL.path != rootURL.path {
            let baseFileURL = projectRootURL.appendingPathComponent(relativePath)
            let baseAuthority = authority.replacingRootDirectory(projectRootURL, preserveCheckoutContext: false)
            if let validatedBaseURL = try? canonicalizer.validatePath(
                baseFileURL,
                intent: .read,
                authority: baseAuthority
            ) {
                return SandboxTokens.inspectTextFile(at: validatedBaseURL)
            }
        }

        return .empty
    }

    private func loadNewFileContent(
        for fileItem: AgentChangedFileItem,
        rootURL: URL,
        authority: WorkspaceAuthority
    ) -> SandboxTokens.TextFileInspectionResult {
        guard fileItem.kind != .deleted else {
            return .empty
        }

        let candidateURL = rootURL.appendingPathComponent(fileItem.relativePath)
        let validationAuthority = authority.replacingRootDirectory(rootURL)

        guard let validatedURL = try? canonicalizer.validatePath(
            candidateURL,
            intent: .read,
            authority: validationAuthority
        ) else {
            return .empty
        }

        return SandboxTokens.inspectTextFile(at: validatedURL)
    }
}
