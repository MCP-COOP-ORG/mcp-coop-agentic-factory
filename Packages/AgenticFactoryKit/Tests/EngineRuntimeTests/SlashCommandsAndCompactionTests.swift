// ABOUTME: EngineRuntimeTests/SlashCommandsAndCompactionTests.swift
// ROLE: Модульные тесты каталога `/`-команд, парсера, Read-Only гейта, экстрактора `/grill-me`/`/learn` и сжатия `/compact`.
// BOUNDARIES: Изолированные in-memory и temp-dir фикстуры без сетевых вызовов и без системного Keychain.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import EngineRuntime
import Foundation
import SystemHarness
import Testing

@Suite("Slash Commands Catalog, Parser, Gate, Extractor & Session Compaction")
struct SlashCommandsAndCompactionTests {
    private func makeSkillDescriptor(
        id: String,
        scope: HarnessScope = .local,
        title: String,
        canonicalFilePath: String = "/tmp/skill/SKILL.md",
        description: String,
        policy: AAIFSkillInvocationPolicy? = nil
    ) -> HarnessEntityDescriptor {
        HarnessEntityDescriptor(
            id: id,
            kind: .skill,
            scope: scope,
            title: title,
            sourceDisplayPath: "SKILL.md",
            canonicalFilePath: canonicalFilePath,
            payload: .skill(
                description: description,
                scriptNames: [],
                referenceNames: [],
                compatibility: nil,
                allowedTools: []
            ),
            skillInvocationPolicy: policy
        )
    }

    @Test
    func `Merges built-in [SYS] commands with AAIF skills honoring priority and invocation policy`() {
        let catalogService = SlashCommandCatalogService()
        let localReviewSkill = makeSkillDescriptor(
            id: "skill:local:code-review",
            scope: .local,
            title: "Code Review",
            description: "Local deep review workflow",
            policy: AAIFSkillInvocationPolicy(isUserInvocable: true, argumentHint: "<target>")
        )
        let globalDuplicateSkill = makeSkillDescriptor(
            id: "skill:global:code-review",
            scope: .global,
            title: "code-review",
            description: "Global fallback review"
        )
        let collidingSysPlanSkill = makeSkillDescriptor(
            id: "skill:local:plan",
            title: "plan",
            description: "Should yield to built-in /plan"
        )
        let hiddenBackgroundSkill = makeSkillDescriptor(
            id: "skill:local:internal-helper",
            title: "internal-helper",
            description: "Model-only helper",
            policy: AAIFSkillInvocationPolicy(isUserInvocable: false)
        )
        let disabledSkill = makeSkillDescriptor(
            id: "skill:local:disabled-audit",
            title: "disabled-audit",
            description: "Disabled by user"
        )

        let snapshot = HarnessCatalogSnapshot(items: [
            globalDuplicateSkill,
            localReviewSkill,
            collidingSysPlanSkill,
            hiddenBackgroundSkill,
            disabledSkill
        ])

        let commands = catalogService.availableCommands(
            harnessCatalog: snapshot,
            disabledHarnessIDs: [disabledSkill.id]
        )

        let planCommands = commands.filter { $0.slug == BuiltInSlashCommandKind.plan.rawValue }
        #expect(planCommands.count == 1)
        #expect(planCommands.first?.source.isSystemHarness == true)

        let reviewCommand = commands.first { $0.slug == "code-review" }
        #expect(reviewCommand?.summary == "Local deep review workflow")
        #expect(reviewCommand?.symbolName == SlashCommandCatalogTokens.skillCommandSymbolName)
        #expect(reviewCommand?.argumentHint == "<target>")

        #expect(!commands.contains { $0.slug == "internal-helper" })
        #expect(!commands.contains { $0.slug == "disabled-audit" })
    }

