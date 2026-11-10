//
//  HarnessLearningWriter.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness/Parsers
//  Сервис безопасной атомарной записи артефактов харнеса (/learn): SKILL.md и Rule .md в локальный (.agents/) или глобальный (~/.mcp-coop/config/) контур (SDD AC-9 / Zero-Trust Sandbox / SRP / Sendable / Zero Magic)
//

import Foundation

/// Ошибки безопасной хост-записи артефактов команды `/learn` вне песочницы агента (`AC-9`).
public enum HarnessLearningWriteError: LocalizedError, Sendable, Equatable {
    case missingLocalWorkspace
    case invalidContentEncoding
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingLocalWorkspace:
            return "Local workspace authority is required to persist learning proposals to .agents/."
        case .invalidContentEncoding:
            return "Failed to encode proposal markdown content as UTF-8 data."
        case let .writeFailed(reason):
            return "Failed to atomically write harness artifact to disk: \(reason)"
        }
    }
}

/// Атомарный хост-писатель артефактов харнеса (`SKILL.md` и `rules/*.md`), реализующий Zero-Trust сохранение для `/learn` (`AC-9`).
nonisolated public struct HarnessLearningWriter: HarnessLearningWriting, Sendable {
    public init() {}

    /// Сохраняет подтверждённое пользователем предложение `/learn` в локальную (`.agents/`) или глобальную (`~/.mcp-coop/config/`) директорию.
    public func persistProposal(
        _ proposal: HarnessLearnProposal,
        targetScope: HarnessScope,
        workspaceAuthority: WorkspaceAuthority?,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) throws -> HarnessLearnWriteResult {
        let slug = SlashCommandTokens.sanitizeSlug(proposal.suggestedSlug)

        let targetFileURL: URL
        switch targetScope {
        case .local:
            guard let authority = workspaceAuthority, !authority.mode.isScratch else {
                throw HarnessLearningWriteError.missingLocalWorkspace
            }
            let localRootURL = authority.projectRootDirectoryURL
                .resolvingSymlinksInPath()
                .standardizedFileURL
            targetFileURL = resolveLocalTargetFileURL(
                rootURL: localRootURL,
                kind: proposal.kind,
                slug: slug
            )

        case .global:
            targetFileURL = resolveGlobalTargetFileURL(
                homeDirectoryURL: homeDirectoryURL,
                kind: proposal.kind,
                slug: slug
            )
        }

        let directoryURL = targetFileURL.deletingLastPathComponent()
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: directoryURL)
        } catch {
            throw HarnessLearningWriteError.writeFailed(error.localizedDescription)
        }

        guard let data = proposal.markdownContent.data(using: .utf8) else {
            throw HarnessLearningWriteError.invalidContentEncoding
        }

        do {
            try data.write(to: targetFileURL, options: .atomic)
        } catch {
            throw HarnessLearningWriteError.writeFailed(error.localizedDescription)
        }

        return HarnessLearnWriteResult(
            writtenFileURL: targetFileURL,
            scope: targetScope,
            kind: proposal.kind,
            slug: slug
        )
    }

    // MARK: - Вычисление целевых путей (AC-9)

    private func resolveLocalTargetFileURL(
        rootURL: URL,
        kind: HarnessLearnArtifactKind,
        slug: String
    ) -> URL {
        let agentsDirURL = rootURL.appendingPathComponent(
            SandboxTokens.agentsHiddenFolderName,
            isDirectory: true
        )

        switch kind {
        case .skill:
            return agentsDirURL
                .appendingPathComponent(SandboxTokens.skillsFolderName, isDirectory: true)
                .appendingPathComponent(slug, isDirectory: true)
                .appendingPathComponent(SandboxTokens.skillMarkdownFileName, isDirectory: false)

        case .rule:
            return agentsDirURL
                .appendingPathComponent(SandboxTokens.rulesFolderName, isDirectory: true)
                .appendingPathComponent("\(slug).\(SandboxTokens.markdownFileExtension)", isDirectory: false)
        }
    }

    private func resolveGlobalTargetFileURL(
        homeDirectoryURL: URL,
        kind: HarnessLearnArtifactKind,
        slug: String
    ) -> URL {
        switch kind {
        case .skill:
            return SandboxTokens.skillsConfigRootURL(homeDirectoryURL: homeDirectoryURL)
                .appendingPathComponent(slug, isDirectory: true)
                .appendingPathComponent(SandboxTokens.skillMarkdownFileName, isDirectory: false)

        case .rule:
            return SandboxTokens.rulesConfigRootURL(homeDirectoryURL: homeDirectoryURL)
                .appendingPathComponent("\(slug).\(SandboxTokens.markdownFileExtension)", isDirectory: false)
        }
    }
}
