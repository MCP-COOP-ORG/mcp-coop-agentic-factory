// ABOUTME: EngineRuntimeTests/AgentToolArgumentDecoderTests.swift
// ROLE: Модульные тесты декодера JSON-аргументов тулов, алиасов ключей, Smart Subpath Resolution и защиты границ песочницы.
// BOUNDARIES: Запрещены сетевые обращения, глобальное состояние и модификация файлов за пределами временных папок теста.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("AgentToolArgumentDecoder & Smart Subpath Resolution Tests")
struct AgentToolArgumentDecoderTests {
    private enum Tokens {
        static let tempPrefix = "afkit-tool-decoder-tests-"
        static let targetDirName = "MyAppTarget"
        static let secondTargetDirName = "SecondTarget"
        static let domainSubdir = "Domain/Entities"
        static let existingFileName = "Model.swift"
        static let newFileName = "NewModel.swift"
        static let skillExternalFileName = "reference.md"
        static let envProtectedFile = ".env"
        static let outsideFileName = "outside_secret.txt"
        static let escapeSymlinkName = "escape_link.txt"
        static let cyrillicSample = "ПриветМирSwift6"
    }

    private static func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Tokens.tempPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Decodes JSON objects, primitive types, arrays, and parameter aliases while rejecting malformed payloads")
    func decodesPrimitivesArraysAndAliases() throws {
        let emptyObj = try AgentToolArgumentDecoder.decodeObject(from: "   \n ")
        #expect(emptyObj.isEmpty)

        #expect(throws: AgentToolValidationError.self) {
            _ = try AgentToolArgumentDecoder.decodeObject(from: "[1, 2, 3]")
        }
        #expect(throws: AgentToolValidationError.self) {
            _ = try AgentToolArgumentDecoder.decodeObject(from: "{broken")
        }

        let json = """
        {
          "file_path": "Sources/Main.swift",
          "empty_content": "",
          "startLine": "42",
          "bool_as_int": true,
          "overwrite": "true",
          "targetFiles": [" a.swift ", "", "b.swift"],
          "null_field": null
        }
        """
        let dict = try AgentToolArgumentDecoder.decodeObject(from: json)

        // Parameter aliases
        let resolvedPath = try AgentToolArgumentDecoder.requireString(
            AgentToolTokens.pathParam,
            aliases: ["file_path", "filepath"],
            in: dict
        )
        #expect(resolvedPath == "Sources/Main.swift")

        // allowEmpty behavior
        #expect(throws: AgentToolValidationError.self) {
            _ = try AgentToolArgumentDecoder.requireString("empty_content", in: dict, allowEmpty: false)
        }
        let allowedEmpty = try AgentToolArgumentDecoder.requireString("empty_content", in: dict, allowEmpty: true)
        #expect(allowedEmpty.isEmpty)

        // optionalString & NSNull handling
        #expect(AgentToolArgumentDecoder.optionalString("missing", aliases: ["file_path"], in: dict) == "Sources/Main.swift")
        #expect(AgentToolArgumentDecoder.optionalString("null_field", in: dict) == nil)

        // optionalInt parses numeric strings via alias and rejects JSON Bool as Int
        #expect(AgentToolArgumentDecoder.optionalInt(AgentToolTokens.startLineParam, aliases: ["startLine"], in: dict) == 42)
        #expect(AgentToolArgumentDecoder.optionalInt("bool_as_int", in: dict) == nil)

        // optionalBool parses string literal and returns default when absent
        #expect(AgentToolArgumentDecoder.optionalBool(AgentToolTokens.overwriteParam, in: dict, default: false) == true)
        #expect(AgentToolArgumentDecoder.optionalBool("absent_flag", in: dict, default: true) == true)

        // optionalStringArray trims and drops empty strings via alias
        let files = AgentToolArgumentDecoder.optionalStringArray(
            AgentToolTokens.targetFilesParam,
            aliases: ["targetFiles"],
            in: dict
        )
        #expect(files == ["a.swift", "b.swift"])
        #expect(AgentToolArgumentDecoder.optionalStringArray("absent_array", in: dict) == nil)
    }

    @Test("Resolves Smart Subpaths for read and new-file write when unambiguous, and avoids guessing on ambiguity")
    func smartSubpathResolutionForExistingAndNewFiles() throws {
        let fm = FileManager.default
        let workspaceRoot = try Self.makeTempDir()
        defer { try? fm.removeItem(at: workspaceRoot) }

        let targetDomainDir = workspaceRoot
            .appendingPathComponent(Tokens.targetDirName, isDirectory: true)
            .appendingPathComponent(Tokens.domainSubdir, isDirectory: true)
        try fm.createDirectory(at: targetDomainDir, withIntermediateDirectories: true)

        let existingFile = targetDomainDir.appendingPathComponent(Tokens.existingFileName)
        try Data("struct Model {}".utf8).write(to: existingFile)

        // Ignored search directories (e.g. .build) must NOT interfere with visible top-level directory resolution
        let ignoredBuildDir = workspaceRoot
            .appendingPathComponent(".build", isDirectory: true)
            .appendingPathComponent(Tokens.domainSubdir, isDirectory: true)
        try fm.createDirectory(at: ignoredBuildDir, withIntermediateDirectories: true)
        try Data("// build artifact".utf8).write(to: ignoredBuildDir.appendingPathComponent(Tokens.existingFileName))

        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceRoot.path),
            rootDirectoryURL: workspaceRoot
        )
        let context = AgentToolExecutionContext(workspaceAuthority: authority)

        // 1. Model omits top-level folder "MyAppTarget/" on read -> Smart Subpath resolves uniquely!
        let readResolved = try AgentToolArgumentDecoder.resolveValidatedURL(
            rawPath: "\(Tokens.domainSubdir)/\(Tokens.existingFileName)",
            intent: .read,
            context: context
        )
        #expect(readResolved.canonicalURL.path == existingFile.resolvingSymlinksInPath().standardizedFileURL.path)
        #expect(readResolved.relativeWorkspacePath == "\(Tokens.targetDirName)/\(Tokens.domainSubdir)/\(Tokens.existingFileName)")

        // 2. Model omits top-level folder on write of a NEW file inside existing "Domain/Entities" -> Parent Fallback resolves uniquely!
        let writeResolved = try AgentToolArgumentDecoder.resolveValidatedURL(
            rawPath: "\(Tokens.domainSubdir)/\(Tokens.newFileName)",
            intent: .write,
            context: context
        )
        let expectedNewPath = targetDomainDir.appendingPathComponent(Tokens.newFileName)
            .resolvingSymlinksInPath().standardizedFileURL.path
        #expect(writeResolved.canonicalURL.path == expectedNewPath)
        #expect(writeResolved.relativeWorkspacePath == "\(Tokens.targetDirName)/\(Tokens.domainSubdir)/\(Tokens.newFileName)")

        // 3. When two visible top-level targets have the same subpath, Smart Subpath refuses to guess
        let secondDomainDir = workspaceRoot
            .appendingPathComponent(Tokens.secondTargetDirName, isDirectory: true)
            .appendingPathComponent(Tokens.domainSubdir, isDirectory: true)
        try fm.createDirectory(at: secondDomainDir, withIntermediateDirectories: true)
        try Data("struct Duplicate {}".utf8).write(to: secondDomainDir.appendingPathComponent(Tokens.existingFileName))

        let ambiguousResolved = try AgentToolArgumentDecoder.resolveValidatedURL(
            rawPath: "\(Tokens.domainSubdir)/\(Tokens.existingFileName)",
            intent: .read,
            context: context
        )
        #expect(ambiguousResolved.relativeWorkspacePath == "\(Tokens.domainSubdir)/\(Tokens.existingFileName)")

        // Hint lists both visible top-level directories sorted alphabetically
        let hint = AgentToolArgumentDecoder.formatMissingPathError(
            prefix: "File not found: ",
            rawPath: "Missing.swift",
            in: workspaceRoot
        )
        #expect(hint.contains(Tokens.targetDirName))
        #expect(hint.contains(Tokens.secondTargetDirName))
        #expect(!hint.contains(".build"))
    }

    @Test("Enforces read-only Progressive Skill Disclosure directories and blocks boundary escapes & protected paths")
    func enforcesBoundaryErrorsAndReadOnlySkillDirectories() throws {
        let fm = FileManager.default
        let containerDir = try Self.makeTempDir()
        defer { try? fm.removeItem(at: containerDir) }

        let workspaceRoot = containerDir.appendingPathComponent("workspace", isDirectory: true)
        let externalSkillDir = containerDir.appendingPathComponent("external-skill", isDirectory: true)
        try fm.createDirectory(at: workspaceRoot, withIntermediateDirectories: true)
        try fm.createDirectory(at: externalSkillDir, withIntermediateDirectories: true)

        let skillDocURL = externalSkillDir.appendingPathComponent(Tokens.skillExternalFileName)
        try Data("# Skill Reference".utf8).write(to: skillDocURL)

        let outsideSecretURL = containerDir.appendingPathComponent(Tokens.outsideFileName)
        try Data("TOP_SECRET".utf8).write(to: outsideSecretURL)

        let symlinkURL = workspaceRoot.appendingPathComponent(Tokens.escapeSymlinkName)
        try fm.createSymbolicLink(at: symlinkURL, withDestinationURL: outsideSecretURL)

        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceRoot.path),
            rootDirectoryURL: workspaceRoot
        )
        let context = AgentToolExecutionContext(
            workspaceAuthority: authority,
            allowedReadOnlySkillDirectoryPaths: [externalSkillDir.path]
        )

        // 1. Reading inside allowedReadOnlySkillDirectoryPaths succeeds with nil relativeWorkspacePath
        let skillRead = try AgentToolArgumentDecoder.resolveValidatedURL(
            rawPath: skillDocURL.path,
            intent: .read,
            context: context
        )
        #expect(skillRead.canonicalURL.path == skillDocURL.resolvingSymlinksInPath().standardizedFileURL.path)
        #expect(skillRead.relativeWorkspacePath == nil)

        // 2. Writing to allowedReadOnlySkillDirectoryPaths is strictly denied!
        #expect(throws: AgentToolValidationError.self) {
            _ = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: skillDocURL.path,
                intent: .write,
                context: context
            )
        }

        // 3. Protected path mutation (.env) throws clear protected-path error
        do {
            _ = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: Tokens.envProtectedFile,
                intent: .write,
                context: context
            )
            Issue.record("Expected protected path mutation error for .env")
        } catch {
            #expect(error.message.contains("protected path"))
        }

        // 4. Path traversal (../outside_secret.txt) and symlink escape are blocked
        #expect(throws: AgentToolValidationError.self) {
            _ = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: "../\(Tokens.outsideFileName)",
                intent: .read,
                context: context
            )
        }
        #expect(throws: AgentToolValidationError.self) {
            _ = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: Tokens.escapeSymlinkName,
                intent: .read,
                context: context
            )
        }

        // 5. Multi-byte UTF-8 truncation respects scalar boundaries without replacement character U+FFFD
        let truncated = AgentToolArgumentDecoder.truncateOutputIfNeeded(Tokens.cyrillicSample, maxBytes: 7)
        #expect(!truncated.contains("\u{FFFD}"))
        #expect(truncated.hasPrefix("При"))
        #expect(truncated.hasSuffix(AgentToolTokens.truncationNoticeSuffix))
    }
}