    @Test
    func `Parses /commands, strips YAML frontmatter, interpolates $ARGUMENTS, and transitions Sticky Read-Only`(
    ) throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("slash-parser-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let provider = DefaultSystemHarnessProvider.shared
        let catalog = try makeMigrateSliceCatalog(in: tempDir, provider: provider)

        let planParsed = SlashCommandInputParser.parse(
            prompt: "/plan Refactor catalog service",
            catalog: catalog,
            harnessProvider: provider,
            activeStickyMode: nil
        )
        #expect(planParsed.explicitDescriptor?.slug == "plan")
        #expect(planParsed.outboundUserMessageBody == "Refactor catalog service")
        #expect(planParsed.blocksMutatingToolsInTurn == true)
        #expect(planParsed.renderedDirectiveXML?.contains(SlashCommandTokens.directiveCloseTag) == true)

        let stickyAfterPlan = SlashCommandInputParser.nextStickyModeAfterTurn(
            currentStickyMode: nil,
            parsedInvocation: planParsed,
            turnMessageID: UUID()
        )
        #expect(stickyAfterPlan?.commandKind == .plan)
        #expect(stickyAfterPlan?.blocksMutatingTools == true)

        let backtickFollowUp = SlashCommandInputParser.parse(
            prompt: "Keep `/goal` for later and refine step 2",
            catalog: catalog,
            harnessProvider: provider,
            activeStickyMode: stickyAfterPlan
        )
        #expect(backtickFollowUp.explicitDescriptor == nil)
        #expect(backtickFollowUp.blocksMutatingToolsInTurn == true)
        #expect(backtickFollowUp.renderedDirectiveXML != nil)

        let skillParsed = SlashCommandInputParser.parse(
            prompt: "/migrate-slice EngineRuntime", catalog: catalog,
            harnessProvider: provider, activeStickyMode: nil
        )
        let xml = try #require(skillParsed.renderedDirectiveXML)
        #expect(xml.contains("Execute slice migration for: EngineRuntime"))
        #expect(!xml.contains("description: Migrate module slice"))

        let goalParsed = SlashCommandInputParser.parse(
            prompt: "/goal Ship tested slice", catalog: catalog,
            harnessProvider: provider, activeStickyMode: stickyAfterPlan
        )
        #expect(goalParsed.blocksMutatingToolsInTurn == false)
        #expect(goalParsed.effectiveIterationMultiplier >= SlashCommandTokens.defaultGoalIterationMultiplier)
        #expect(SlashCommandInputParser.nextStickyModeAfterTurn(
            currentStickyMode: stickyAfterPlan, parsedInvocation: goalParsed, turnMessageID: UUID()
        ) == nil)

        let compactParsed = SlashCommandInputParser.parse(
            prompt: "/compact focus on API contracts", catalog: catalog,
            harnessProvider: provider, activeStickyMode: stickyAfterPlan
        )
        #expect(compactParsed.explicitDescriptor?.executionStyle == .kernelAction)
        #expect(compactParsed.renderedDirectiveXML == nil)
    }

    private func makeMigrateSliceCatalog(
        in tempDir: URL,
        provider: DefaultSystemHarnessProvider
    ) throws -> [SlashCommandDescriptor] {
        let skillFileURL = tempDir.appendingPathComponent("SKILL.md")
        let skillContent = """
        ---
        name: migrate-slice
        description: Migrate module slice
        ---
        Execute slice migration for: $ARGUMENTS
        """
        try skillContent.write(to: skillFileURL, atomically: true, encoding: .utf8)

        let skillEntity = makeSkillDescriptor(
            id: "skill:local:migrate-slice",
            title: "migrate-slice",
            canonicalFilePath: skillFileURL.path,
            description: "Migrate module slice"
        )
        return SlashCommandCatalogService(harnessProvider: provider).availableCommands(
            harnessCatalog: HarnessCatalogSnapshot(items: [skillEntity]),
            disabledHarnessIDs: []
        )
    }

    @Test
    func `Execution gate blocks mutating tools in Sticky Read-Only while permitting inspection and read-only subagents`() {
        let writeCall = AgentToolCall(
            id: "call_1",
            toolName: AgentToolKind.writeFile.rawValue,
            argumentsJSON: #"{"path":"a.swift","content":"x"}"#
        )
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(writeCall, blocksMutatingTools: true)?
            .isError == true)
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(writeCall, blocksMutatingTools: false) == nil)

        let readCall = AgentToolCall(
            id: "call_2",
            toolName: AgentToolKind.readFile.rawValue,
            argumentsJSON: #"{"path":"a.swift"}"#
        )
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(readCall, blocksMutatingTools: true) == nil)

        let mcpReadCall = AgentToolCall(id: "call_3", toolName: "mcp__docs__search", argumentsJSON: "{}")
        #expect(
            SlashCommandExecutionGate.interceptToolCallIfNeeded(
                mcpReadCall,
                blocksMutatingTools: true,
                allowedReadOnlyMCPToolNames: ["mcp__docs__search"]
            ) == nil
        )

        let explorerCall = AgentToolCall(
            id: "call_4",
            toolName: AgentToolTokens.delegateSubagentToolName,
            argumentsJSON: #"{"agent":"explorer","objective":"Inspect architecture"}"#
        )
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(explorerCall, blocksMutatingTools: true) == nil)

        let implementerCall = AgentToolCall(
            id: "call_5",
            toolName: AgentToolTokens.delegateSubagentToolName,
            argumentsJSON: #"{"agent":"implementer","objective":"Modify files"}"#
        )
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(implementerCall, blocksMutatingTools: true)?
            .isError == true)

        #expect(SlashCommandExecutionGate.scaledLimit(12, multiplier: 3) == 36)
        #expect(SlashCommandExecutionGate.scaledLimit(30, multiplier: 5) == SlashCommandExecutionGate.maxCapIterations)
    }

    @Test
    func `Extracts /grill-me cards, /learn proposals, actionable /plan flags, and verifies mock support`() async throws {
        let rawResponse = """
        Here is our architectural trade-off summary before implementation.



        \(SlashCommandTokens.grillQuestionOpenTag)
        ```json
        {
          "question": "Which storage engine should we use?",
          "options": [
            {"id": "sqlite", "title": "SQLite WAL", "isRecommended": false},
            {"id": "jsonl", "title": "Append-Only JSONL", "isRecommended": false}
          ]
        }
        ```
        \(SlashCommandTokens.grillQuestionCloseTag)

        \(SlashCommandTokens.learnProposalOpenTag)
        {
          "kind": "rule",
          "suggestedSlug": "zero-hardcode-tokens",
          "title": "Zero Hardcode Tokens",
          "summary": "Extract constants into uninhabited enums.",
          "recommendedScope": "local",
          "markdownContent": "# Rule\\nAlways use typed tokens."
        }
        \(SlashCommandTokens.learnProposalCloseTag)
        """

        let extracted = SlashCommandOutputExtractor.extract(from: rawResponse, explicitSlashKind: .plan)
        #expect(!extracted.cleanedMarkdownText.contains(SlashCommandTokens.grillQuestionOpenTag))
        #expect(!extracted.cleanedMarkdownText.contains(SlashCommandTokens.learnProposalOpenTag))
        #expect(extracted.grillQuestion?.options.first?.isRecommended == true)
        #expect(extracted.learnProposal?.suggestedSlug == "zero-hardcode-tokens")
        #expect(extracted.hasActionablePlan == false)

        let readyPlanOutput = SlashCommandOutputExtractor.extract(
            from: "## Implementation Plan\n1. Create catalog service.\n2. Add unit tests and verify zero warnings.",
            explicitSlashKind: .plan
        )
        #expect(readyPlanOutput.hasActionablePlan == true)

        let keychain = UITestSlashMockBootstrap.makePreseededKeychainStore()
        let modelCatalog = UITestSlashMockBootstrap.makeMockModelCatalogConfiguration()
        let mockModel = try #require(modelCatalog.defaultModel)
        #expect(try keychain.loadAPIKey(forModelID: mockModel.id) == UITestSlashMockTokens.mockAPIKey)

        let mockClient = UITestSlashMockLLMStreamingClient()
        let grillRequest = LLMChatRequest(
            model: mockModel,
            apiKey: UITestSlashMockTokens.mockAPIKey,
            messages: [LLMChatMessage(role: .user, content: #"Inspect <slash_command_directive name="grill-me">"#)]
        )
        var streamed = ""
        for try await chunk in mockClient.streamChat(request: grillRequest) {
            streamed += chunk
        }
        #expect(SlashCommandOutputExtractor.extract(from: streamed).grillQuestion?.options.count == 2)
    }

    @Test
    func `Compacts session context with model failover and rate-limit accounting`() async throws {
        let primaryModel = LLMModelDescriptor(
            title: "Primary THK",
            provider: "OpenRouter",
            modelIdentifier: "primary/thk"
        )
        let fallbackModel = LLMModelDescriptor(
            title: "Fallback THK",
            provider: "OpenRouter",
            modelIdentifier: "fallback/thk"
        )

        let attemptedModels = MutexBox<[UUID]>([])
        let stubClient = StubCompactionStreamingClient { request in
            attemptedModels.withLock { $0.append(request.model.id) }
            if request.model.id == primaryModel.id {
                throw LLMRuntimeError.rateLimitedOrQuotaExhausted(statusCode: 429, message: "Quota exceeded")
            }
            return [
                .textDelta("## Compacted Summary\n- Preserved key architectural invariants."),
                .usage(LLMTokenUsage(inputTokens: 120, outputTokens: 24))
            ]
        }

        let coordinator = LLMRateLimitThrottleCoordinator(minimumPacingMilliseconds: 0)
        let service = SessionContextCompactionService(
            llmClient: stubClient,
            rateLimitCoordinator: coordinator,
            sleepProvider: { _ in }
        )

        let request = SessionContextCompactionRequest(
            sessionID: UUID(),
            actorTag: .defaultRoot,
            focusInstruction: "Retain file paths and decisions",
            conversationMessages: [
                LLMChatMessage(role: .user, content: "Implement SessionCatalogService"),
                LLMChatMessage(
                    role: .agent,
                    content: "Reading files...",
                    toolCalls: [AgentToolCall(id: "c1", toolName: "read_file", argumentsJSON: #"{"path":"a.swift"}"#)]
                )
            ],
            compactedTurnCount: 4,
            compactionPromptTemplate: "Summarize conversation concisely.",
            candidateModels: [primaryModel, fallbackModel],
            apiKeysByModelID: [primaryModel.id: "key-1", fallbackModel.id: "key-2"],
            rateLimitMode: .rateLimited
        )

        let summary = try await service.compactSessionContext(request: request)
        #expect(summary.summaryMarkdown.contains("Compacted Summary"))
        #expect(summary.focusInstruction == "Retain file paths and decisions")
        #expect(summary.compactedTurnCount == 4)
        #expect(summary.estimatedTokensBefore > 0)
        #expect(summary.estimatedTokensAfter > 0)
        #expect(attemptedModels.value == [primaryModel.id, fallbackModel.id])
        #expect(coordinator.recordedWindowTokens(for: fallbackModel) == 144)
    }
}

private struct StubCompactionStreamingClient: LLMStreamingClientProtocol {
    let handler: @Sendable (LLMChatRequest) throws -> [LLMStreamEvent]

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            do {
                for event in try handler(request) {
                    if case let .textDelta(chunk) = event {
                        continuation.yield(chunk)
                    }
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        AsyncThrowingStream { continuation in
            do {
                for event in try handler(request) {
                    continuation.yield(event)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }
}

private struct UITestSlashMockLLMStreamingClient: LLMStreamingClientProtocol, Sendable {
    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        let responseBody = Self.resolveDeterministicResponse(for: request)
        return AsyncThrowingStream { continuation in
            continuation.yield(responseBody)
            continuation.finish()
        }
    }

    private static func resolveDeterministicResponse(for request: LLMChatRequest) -> String {
        let hasPriorAssistantTurn = request.messages.contains { $0.role == .agent }
        let lastUserText = request.messages.last(where: { $0.role == .user })?.content ?? ""
        let grillMarker =
            "\(UITestSlashMockTokens.directiveNameAttributePrefix)\(BuiltInSlashCommandKind.grillMe.rawValue)\(UITestSlashMockTokens.directiveNameAttributeSuffix)"

        if !hasPriorAssistantTurn, lastUserText.contains(grillMarker) {
            let payload = InteractiveGrillQuestionPayload(
                question: UITestSlashMockTokens.grillQuestionPrompt,
                options: [
                    InteractiveGrillOption(
                        id: UITestSlashMockTokens.grillOptionRecommendedID,
                        title: UITestSlashMockTokens.grillOptionRecommendedTitle,
                        description: UITestSlashMockTokens.grillOptionRecommendedDescription,
                        isRecommended: true
                    ),
                    InteractiveGrillOption(
                        id: UITestSlashMockTokens.grillOptionAlternativeID,
                        title: UITestSlashMockTokens.grillOptionAlternativeTitle,
                        description: UITestSlashMockTokens.grillOptionAlternativeDescription,
                        isRecommended: false
                    )
                ]
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let jsonText = (try? encoder.encode(payload))
                .flatMap { String(data: $0, encoding: .utf8) }
                ?? AgentToolTokens.emptyJSONObject
            return """
            \(UITestSlashMockTokens.grillInitialExplanation)

            \(SlashCommandTokens.grillQuestionOpenTag)
            \(jsonText)
            \(SlashCommandTokens.grillQuestionCloseTag)
            """
        }

        if hasPriorAssistantTurn, lastUserText.contains(grillMarker) {
            return UITestSlashMockTokens.grillFollowUpAlignmentSummary
        }

        return UITestSlashMockTokens.defaultMockEchoResponse
    }
}
