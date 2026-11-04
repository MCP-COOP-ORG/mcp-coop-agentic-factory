//
//  SandboxTestSupport.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Единый тестовый инструментарий песочницы, файловой границы и рантайма: создание канонических временных директорий, инициализация тестовых Git-репозиториев и общие константы (100% DRY / Zero Magic Numbers & Strings)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

nonisolated enum SandboxTestSupport {
    static let defaultTempPrefix = "mcpcoop-tests-"
    static let permissionMask: Int = 0o777
    static let firstSubagentIndex: Int = 1
    static let secondSubagentIndex: Int = 2
    static let expectedSuccessExitCode: Int32 = 0

    // MARK: - Git CLI Tokens (Zero Magic Strings)

    static let gitInitSubcommand = "init"
    static let gitQuietFlag = "-q"
    static let gitConfigSubcommand = "config"
    static let gitAddSubcommand = "add"
    static let gitCommitSubcommand = "commit"
    static let gitCommitMessageFlag = "-m"
    static let gitUserEmailKey = "user.email"
    static let gitUserEmailValue = "agent@mcpcoop.local"
    static let gitUserNameKey = "user.name"
    static let gitUserNameValue = "MCP Agent"
    static let initialCommitMessage = "Initial commit"

    // MARK: - Shared Directory & Git Helpers (100% DRY)

    /// Создаёт изолированную временную директорию и возвращает её канонический URL.
    static func makeTemporaryDirectory(prefix: String = defaultTempPrefix) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.resolvingSymlinksInPath().standardizedFileURL
    }

    /// Выполняет команду `/usr/bin/git` на хосте внутри `directoryURL` и проверяет нулевой код возврата.
    static func runHostGit(arguments: [String], in directoryURL: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: SandboxTokens.gitBinaryPath)
        process.arguments = arguments
        process.currentDirectoryURL = directoryURL
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == expectedSuccessExitCode)
    }

    /// Инициализирует локальный Git-репозиторий с тестовым `user.name` / `user.email` и опциональным первым коммитом.
    static func initializeGitRepository(
        at directoryURL: URL,
        initialTrackedFileName: String? = nil,
        commitAllInitialFiles: Bool = false
    ) throws {
        try runHostGit(arguments: [gitInitSubcommand, gitQuietFlag], in: directoryURL)
        try runHostGit(arguments: [gitConfigSubcommand, gitUserEmailKey, gitUserEmailValue], in: directoryURL)
        try runHostGit(arguments: [gitConfigSubcommand, gitUserNameKey, gitUserNameValue], in: directoryURL)
        if commitAllInitialFiles {
            try runHostGit(
                arguments: [gitAddSubcommand, InspectorFileSyntaxTokens.rootDirectoryFallback],
                in: directoryURL
            )
            try runHostGit(
                arguments: [gitCommitSubcommand, gitQuietFlag, gitCommitMessageFlag, initialCommitMessage],
                in: directoryURL
            )
        } else if let initialTrackedFileName {
            try runHostGit(arguments: [gitAddSubcommand, initialTrackedFileName], in: directoryURL)
            try runHostGit(
                arguments: [gitCommitSubcommand, gitQuietFlag, gitCommitMessageFlag, initialCommitMessage],
                in: directoryURL
            )
        }
    }

    /// Создаёт тестовый `WorkspaceAuthority` в режиме `.projectFolder` (`100% DRY`).
    static func makeProjectAuthority(rootURL: URL, sessionID: UUID = UUID()) -> WorkspaceAuthority {
        WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL
        )
    }

    /// Создаёт изолированный `AgentToolExecutionContext` для тестирования инструментов (`100% DRY`).
    static func makeProjectToolContext(
        rootURL: URL,
        actorTag: AgentActorTag = .mainAgent,
        allowedReadOnlySkillDirectoryPaths: [String] = []
    ) -> AgentToolExecutionContext {
        let authority = makeProjectAuthority(rootURL: rootURL)
        return AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            workspaceAuthority: authority,
            allowedReadOnlySkillDirectoryPaths: allowedReadOnlySkillDirectoryPaths
        )
    }
}
