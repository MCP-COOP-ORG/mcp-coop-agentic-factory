// ABOUTME: EngineSandbox/Boundary/WorkspaceFileDiffProvider.swift
// ROLE: Построение документов диффа (AgentFileDiffDocument) на основе git diff --unified=0 для Git и Anchored Myers для APFS/Scratch.
// BOUNDARIES: nonisolated; запрещены модификация файлов рабочей области, сетевые вызовы и платформенные UI-фреймворки.
// CONTEXT: Преобразует дельты файлов в структурированные диффы поверх SafeGitCommandRunner и PathCanonicalizer для ревью изменений.

package import Domain
import Foundation

/// Безопасный провайдер построения документов диффа (`AgentFileDiffDocument`) для изменённых файлов рабочей области.
/// Поддерживает Git-репозитории и `git worktree`, изолированные APFS CoW-снапшоты и `Scratch`-песочницы.
package struct WorkspaceFileDiffProvider: Sendable {
    private let gitRunner: SafeGitCommandRunner
    private let canonicalizer: PathCanonicalizer

    package init(
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner(),
        canonicalizer: PathCanonicalizer = PathCanonicalizer()
    ) {
        self.gitRunner = gitRunner
        self.canonicalizer = canonicalizer
    }

    /// Строит упорядоченный по алфавиту (`A -> Z`) массив документов диффа для всех переданных файлов рабочей области.
    package func buildDiffDocuments(
        for files: [AgentChangedFileItem],
        authority: WorkspaceAuthority
    ) -> [AgentFileDiffDocument] {
        let sortedFiles = AgentChangedFileItem.sortDeterministically(files)
        return sortedFiles.map { fileItem in
            buildDiffDocument(for: fileItem, authority: authority)
        }
    }

    /// Строит структурированный документ диффа `AgentFileDiffDocument` для одного изменённого файла.
    package func buildDiffDocument(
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
        let gitLineEdits: (removedOld: Set<Int>, insertedNew: Set<Int>)? = if !isBinary,
                                                                              isGitRepo,
                                                                              fileItem.kind == .modified,
                                                                              !oldContent.lines.isEmpty,
                                                                              !newContent.lines.isEmpty {
            collectGitModifiedLineNumbers(
                relativePath: fileItem.relativePath,
                in: rootURL
            )
        } else {
            nil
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

    // MARK: - Приватные помощники чтения версий файла и извлечения строк из Git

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
