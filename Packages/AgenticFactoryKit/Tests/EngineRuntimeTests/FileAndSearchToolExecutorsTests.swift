// ABOUTME: EngineRuntimeTests/FileAndSearchToolExecutorsTests.swift
// ROLE: Модульные тесты файловых и поисковых исполнителей (read_file, write_file, edit_file, search_codebase) и Read-Cache.
// BOUNDARIES: Работает исключительно во временной изолированной директории без внешних процессов и UI.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("File & Search Tool Executors with Read-Cache")
struct FileAndSearchToolExecutorsTests {
    private func makeIsolatedWorkspace() throws -> (rootURL: URL, context: AgentToolExecutionContext) {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-tools-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL
        )
        let context = AgentToolExecutionContext(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority,
            activeModuleKind: .execution,
            isExecutionModuleActive: true
        )
        return (rootURL, context)
    }

    @Test
    func `ReadFileToolExecutor paginates line ranges and deduplicates unchanged reads via ETag Read-Cache`(
    ) async throws {
        let (rootURL, context) = try makeIsolatedWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let sampleURL = rootURL.appendingPathComponent("Sources/Sample.swift")
        try FileManager.default.createDirectory(
            at: sampleURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let lines = (1 ... 30).map { "let configurationParameterValue_\($0) = \"default_endpoint_segment_\($0)\"" }
            .joined(separator: "\n")
        try Data(lines.utf8).write(to: sampleURL)

        let cacheStore = ToolOutputReadCacheStore()
        let executor = ReadFileToolExecutor(readCacheStore: cacheStore)

        let rangeResult = await executor.execute(
            callID: "call-range",
            argumentsJSON: #"{"path":"Sources/Sample.swift","start_line":5,"end_line":8}"#,
            context: context
        )
        #expect(!rangeResult.isError)
        #expect(rangeResult.content.contains("Showing lines 5-8 of 30"))
        #expect(rangeResult.content.contains("5: let configurationParameterValue_5"))
        #expect(!rangeResult.content.contains("9: let configurationParameterValue_9"))

        let fullFirstRead = await executor.execute(
            callID: "call-1",
            argumentsJSON: #"{"path":"Sources/Sample.swift"}"#,
            context: context
        )
        let cachedRepeat = await executor.execute(
            callID: "call-2",
            argumentsJSON: #"{"path":"Sources/Sample.swift"}"#,
            context: context
        )
        #expect(!cachedRepeat.isError)
        #expect(cachedRepeat.content != fullFirstRead.content)

        let updatedLines = (1 ... 30).map { "let modifiedParameterValue_\($0) = \($0 * 10)" }.joined(separator: "\n")
        try Data(updatedLines.utf8).write(to: sampleURL)

        let bustedAfterDiskChange = await executor.execute(
            callID: "call-3",
            argumentsJSON: #"{"path":"Sources/Sample.swift"}"#,
            context: context
        )
        #expect(!bustedAfterDiskChange.isError)
        #expect(bustedAfterDiskChange.content.contains("5: let modifiedParameterValue_5 = 50"))
    }

    @Test
    func `WriteFileToolExecutor and EditFileToolExecutor block protected paths and invalidate Read-Cache`(
    ) async throws {
        let (rootURL, context) = try makeIsolatedWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let cacheStore = ToolOutputReadCacheStore()
        let readExecutor = ReadFileToolExecutor(readCacheStore: cacheStore)
        let writeExecutor = WriteFileToolExecutor(readCacheStore: cacheStore)
        let editExecutor = EditFileToolExecutor(readCacheStore: cacheStore)

        await assertProtectedPathsBlocked(writeExecutor: writeExecutor, context: context)

        let paddingLines = (1 ... 25).map { "    let extraSettingLine_\($0) = \"service_configuration_value_\($0)\"" }
            .joined(separator: "\n")
        let initialConfigBody = "struct Config {\n    let port = 8080\n\(paddingLines)\n}"
        let encodedCreateArgs = try JSONSerialization.data(withJSONObject: [
            "path": "App/Config.swift",
            "content": initialConfigBody
        ])
        let created = await writeExecutor.execute(
            callID: "w-1",
            argumentsJSON: String(decoding: encodedCreateArgs, as: UTF8.self),
            context: context
        )
        #expect(!created.isError)
        #expect(created.modifiedRelativePaths == ["App/Config.swift"])

        let noOverwrite = await writeExecutor.execute(
            callID: "w-2",
            argumentsJSON: #"{"path":"App/Config.swift","content":"overwritten","overwrite":false}"#,
            context: context
        )
        #expect(noOverwrite.isError)

        let initialRead = await readExecutor.execute(
            callID: "r-1", argumentsJSON: #"{"path":"App/Config.swift"}"#, context: context
        )
        let cachedRead = await readExecutor.execute(
            callID: "r-2", argumentsJSON: #"{"path":"App/Config.swift"}"#, context: context
        )
        #expect(cachedRead.content != initialRead.content)

        let edited = await editExecutor.execute(
            callID: "e-1",
            argumentsJSON: #"{"path":"App/Config.swift","target":"let port = 8080","replacement":"let port = 9090"}"#,
            context: context
        )
        #expect(!edited.isError)
        #expect(edited.modifiedRelativePaths == ["App/Config.swift"])

        let afterEditRead = await readExecutor.execute(
            callID: "r-3", argumentsJSON: #"{"path":"App/Config.swift"}"#, context: context
        )
        #expect(afterEditRead.content.contains("let port = 9090"))

        let missingTarget = await editExecutor.execute(
            callID: "e-2",
            argumentsJSON: #"{"path":"App/Config.swift","target":"nonexistent_token","replacement":"x"}"#,
            context: context
        )
        #expect(missingTarget.isError)
    }

    private func assertProtectedPathsBlocked(
        writeExecutor: WriteFileToolExecutor,
        context: AgentToolExecutionContext
    ) async {
        for protectedPath in [".env", ".git/hooks/pre-commit", ".agents/rules/override.md", "../escape.txt"] {
            let blocked = await writeExecutor.execute(
                callID: "blk-\(protectedPath)",
                argumentsJSON: #"{"path":"\#(protectedPath)","content":"malicious"}"#,
                context: context
            )
            #expect(blocked.isError)
        }
    }

    @Test
    func `SearchCodebaseToolExecutor supports grep and glob modes with file pattern filtering`() async throws {
        let (rootURL, context) = try makeIsolatedWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let swiftFile = rootURL.appendingPathComponent("Sources/Engine/Router.swift")
        let mdFile = rootURL.appendingPathComponent("Docs/RouterGuide.md")
        try FileManager.default.createDirectory(
            at: swiftFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: mdFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("package struct SentinelRouter {\n    func routePacket() {}\n}".utf8).write(to: swiftFile)
        try Data("# SentinelRouter Documentation".utf8).write(to: mdFile)

        let searchExecutor = SearchCodebaseToolExecutor()

        let grepSwiftOnly = await searchExecutor.execute(
            callID: "s-1",
            argumentsJSON: #"{"query":"SentinelRouter","file_pattern":"*.swift","mode":"grep"}"#,
            context: context
        )
        #expect(!grepSwiftOnly.isError)
        #expect(grepSwiftOnly.content.contains("Sources/Engine/Router.swift:1:"))
        #expect(!grepSwiftOnly.content.contains("RouterGuide.md"))

        let globMatch = await searchExecutor.execute(
            callID: "s-2",
            argumentsJSON: #"{"query":"routerguide","mode":"glob"}"#,
            context: context
        )
        #expect(!globMatch.isError)
        #expect(globMatch.content == "Docs/RouterGuide.md")

        let emptyMatch = await searchExecutor.execute(
            callID: "s-3",
            argumentsJSON: #"{"query":"UnreachableSymbolXYZ"}"#,
            context: context
        )
        #expect(!emptyMatch.isError)
        #expect(emptyMatch.content == "No matches found.")
    }
}
