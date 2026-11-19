// ABOUTME: EngineSandboxTests/GitBranchListAndCheckoutTests.swift
// ROLE: Юнит-тесты для SafeGitCommandRunner.listLocalBranches, sortBranchesWithMainFirst и checkoutBranch с временным git-репозиторием.
// BOUNDARIES: Изолированные тесты во временной директории без мутации рабочего репозитория проекта.
// CONTEXT: Модуль EngineSandboxTests пакета AgenticFactoryKit.

@testable import EngineSandbox
import Foundation
import Testing

@Suite("EngineSandbox Git Branch List & Checkout Tests")
struct GitBranchListAndCheckoutTests {
    private func makeTempGitRepo() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mcp-coop-git-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let runner = SafeGitCommandRunner()
        _ = runner.runGit(subcommandArguments: ["init", "-b", "main"], in: dir)
        _ = runner.runGit(subcommandArguments: ["config", "user.email", "test@example.com"], in: dir)
        _ = runner.runGit(subcommandArguments: ["config", "user.name", "Test User"], in: dir)

        let readme = dir.appendingPathComponent("README.md")
        try Data("hello".utf8).write(to: readme)
        _ = runner.runGit(subcommandArguments: ["add", "README.md"], in: dir)
        _ = runner.runGit(subcommandArguments: ["commit", "-m", "init"], in: dir)
        return dir
    }

    @Test("listLocalBranches places main first and sorts other branches alphabetically")
    func listLocalBranchesMainFirst() throws {
        let repo = try makeTempGitRepo()
        defer { try? FileManager.default.removeItem(at: repo) }

        let runner = SafeGitCommandRunner()
        _ = runner.runGit(subcommandArguments: ["branch", "zeta"], in: repo)
        _ = runner.runGit(subcommandArguments: ["branch", "alpha"], in: repo)

        let branches = runner.listLocalBranches(in: repo)
        #expect(branches == ["main", "alpha", "zeta"])
    }

    @Test("checkoutBranch switches HEAD and rejects unsafe branch arguments")
    func checkoutBranchAndRejectInjection() throws {
        let repo = try makeTempGitRepo()
        defer { try? FileManager.default.removeItem(at: repo) }

        let runner = SafeGitCommandRunner()
        _ = runner.runGit(subcommandArguments: ["branch", "feature/ui"], in: repo)

        let switchResult = runner.checkoutBranch("feature/ui", in: repo)
        #expect(switchResult.isSuccess)
        #expect(runner.detectCurrentBranch(in: repo) == "feature/ui")

        let flagInjection = runner.checkoutBranch("--force", in: repo)
        #expect(!flagInjection.isSuccess)

        let rangeInjection = runner.checkoutBranch("main..feature/ui", in: repo)
        #expect(!rangeInjection.isSuccess)
        #expect(runner.detectCurrentBranch(in: repo) == "feature/ui")
    }

    @Test("commitAllChanges rejects blank message and commits staged changes")
    func commitAllChangesGuardAndCommit() throws {
        let repo = try makeTempGitRepo()
        defer { try? FileManager.default.removeItem(at: repo) }

        let runner = SafeGitCommandRunner()
        let emptyCommit = runner.commitAllChanges(message: "   ", in: repo)
        #expect(!emptyCommit.isSuccess)

        let newFile = repo.appendingPathComponent("note.txt")
        try "hello".write(to: newFile, atomically: true, encoding: .utf8)

        let commitResult = runner.commitAllChanges(message: "Add note", in: repo)
        #expect(commitResult.isSuccess)

        let status = runner.runGit(subcommandArguments: ["status", "--porcelain"], in: repo)
        #expect(status.isSuccess)
        #expect(status.stdoutUTF8.isEmpty)
    }
}
