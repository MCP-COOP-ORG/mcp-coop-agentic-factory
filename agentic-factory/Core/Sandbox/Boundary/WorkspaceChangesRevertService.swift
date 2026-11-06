//
//  WorkspaceChangesRevertService.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Безопасный сервис точечного и полного отката незакоммиченных изменений в рабочей области (Revert File / Revert All Changes) с валидацией границ PathCanonicalizer (AC-5 / SRP / DRY / Zero Magic Strings)
//

import Foundation

/// Безопасный сервис отката незакоммиченных изменений одного или всех файлов рабочей области (`AC-5`).
/// В Git-репозиториях и связанных `git worktree`:
/// - для `.modified` и `.deleted` восстанавливает файл из `HEAD` (или индекса, если в репозитории ещё нет коммитов) через `SafeGitCommandRunner`,
/// - для `.added` снимает файл с индекса (`git rm -f --cached --ignore-unmatch`) и удаляет рабочий файл внутри границы `PathCanonicalizer`.
/// В не-Git рабочих областях (`Scratch` и APFS CoW-снапшоты):
/// - при активном APFS-снапшоте восстанавливает копию из базовой папки проекта,
/// - для `.added` безопасно удаляет новый файл с диска.
nonisolated public struct WorkspaceChangesRevertService: WorkspaceChangesReverting, Sendable {
    private let gitRunner: SafeGitCommandRunner
    private let canonicalizer: PathCanonicalizer

    public init(
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner(),
        canonicalizer: PathCanonicalizer = PathCanonicalizer()
    ) {
        self.gitRunner = gitRunner
        self.canonicalizer = canonicalizer
    }

    /// Откатывает изменения одного файла рабочей области (`Revert File` — `AC-5`).
    @discardableResult
    public func revertFile(
        _ fileItem: AgentChangedFileItem,
        authority: WorkspaceAuthority
    ) -> Bool {
        let relativePath = fileItem.relativePath
        guard !relativePath.isEmpty,
              !ProtectedPathPolicy.isWriteProtected(relativePath: relativePath) else {
            return false
        }

        let rootURL = authority.effectiveRootURL(for: fileItem)
        guard FileManager.default.fileExists(atPath: rootURL.path) else {
            return false
        }

        if gitRunner.isGitRepository(at: rootURL) {
            return revertGitFile(
                fileItem,
                relativePath: relativePath,
                rootURL: rootURL,
                authority: authority
            )
        }

        return revertNonGitFile(
            fileItem,
            relativePath: relativePath,
            rootURL: rootURL,
            authority: authority
        )
    }

    /// Откатывает все незакоммиченные изменения переданного списка файлов (`Revert All Changes` — `AC-5`).
    /// Возвращает количество успешно откаченных файлов.
    @discardableResult
    public func revertAllFiles(
        _ files: [AgentChangedFileItem],
        authority: WorkspaceAuthority
    ) -> Int {
        var revertedCount = 0
        for fileItem in files {
            if revertFile(fileItem, authority: authority) {
                revertedCount += 1
            }
        }
        return revertedCount
    }

    // MARK: - Приватная реализация отката для Git и Non-Git рабочих областей

    private func revertGitFile(
        _ fileItem: AgentChangedFileItem,
        relativePath: String,
        rootURL: URL,
        authority: WorkspaceAuthority
    ) -> Bool {
        switch fileItem.kind {
        case .added:
            _ = gitRunner.runGit(
                subcommandArguments: [
                    SandboxTokens.gitSubcommandRm,
                    SandboxTokens.gitFlagForceShort,
                    SandboxTokens.gitFlagCached,
                    SandboxTokens.gitFlagIgnoreUnmatch,
                    SandboxTokens.gitPathspecSeparator,
                    relativePath
                ],
                in: rootURL
            )
            return removeWorkingTreeFileIfSafe(
                relativePath: relativePath,
                rootURL: rootURL,
                authority: authority
            )

        case .modified, .deleted:
            let headCheckout = gitRunner.runGit(
                subcommandArguments: [
                    SandboxTokens.gitSubcommandCheckout,
                    SandboxTokens.gitHeadRefLiteral,
                    SandboxTokens.gitPathspecSeparator,
                    relativePath
                ],
                in: rootURL
            )
            if headCheckout.isSuccess {
                return true
            }

            let indexCheckout = gitRunner.runGit(
                subcommandArguments: [
                    SandboxTokens.gitSubcommandCheckout,
                    SandboxTokens.gitPathspecSeparator,
                    relativePath
                ],
                in: rootURL
            )
            return indexCheckout.isSuccess
        }
    }

    private func revertNonGitFile(
        _ fileItem: AgentChangedFileItem,
        relativePath: String,
        rootURL: URL,
        authority: WorkspaceAuthority
    ) -> Bool {
        let projectRootURL = authority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let hasBaseSnapshot = authority.isIsolatedWorktreeActive && projectRootURL.path != rootURL.path

        switch fileItem.kind {
        case .added:
            return removeWorkingTreeFileIfSafe(
                relativePath: relativePath,
                rootURL: rootURL,
                authority: authority
            )

        case .modified, .deleted:
            guard hasBaseSnapshot else {
                if fileItem.kind == .modified {
                    return removeWorkingTreeFileIfSafe(
                        relativePath: relativePath,
                        rootURL: rootURL,
                        authority: authority
                    )
                }
                return false
            }

            let baseFileURL = projectRootURL.appendingPathComponent(relativePath)
            let baseAuthority = authority.replacingRootDirectory(projectRootURL, preserveCheckoutContext: false)
            guard let validatedBaseURL = try? canonicalizer.validatePath(
                baseFileURL,
                intent: .read,
                authority: baseAuthority
            ),
            let baseData = try? Data(contentsOf: validatedBaseURL) else {
                return false
            }

            let targetCandidateURL = rootURL.appendingPathComponent(relativePath)
            let targetAuthority = authority.replacingRootDirectory(rootURL)
            let parentDirURL = targetCandidateURL.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: parentDirURL, withIntermediateDirectories: true)

            guard let validatedTargetURL = try? canonicalizer.validatePath(
                targetCandidateURL,
                intent: .write,
                authority: targetAuthority
            ) else {
                return false
            }

            do {
                try baseData.write(to: validatedTargetURL, options: .atomic)
                return true
            } catch {
                return false
            }
        }
    }

    private func removeWorkingTreeFileIfSafe(
        relativePath: String,
        rootURL: URL,
        authority: WorkspaceAuthority
    ) -> Bool {
        let candidateURL = rootURL.appendingPathComponent(relativePath)
        let validationAuthority = authority.replacingRootDirectory(rootURL)
        guard let validatedURL = try? canonicalizer.validatePath(
            candidateURL,
            intent: .write,
            authority: validationAuthority
        ) else {
            return false
        }

        guard FileManager.default.fileExists(atPath: validatedURL.path) else {
            return true
        }

        do {
            try FileManager.default.removeItem(at: validatedURL)
            return true
        } catch {
            return false
        }
    }
}
