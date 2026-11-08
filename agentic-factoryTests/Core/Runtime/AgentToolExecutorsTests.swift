//
//  AgentToolExecutorsTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные и интеграционные SDD-тесты 5 базовых кодинг-инструментов (read_file, write_file, edit_file, search_codebase, run_command): операции с файлами, защита границ PathCanonicalizer (CVE-2026-48124), read-only доступ к глобальным SKILL.md и исполнение в Seatbelt (AC-4, AC-5 / Zero Magic Tokens)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("5 Core Coding Tool Executors SDD Tests (AC-4, AC-5)", .serialized)
struct AgentToolExecutorsTests {
    private static let tempDirPrefix = "mcpcoop-tools-exec-"
    private static let callID = "call_test_1"
    private static let skillFileName = "SKILL.md"
    private static let globalSkillMarkdown = "# Global Skill Instructions\nUse actors."
    private static let globalSkillHeader = "# Global Skill Instructions"
    private static let greeterRelativePath = "Sources/App/Greeter.swift"
    private static let writeGreeterArgsJSON = #"{"path":"Sources/App/Greeter.swift","content":"struct Greeter {\n    let greeting = \"Hello\"\n}"}"#
    private static let editGreeterArgsJSON = #"{"path":"Sources/App/Greeter.swift","target":"let greeting = \"Hello\"","replacement":"let greeting = \"Hello Agentic Factory\""}"#
    private static let readGreeterArgsJSON = #"{"path":"Sources/App/Greeter.swift","start_line":1,"end_line":3}"#
    private static let expectedReadLine2 = "2:     let greeting = \"Hello Agentic Factory\""
    private static let grepSearchArgsJSON = #"{"query":"Agentic Factory","mode":"grep"}"#
    private static let expectedGrepMatchPrefix = "Sources/App/Greeter.swift:2:"
    private static let globSearchArgsJSON = #"{"query":"Greeter","mode":"glob"}"#
    private static let blockedEnvArgsJSON = #"{"path":".env.local","content":"SECRET=1"}"#
    private static let blockedEscapeArgsJSON = #"{"path":"../../etc/passwd"}"#
    private static let hackedContent = "hacked"
    private static let seatbeltCommandArgsJSON = #"{"command":"echo 'Hello from Seatbelt' && pwd"}"#
    private static let expectedExitCodeZero = "exit_code: 0"
    private static let expectedSeatbeltEcho = "Hello from Seatbelt"
    private static let recursiveSwiftGlobPattern = "**/*.swift"
    private static let expectedNormalizedSwiftPattern = ".swift"
    private static let subpathReadArgsJSON = #"{"path":"App/Greeter.swift","start_line":1,"end_line":3}"#
    private static let subpathEditArgsJSON = #"{"path":"App/Greeter.swift","target":"let greeting = \"Hello Agentic Factory\"","replacement":"let greeting = \"Hello Smart Subpath\""}"#
    private static let subpathNewFileWriteArgsJSON = #"{"path":"App/Descriptor.swift","content":"struct Descriptor {}"}"#
    private static let expectedNewDescriptorRelativePath = "Sources/App/Descriptor.swift"
    private static let phantomRootDescriptorRelativePath = "App/Descriptor.swift"
    private static let subpathSearchArgsJSON = #"{"query":"Agentic Factory","path":"App","file_pattern":"**/*.swift","mode":"grep"}"#
    private static let missingReadArgsJSON = #"{"path":"NonExistentFolder/Missing.swift"}"#
    private static let missingSearchArgsJSON = #"{"query":"Greeter","path":"NonExistentFolder"}"#
    private static let expectedTopDirsHintFragment = "Available top-level directories in workspace: Sources."

