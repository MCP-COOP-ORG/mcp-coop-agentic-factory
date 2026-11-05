//
//  SystemHarnessDatasetLoaderTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты загрузчика встроенного датасета системного харнеса BundledSystemHarnessDatasetLoader (AC-1, AC-2, AC-3, AC-8 / Swift Testing / Sendable)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("BundledSystemHarnessDatasetLoader Tests")
struct SystemHarnessDatasetLoaderTests {
    private enum Tokens {
        static let testDirPrefix = "system-harness-tests"
        static let customTemplate = "Agent: {{AGENT_BADGE}} - Iterations: {{MAX_REACT_ITERATIONS}}"
        static let customBadgeValue = "[TEST]"
        static let expectedRenderedPrefix = "Agent: [TEST] - Iterations: "
    }

    @Test("Загрузка дефолтного снимка харнеса содержит все ресурсы и инструменты (AC-1, AC-2)")
    func loadDefaultSnapshotContainsAllResourcesAndTools() {
        let snapshot = BundledSystemHarnessDatasetLoader.loadDefaultSnapshot()

        #expect(!snapshot.orchestratorSystemPrompt.isEmpty)
        #expect(!snapshot.subagentPromptTemplate.isEmpty)
        #expect(!snapshot.orchestratorDescription.isEmpty)
        #expect(!snapshot.subagentDescription.isEmpty)
        #expect(!snapshot.toolUseGuidelines.isEmpty)
        #expect(!snapshot.skillsIntroInstruction.isEmpty)
        #expect(!snapshot.maxReActIterationsReachedNotice.isEmpty)

        #expect(snapshot.toolDefinitionsByKind.count == AgentToolKind.allCases.count)
        #expect(snapshot.commandSummariesByKind.count == AgentHarnessCommandKind.allCases.count)

        for kind in AgentToolKind.allCases {
            let tool = snapshot.toolDefinitionsByKind[kind]
            #expect(tool != nil)
            if let commandKind = AgentHarnessCommandKind(rawValue: kind.rawValue) {
                #expect(snapshot.commandSummariesByKind[commandKind] == tool?.description)
            }
        }
    }

    @Test("Токены шаблонов корректно подставляются и не оставляют сырых плейсхолдеров (AC-3)")
    func templateTokensAreCorrectlyRenderedWithoutRawPlaceholders() throws {
        let snapshot = BundledSystemHarnessDatasetLoader.loadDefaultSnapshot()

        let readFile = try #require(snapshot.toolDefinitionsByKind[.readFile])
        #expect(readFile.description.contains(String(AgentToolTokens.maxReadLines)))
        #expect(!readFile.description.contains(SystemHarnessTokens.maxReadLinesPlaceholder))

        let runCommand = try #require(snapshot.toolDefinitionsByKind[.runCommand])
        let timeoutProp = try #require(runCommand.properties.first { $0.name == AgentToolTokens.timeoutMsParam })
        #expect(timeoutProp.description.contains(String(AgentToolTokens.defaultCommandTimeoutMs)))
        #expect(!timeoutProp.description.contains(SystemHarnessTokens.defaultCommandTimeoutMsPlaceholder))

        let notice = snapshot.maxReActIterationsReachedNotice
        #expect(notice.contains(String(AgentToolTokens.maxReActIterations)))
        #expect(!notice.contains(SystemHarnessTokens.maxReActIterationsPlaceholder))

        #expect(!snapshot.orchestratorSystemPrompt.contains(SystemHarnessTokens.placeholderOpenDelimiter))
        #expect(!snapshot.orchestratorDescription.contains(SystemHarnessTokens.placeholderOpenDelimiter))
        #expect(!snapshot.toolUseGuidelines.contains(SystemHarnessTokens.placeholderOpenDelimiter))
        #expect(!snapshot.skillsIntroInstruction.contains(SystemHarnessTokens.placeholderOpenDelimiter))
    }

    @Test("Загрузка из пустой директории возвращает ошибку missingResource (AC-8)")
    func loadSnapshotFromEmptyDirectoryThrowsMissingResource() throws {
        let emptyDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.testDirPrefix)
        defer { try? FileManager.default.removeItem(at: emptyDir) }

        #expect(throws: SystemHarnessDatasetLoaderError.self) {
            try BundledSystemHarnessDatasetLoader.loadSnapshot(fromDirectory: emptyDir)
        }
    }

    @Test("Рендеринг кастомных переменных через SystemHarnessTemplateRenderer (AC-3)")
    func customTemplateVariablesRendering() {
        let rendered = SystemHarnessTemplateRenderer.render(
            Tokens.customTemplate,
            additionalVariables: [
                SystemHarnessTokens.agentBadgePlaceholder: Tokens.customBadgeValue
            ]
        )
        #expect(rendered == "\(Tokens.expectedRenderedPrefix)\(AgentToolTokens.maxReActIterations)")
    }
}
