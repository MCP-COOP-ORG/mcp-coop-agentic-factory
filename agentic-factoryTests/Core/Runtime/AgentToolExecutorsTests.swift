//
//  AgentToolExecutorsTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные и интеграционные SDD-тесты 5 базовых кодинг-инструментов (read_file, write_file, edit_file, search_codebase, run_command): операции с файлами, защита границ PathCanonicalizer (CVE-2026-48124), read-only доступ к глобальным SKILL.md и исполнение в Seatbelt (AC-4, AC-5)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("5 Core Coding Tool Executors SDD Tests (AC-4, AC-5)", .serialized)
struct AgentToolExecutorsTests {
    private static let tempDirPrefix = "mcpcoop-tools-exec-"
    private static let callID = "call_test_1"

    @Test("AC-4: write_file, read_file, edit_file, and search_codebase operate inside WorkspaceAuthority and enforce CVE-2026-48124 boundary")
    func fileToolsLifecycleAndBoundaryProtection() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        let externalSkillDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: workspaceRoot)
            try? FileManager.default.removeItem(at: externalSkillDir)
        }

        let skillFileURL = externalSkillDir.appendingPathComponent("SKILL.md")
        try Data("# Global Skill Instructions\nUse actors.".utf8).write(to: skillFileURL)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceRoot.path),
            rootDirectoryURL: workspaceRoot
        )
        let context = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            workspaceAuthority: authority,
            allowedReadOnlySkillDirectoryPaths: [externalSkillDir.resolvingSymlinksInPath().path]
        )

        let writeExecutor = WriteFileToolExecutor()
        let readExecutor = ReadFileToolExecutor()
        let editExecutor = EditFileToolExecutor()
        let searchExecutor = SearchCodebaseToolExecutor()

        // 1. write_file создаёт вложенный файл внутри рабочей области
        let writeResult = await writeExecutor.execute(
            callID: Self.callID,
            argumentsJSON: #"{"path":"Sources/App/Greeter.swift","content":"struct Greeter {\n    let greeting = \"Hello\"\n}"}"#,
            context: context
        )
        #expect(writeResult.isError == false)
        #expect(writeResult.modifiedRelativePaths == ["Sources/App/Greeter.swift"])

        // 2. edit_file точечно заменяет строку в созданном файле
        let editResult = await editExecutor.execute(
            callID: Self.callID,
            argumentsJSON: #"{"path":"Sources/App/Greeter.swift","target":"let greeting = \"Hello\"","replacement":"let greeting = \"Hello Agentic Factory\""}"#,
            context: context
        )
        #expect(editResult.isError == false)
        #expect(editResult.modifiedRelativePaths == ["Sources/App/Greeter.swift"])

        // 3. read_file читает обновлённый файл с номерами строк
        let readResult = await readExecutor.execute(
            callID: Self.callID,
            argumentsJSON: #"{"path":"Sources/App/Greeter.swift","start_line":1,"end_line":3}"#,
            context: context
        )
        #expect(readResult.isError == false)
        #expect(readResult.content.contains("2:     let greeting = \"Hello Agentic Factory\""))

        // 4. search_codebase находит строку в режиме grep и имя файла в режиме glob
        let grepResult = await searchExecutor.execute(
            callID: Self.callID,
            argumentsJSON: #"{"query":"Agentic Factory","mode":"grep"}"#,
            context: context
        )
        #expect(grepResult.isError == false)
        #expect(grepResult.content.contains("Sources/App/Greeter.swift:2:"))

        let globResult = await searchExecutor.execute(
            callID: Self.callID,
            argumentsJSON: #"{"query":"Greeter","mode":"glob"}"#,
            context: context
        )
        #expect(globResult.isError == false)
        #expect(globResult.content.contains("Sources/App/Greeter.swift"))

        // 5. Блокировка записи в защищённые пути (.env и .git/hooks) и за пределы рабочей области (../../)
        let blockedEnvWrite = await writeExecutor.execute(
            callID: Self.callID,
            argumentsJSON: #"{"path":".env.local","content":"SECRET=1"}"#,
            context: context
        )
        #expect(blockedEnvWrite.isError == true)

        let blockedEscapeRead = await readExecutor.execute(
            callID: Self.callID,
            argumentsJSON: #"{"path":"../../etc/passwd"}"#,
            context: context
        )
        #expect(blockedEscapeRead.isError == true)

        // 6. Разрешено read-only чтение активного глобального SKILL.md, но запись туда заблокирована
        let skillRead = await readExecutor.execute(
            callID: Self.callID,
            argumentsJSON: "{\"path\":\"\(skillFileURL.path)\"}",
            context: context
        )
        #expect(skillRead.isError == false)
        #expect(skillRead.content.contains("# Global Skill Instructions"))

        let blockedSkillWrite = await writeExecutor.execute(
            callID: Self.callID,
            argumentsJSON: "{\"path\":\"\(skillFileURL.path)\",\"content\":\"hacked\"}",
            context: context
        )
        #expect(blockedSkillWrite.isError == true)
    }

    @Test("AC-5: run_command executes inside Seatbelt sandbox and returns exit_code, stdout, and stderr")
    func runCommandExecutesInSeatbeltSandbox() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceRoot.path),
            rootDirectoryURL: workspaceRoot
        )
        let context = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            workspaceAuthority: authority
        )

        let runExecutor = RunCommandToolExecutor()
        let result = await runExecutor.execute(
            callID: Self.callID,
            argumentsJSON: #"{"command":"echo 'Hello from Seatbelt' && pwd"}"#,
            context: context
        )
        #expect(result.isError == false)
        #expect(result.content.contains("exit_code: 0"))
        #expect(result.content.contains("Hello from Seatbelt"))
    }
}