    @Test("AC-4: write_file, read_file, edit_file, and search_codebase operate inside WorkspaceAuthority and enforce CVE-2026-48124 boundary")
    func fileToolsLifecycleAndBoundaryProtection() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        let externalSkillDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: workspaceRoot)
            try? FileManager.default.removeItem(at: externalSkillDir)
        }

        let skillFileURL = externalSkillDir.appendingPathComponent(Self.skillFileName)
        try Data(Self.globalSkillMarkdown.utf8).write(to: skillFileURL)

        let context = SandboxTestSupport.makeProjectToolContext(
            rootURL: workspaceRoot,
            allowedReadOnlySkillDirectoryPaths: [externalSkillDir.resolvingSymlinksInPath().path]
        )

        let writeExecutor = WriteFileToolExecutor()
        let readExecutor = ReadFileToolExecutor()
        let editExecutor = EditFileToolExecutor()
        let searchExecutor = SearchCodebaseToolExecutor()

        // 1. write_file создаёт вложенный файл внутри рабочей области
        let writeResult = await writeExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.writeGreeterArgsJSON,
            context: context
        )
        #expect(writeResult.isError == false)
        #expect(writeResult.modifiedRelativePaths == [Self.greeterRelativePath])

        // 2. edit_file точечно заменяет строку в созданном файле
        let editResult = await editExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.editGreeterArgsJSON,
            context: context
        )
        #expect(editResult.isError == false)
        #expect(editResult.modifiedRelativePaths == [Self.greeterRelativePath])

        // 3. read_file читает обновлённый файл с номерами строк
        let readResult = await readExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.readGreeterArgsJSON,
            context: context
        )
        #expect(readResult.isError == false)
        #expect(readResult.content.contains(Self.expectedReadLine2))

        // 4. search_codebase находит строку в режиме grep и имя файла в режиме glob
        let grepResult = await searchExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.grepSearchArgsJSON,
            context: context
        )
        #expect(grepResult.isError == false)
        #expect(grepResult.content.contains(Self.expectedGrepMatchPrefix))

        let globResult = await searchExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.globSearchArgsJSON,
            context: context
        )
        #expect(globResult.isError == false)
        #expect(globResult.content.contains(Self.greeterRelativePath))

        // 5. Блокировка записи в защищённые пути (.env и .git/hooks) и за пределы рабочей области (../../)
        let blockedEnvWrite = await writeExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.blockedEnvArgsJSON,
            context: context
        )
        #expect(blockedEnvWrite.isError == true)

        let blockedEscapeRead = await readExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.blockedEscapeArgsJSON,
            context: context
        )
        #expect(blockedEscapeRead.isError == true)

        // 6. Разрешено read-only чтение активного глобального SKILL.md, но запись туда заблокирована
        let skillReadArgs = "{\"\(AgentToolTokens.pathParam)\":\"\(skillFileURL.path)\"}"
        let skillRead = await readExecutor.execute(
            callID: Self.callID,
            argumentsJSON: skillReadArgs,
            context: context
        )
        #expect(skillRead.isError == false)
        #expect(skillRead.content.contains(Self.globalSkillHeader))

        let blockedSkillWriteArgs = "{\"\(AgentToolTokens.pathParam)\":\"\(skillFileURL.path)\",\"\(AgentToolTokens.contentParam)\":\"\(Self.hackedContent)\"}"
        let blockedSkillWrite = await writeExecutor.execute(
            callID: Self.callID,
            argumentsJSON: blockedSkillWriteArgs,
            context: context
        )
        #expect(blockedSkillWrite.isError == true)

        // 7. ACI Smart Subpath Resolution и нормализация glob (**/*.swift -> .swift)
        #expect(SearchCodebaseToolExecutor.normalizeFilePattern(Self.recursiveSwiftGlobPattern) == Self.expectedNormalizedSwiftPattern)

        let subpathReadResult = await readExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.subpathReadArgsJSON,
            context: context
        )
        #expect(subpathReadResult.isError == false)
        #expect(subpathReadResult.content.contains(Self.expectedReadLine2))

        let subpathSearchResult = await searchExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.subpathSearchArgsJSON,
            context: context
        )
        #expect(subpathSearchResult.isError == false)
        #expect(subpathSearchResult.content.contains(Self.expectedGrepMatchPrefix))

        let subpathEditResult = await editExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.subpathEditArgsJSON,
            context: context
        )
        #expect(subpathEditResult.isError == false)
        #expect(subpathEditResult.modifiedRelativePaths == [Self.greeterRelativePath])

        let subpathNewWriteResult = await writeExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.subpathNewFileWriteArgsJSON,
            context: context
        )
        #expect(subpathNewWriteResult.isError == false)
        #expect(subpathNewWriteResult.modifiedRelativePaths == [Self.expectedNewDescriptorRelativePath])
        #expect(FileManager.default.fileExists(atPath: workspaceRoot.appendingPathComponent(Self.expectedNewDescriptorRelativePath).path))
        #expect(!FileManager.default.fileExists(atPath: workspaceRoot.appendingPathComponent(Self.phantomRootDescriptorRelativePath).path))

        // 8. Actionable ACI Error Feedback при обращении к несуществующему пути
        let missingReadResult = await readExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.missingReadArgsJSON,
            context: context
        )
        #expect(missingReadResult.isError == true)
        #expect(missingReadResult.content.contains(Self.expectedTopDirsHintFragment))

        let missingSearchResult = await searchExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.missingSearchArgsJSON,
            context: context
        )
        #expect(missingSearchResult.isError == true)
        #expect(missingSearchResult.content.contains(Self.expectedTopDirsHintFragment))
    }

    @Test("AC-5: run_command executes inside Seatbelt sandbox and returns exit_code, stdout, and stderr")
    func runCommandExecutesInSeatbeltSandbox() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let context = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let runExecutor = RunCommandToolExecutor()
        let result = await runExecutor.execute(
            callID: Self.callID,
            argumentsJSON: Self.seatbeltCommandArgsJSON,
            context: context
        )
        #expect(result.isError == false)
        #expect(result.content.contains(Self.expectedExitCodeZero))
        #expect(result.content.contains(Self.expectedSeatbeltEcho))
    }
}
