//
//  LLMPromptCacheWireCodecTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты Swift Testing для Контура #1 (Server Prefix KV Cache) на уровне сетевых Wire-кодеков AnthropicToolWireCodec, OpenAIToolWireCodec и LLMPromptCacheWirePolicy (SDD con-runtime-agent-caching AC-1, AC-2 / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Contour #1 LLM Prompt Cache Wire Codec Tests (SDD AC-1, AC-2)")
struct LLMPromptCacheWireCodecTests {
    private enum TestTokens {
        static let anthropicModel = LLMModelDescriptor(
            title: "Claude 3.5 Sonnet",
            provider: "Anthropic",
            modelIdentifier: "claude-3-5-sonnet-20241022"
        )
        static let openAIModel = LLMModelDescriptor(
            title: "GPT-4o",
            provider: "OpenAI",
            modelIdentifier: "gpt-4o"
        )
        static let openRouterClaudeModel = LLMModelDescriptor(
            title: "Claude 3.7 Sonnet (OpenRouter)",
            provider: "OpenRouter",
            modelIdentifier: "anthropic/claude-sonnet-4-5"
        )
        static let openRouterGeminiModel = LLMModelDescriptor(
            title: "Gemini 2.5 Pro (OpenRouter)",
            provider: "OpenRouter",
            modelIdentifier: "google/gemini-2.5-pro"
        )
        static let openRouterDeepSeekModel = LLMModelDescriptor(
            title: "DeepSeek Chat (OpenRouter)",
            provider: "OpenRouter",
            modelIdentifier: "deepseek/deepseek-chat"
        )
        static let openRouterOpenAIModel = LLMModelDescriptor(
            title: "GPT-4.1 (OpenRouter)",
            provider: "OpenRouter",
            modelIdentifier: "openai/gpt-4.1"
        )
        static let geminiDirectModel = LLMModelDescriptor(
            title: "Google Gemini Direct",
            provider: "Google Gemini",
            modelIdentifier: "gemini-2.5-pro"
        )
        static let deepSeekDirectModel = LLMModelDescriptor(
            title: "DeepSeek Direct",
            provider: "DeepSeek",
            modelIdentifier: "deepseek-chat"
        )
        static let customOllamaModel = LLMModelDescriptor(
            title: "Local Llama 3",
            provider: "http://localhost:11434",
            modelIdentifier: "llama3:latest"
        )

        static let sampleAPIKey = "sk-wire-test-key"
        static let systemPrompt = "You are a senior Swift compiler and systems engineer."
        static let altSystemPrompt = "You are an architecture review specialist."
        static let prompt1 = "Analyze the package structure."
        static let answer1 = "The package structure contains Core, Domain and Features modules."
        static let prompt2 = "Read the active contract specification."
        static let maxTokensAnthropic = 4096
        static let systemKey = "system"
        static let functionType = "function"
        static let toolResultCallID = "call_read_contract_01"
        static let toolResultOutput = "# Contract: con-runtime-agent-caching\nActive 5-contour caching system."
        static let expectedSha256Length = 64
        static let expectedShortHashLength = 12
        static let shuffleIterationsCount = 20

        static let toolWrite = AgentToolDefinition(
            name: AgentToolTokens.writeFileToolName,
            description: "Write full contents to a specified file path.",
            properties: [
                AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: AgentToolTokens.stringSchemaType, description: "Target path"),
                AgentToolParameterProperty(name: AgentToolTokens.contentParam, type: AgentToolTokens.stringSchemaType, description: "File content")
            ],
            requiredParameters: [AgentToolTokens.pathParam, AgentToolTokens.contentParam]
        )

        static let toolEdit = AgentToolDefinition(
            name: AgentToolTokens.editFileToolName,
            description: "Apply exact replacement edits to a specified file.",
            properties: [
                AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: AgentToolTokens.stringSchemaType, description: "Target path"),
                AgentToolParameterProperty(name: AgentToolTokens.targetParam, type: AgentToolTokens.stringSchemaType, description: "Target substring"),
                AgentToolParameterProperty(name: AgentToolTokens.replacementParam, type: AgentToolTokens.stringSchemaType, description: "Replacement")
            ],
            requiredParameters: [AgentToolTokens.pathParam, AgentToolTokens.targetParam, AgentToolTokens.replacementParam]
        )

        static let toolRead = AgentToolDefinition(
            name: AgentToolTokens.readFileToolName,
            description: "Read line ranges from a workspace file.",
            properties: [
                AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: AgentToolTokens.stringSchemaType, description: "File path")
            ],
            requiredParameters: [AgentToolTokens.pathParam]
        )

        static let toolReadWithModifiedDescription = AgentToolDefinition(
            name: AgentToolTokens.readFileToolName,
            description: "Alternative description for read tool.",
            properties: [
                AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: AgentToolTokens.stringSchemaType, description: "File path")
            ],
            requiredParameters: [AgentToolTokens.pathParam]
        )
    }

    private func decodeJSON(_ data: Data) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: data, options: [])
        guard let dictionary = object as? [String: Any] else {
            Issue.record("Expected top-level JSON dictionary, got: \(type(of: object))")
            return [:]
        }
        return dictionary
    }

    // MARK: - 1. Anthropic Tool Wire Codec Tests (AC-1)

    @Test("AC-1: AnthropicToolWireCodec encodes system array, lexicographically sorted tools with cache_control on last tool, and cache_control on last message block")
    func anthropicCodecEncodesBreakpointsOnSystemToolsAndLastTextMessage() throws {
        let sessionID = UUID()
        let toolsUnsorted = [TestTokens.toolWrite, TestTokens.toolEdit, TestTokens.toolRead]
        let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            isExplicitBreakpointEnabled: true
        )

        let request = LLMChatRequest(
            model: TestTokens.anthropicModel,
            apiKey: TestTokens.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: TestTokens.prompt1),
                LLMChatMessage(role: .agent, content: TestTokens.answer1),
                LLMChatMessage(role: .user, content: TestTokens.prompt2)
            ],
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            cacheHints: cacheHints
        )

        let bodyData = try AnthropicToolWireCodec.encodeRequestBody(for: request, maxTokens: TestTokens.maxTokensAnthropic)
        let json = try decodeJSON(bodyData)

        // 1. Проверка системного промпта: массив из одного блока с cache_control
        let systemBlocks = try #require(json[TestTokens.systemKey] as? [[String: Any]])
        #expect(systemBlocks.count == 1)
        let systemBlock = systemBlocks[0]
        #expect(systemBlock[AgentCacheTokens.cacheControlTypeKey] as? String == AgentCacheTokens.textBlockTypeValue)
        #expect(systemBlock[AgentCacheTokens.textBlockKey] as? String == TestTokens.systemPrompt)
        let systemCacheControl = try #require(systemBlock[AgentCacheTokens.cacheControlKey] as? [String: String])
        #expect(systemCacheControl == LLMPromptCacheWirePolicy.ephemeralCacheControlBlock)

        // 2. Проверка инструментов: лексикографическая сортировка ("edit_file", "read_file", "write_file")
        let tools = try #require(json[AgentToolTokens.wireToolsKey] as? [[String: Any]])
        #expect(tools.count == 3)
        #expect(tools[0][AgentToolTokens.wireNameKey] as? String == AgentToolTokens.editFileToolName)
        #expect(tools[1][AgentToolTokens.wireNameKey] as? String == AgentToolTokens.readFileToolName)
        #expect(tools[2][AgentToolTokens.wireNameKey] as? String == AgentToolTokens.writeFileToolName)

        // cache_control установлен ТОЛЬКО на последнем инструменте
        #expect(tools[0][AgentCacheTokens.cacheControlKey] == nil)
        #expect(tools[1][AgentCacheTokens.cacheControlKey] == nil)
        let lastToolCacheControl = try #require(tools[2][AgentCacheTokens.cacheControlKey] as? [String: String])
        #expect(lastToolCacheControl == LLMPromptCacheWirePolicy.ephemeralCacheControlBlock)

        // 3. Проверка сообщений: cache_control ТОЛЬКО на последнем контент-блоке последнего сообщения
        let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        #expect(messages.count == 3)

        // Сообщение 0 (user): плоская строка без cache_control
        #expect(messages[0][AgentToolTokens.wireContentKey] as? String == TestTokens.prompt1)
        #expect(messages[0][AgentCacheTokens.cacheControlKey] == nil)

        // Сообщение 1 (assistant): плоская строка без cache_control
        #expect(messages[1][AgentToolTokens.wireContentKey] as? String == TestTokens.answer1)
        #expect(messages[1][AgentCacheTokens.cacheControlKey] == nil)

        // Сообщение 2 (user): трансформировано в массив блоков с cache_control на блоке
        let lastMessageBlocks = try #require(messages[2][AgentToolTokens.wireContentKey] as? [[String: Any]])
        #expect(lastMessageBlocks.count == 1)
        #expect(lastMessageBlocks[0][AgentCacheTokens.cacheControlTypeKey] as? String == AgentCacheTokens.textBlockTypeValue)
        #expect(lastMessageBlocks[0][AgentCacheTokens.textBlockKey] as? String == TestTokens.prompt2)
        let messageCacheControl = try #require(lastMessageBlocks[0][AgentCacheTokens.cacheControlKey] as? [String: String])
        #expect(messageCacheControl == LLMPromptCacheWirePolicy.ephemeralCacheControlBlock)
    }

    @Test("AC-1: AnthropicToolWireCodec injects cache_control on tool_result block when toolResult is the final message in history")
    func anthropicCodecEncodesBreakpointOnToolResultMessage() throws {
        let toolsUnsorted = [TestTokens.toolWrite, TestTokens.toolRead]
        let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: UUID(),
            actorTag: .mainAgent,
            moduleKind: .execution,
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            isExplicitBreakpointEnabled: true
        )

        let toolResult = AgentToolResult(
            toolCallID: TestTokens.toolResultCallID,
            toolName: AgentToolTokens.readFileToolName,
            content: TestTokens.toolResultOutput,
            isError: false
        )

        let request = LLMChatRequest(
            model: TestTokens.anthropicModel,
            apiKey: TestTokens.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: TestTokens.prompt1),
                LLMChatMessage.toolResult(toolResult)
            ],
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            cacheHints: cacheHints
        )

        let bodyData = try AnthropicToolWireCodec.encodeRequestBody(for: request, maxTokens: TestTokens.maxTokensAnthropic)
        let json = try decodeJSON(bodyData)

        let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        #expect(messages.count == 2)

        // Предыдущее сообщение не содержит cache_control
        #expect(messages[0][AgentToolTokens.wireContentKey] as? String == TestTokens.prompt1)

        // Финальное сообщение tool_result содержит cache_control на блоке tool_result
        let lastMessageContent = try #require(messages[1][AgentToolTokens.wireContentKey] as? [[String: Any]])
        #expect(lastMessageContent.count == 1)
        let resultBlock = lastMessageContent[0]
        #expect(resultBlock[AgentToolTokens.wireContentKey] as? String == TestTokens.toolResultOutput)
        let resultCacheControl = try #require(resultBlock[AgentCacheTokens.cacheControlKey] as? [String: String])
        #expect(resultCacheControl == LLMPromptCacheWirePolicy.ephemeralCacheControlBlock)
    }

    @Test("AC-1: AnthropicToolWireCodec preserves flat system string and zero cache_control markers when isExplicitBreakpointEnabled == false")
    func anthropicCodecRespectsExplicitBreakpointDisabledFlag() throws {
        let toolsUnsorted = [TestTokens.toolWrite, TestTokens.toolRead]
        let cacheHints = LLMPromptCacheHints(
            promptCacheKey: "test-cache-key",
            prefixSignatureHash: "test-hash",
            isExplicitBreakpointEnabled: false
        )

        let request = LLMChatRequest(
            model: TestTokens.anthropicModel,
            apiKey: TestTokens.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: TestTokens.prompt1),
                LLMChatMessage(role: .agent, content: TestTokens.answer1)
            ],
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            cacheHints: cacheHints
        )

        let bodyData = try AnthropicToolWireCodec.encodeRequestBody(for: request, maxTokens: TestTokens.maxTokensAnthropic)
        let json = try decodeJSON(bodyData)

        // Системный промпт остался плоской строкой
        let systemString = try #require(json[TestTokens.systemKey] as? String)
        #expect(systemString == TestTokens.systemPrompt)

        // Ни один инструмент не имеет cache_control
        let tools = try #require(json[AgentToolTokens.wireToolsKey] as? [[String: Any]])
        for tool in tools {
            #expect(tool[AgentCacheTokens.cacheControlKey] == nil)
        }

        // Ни одно сообщение не имеет cache_control
        let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        for msg in messages {
            #expect(msg[AgentCacheTokens.cacheControlKey] == nil)
            if let str = msg[AgentToolTokens.wireContentKey] as? String {
                #expect(!str.isEmpty)
            } else if let blocks = msg[AgentToolTokens.wireContentKey] as? [[String: Any]] {
                for block in blocks {
                    #expect(block[AgentCacheTokens.cacheControlKey] == nil)
                }
            }
        }
    }

    // MARK: - 2. OpenAI Tool Wire Codec Provider Family Tests (AC-1)

    @Test("AC-1: OpenAIToolWireCodec for OpenAI Direct injects prompt_cache_key (64-char SHA256) and keeps system as flat string")
    func openAICodecDirectInjectsPromptCacheKeyAndKeepsSystemFlat() throws {
        let toolsUnsorted = [TestTokens.toolWrite, TestTokens.toolEdit, TestTokens.toolRead]
        let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: UUID(),
            actorTag: .mainAgent,
            moduleKind: .thinking,
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            isExplicitBreakpointEnabled: true
        )

        let request = LLMChatRequest(
            model: TestTokens.openAIModel,
            apiKey: TestTokens.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: TestTokens.prompt1),
                LLMChatMessage(role: .agent, content: TestTokens.answer1)
            ],
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            cacheHints: cacheHints
        )

        let bodyData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
        let json = try decodeJSON(bodyData)

        // 1. Корневое поле prompt_cache_key присутствует и имеет длину 64 символа
        let injectedKey = try #require(json[AgentCacheTokens.promptCacheKeyField] as? String)
        #expect(injectedKey == cacheHints.promptCacheKey)
        #expect(injectedKey.count == TestTokens.expectedSha256Length)

        // 2. Системное сообщение является плоской строкой
        let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        #expect(messages.count == 3)
        #expect(messages[0][AgentToolTokens.wireRoleKey] as? String == AgentToolTokens.wireSystemRole)
        #expect(messages[0][AgentToolTokens.wireContentKey] as? String == TestTokens.systemPrompt)

        // 3. Инструменты отсортированы строго по алфавиту
        let tools = try #require(json[AgentToolTokens.wireToolsKey] as? [[String: Any]])
        #expect(tools.count == 3)
        let fn0 = try #require(tools[0][TestTokens.functionType] as? [String: Any])
        let fn1 = try #require(tools[1][TestTokens.functionType] as? [String: Any])
        let fn2 = try #require(tools[2][TestTokens.functionType] as? [String: Any])
        #expect(fn0[AgentToolTokens.wireNameKey] as? String == AgentToolTokens.editFileToolName)
        #expect(fn1[AgentToolTokens.wireNameKey] as? String == AgentToolTokens.readFileToolName)
        #expect(fn2[AgentToolTokens.wireNameKey] as? String == AgentToolTokens.writeFileToolName)

        // 4. Отсутствие меток cache_control в прямом OpenAI
        for tool in tools {
            #expect(tool[AgentCacheTokens.cacheControlKey] == nil)
        }
        for msg in messages {
            #expect(msg[AgentCacheTokens.cacheControlKey] == nil)
        }
    }

    @Test("AC-1: OpenAIToolWireCodec for OpenRouter + Claude injects cache_control on system and last message without prompt_cache_key")
    func openAICodecOpenRouterWithClaudeInjectsCacheControlWithoutPromptCacheKey() throws {
        let toolsUnsorted = [TestTokens.toolWrite, TestTokens.toolRead]
        let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: UUID(),
            actorTag: .mainAgent,
            moduleKind: .decision,
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            isExplicitBreakpointEnabled: true
        )

        let request = LLMChatRequest(
            model: TestTokens.openRouterClaudeModel,
            apiKey: TestTokens.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: TestTokens.prompt1),
                LLMChatMessage(role: .agent, content: TestTokens.answer1),
                LLMChatMessage(role: .user, content: TestTokens.prompt2)
            ],
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            cacheHints: cacheHints
        )

        let bodyData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
        let json = try decodeJSON(bodyData)

        // В OpenRouter prompt_cache_key НЕ инжектируется
        #expect(json[AgentCacheTokens.promptCacheKeyField] == nil)

        let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        #expect(messages.count == 4)

        // Системное сообщение трансформировано в массив блоков с cache_control
        #expect(messages[0][AgentToolTokens.wireRoleKey] as? String == AgentToolTokens.wireSystemRole)
        let sysBlocks = try #require(messages[0][AgentToolTokens.wireContentKey] as? [[String: Any]])
        #expect(sysBlocks.count == 1)
        #expect(sysBlocks[0][AgentCacheTokens.textBlockKey] as? String == TestTokens.systemPrompt)
        let sysCacheControl = try #require(sysBlocks[0][AgentCacheTokens.cacheControlKey] as? [String: String])
        #expect(sysCacheControl == LLMPromptCacheWirePolicy.ephemeralCacheControlBlock)

        // Промежуточные сообщения остаются плоскими строками
        #expect(messages[1][AgentToolTokens.wireContentKey] as? String == TestTokens.prompt1)
        #expect(messages[2][AgentToolTokens.wireContentKey] as? String == TestTokens.answer1)

        // Последнее сообщение пользователя трансформировано в блок с cache_control
        let lastUserBlocks = try #require(messages[3][AgentToolTokens.wireContentKey] as? [[String: Any]])
        #expect(lastUserBlocks.count == 1)
        #expect(lastUserBlocks[0][AgentCacheTokens.textBlockKey] as? String == TestTokens.prompt2)
        let userCacheControl = try #require(lastUserBlocks[0][AgentCacheTokens.cacheControlKey] as? [String: String])
        #expect(userCacheControl == LLMPromptCacheWirePolicy.ephemeralCacheControlBlock)
    }

    @Test("AC-1: OpenAIToolWireCodec for OpenRouter + Gemini injects cache_control on system and last message without prompt_cache_key")
    func openAICodecOpenRouterWithGeminiInjectsCacheControlWithoutPromptCacheKey() throws {
        let toolsUnsorted = [TestTokens.toolRead]
        let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: UUID(),
            actorTag: .mainAgent,
            moduleKind: .thinking,
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            isExplicitBreakpointEnabled: true
        )

        let request = LLMChatRequest(
            model: TestTokens.openRouterGeminiModel,
            apiKey: TestTokens.sampleAPIKey,
            messages: [
                LLMChatMessage(role: .user, content: TestTokens.prompt1)
            ],
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsUnsorted,
            cacheHints: cacheHints
        )

        let bodyData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
        let json = try decodeJSON(bodyData)

        #expect(json[AgentCacheTokens.promptCacheKeyField] == nil)

        let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
        #expect(messages.count == 2)

        // Системный промпт обёрнут
        let sysBlocks = try #require(messages[0][AgentToolTokens.wireContentKey] as? [[String: Any]])
        #expect(sysBlocks[0][AgentCacheTokens.cacheControlKey] as? [String: String] == LLMPromptCacheWirePolicy.ephemeralCacheControlBlock)

        // Пользовательское сообщение обёрнуто
        let userBlocks = try #require(messages[1][AgentToolTokens.wireContentKey] as? [[String: Any]])
        #expect(userBlocks[0][AgentCacheTokens.cacheControlKey] as? [String: String] == LLMPromptCacheWirePolicy.ephemeralCacheControlBlock)
    }

    @Test("AC-1: OpenAIToolWireCodec for OpenRouter + DeepSeek/OpenAI keeps flat structure without cache_control and prompt_cache_key")
    func openAICodecOpenRouterWithDeepSeekAndOpenAIPreservesFlatStructure() throws {
        let testModels = [TestTokens.openRouterDeepSeekModel, TestTokens.openRouterOpenAIModel]

        for model in testModels {
            let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
                sessionID: UUID(),
                actorTag: .mainAgent,
                moduleKind: .thinking,
                systemPrompt: TestTokens.systemPrompt,
                tools: [TestTokens.toolRead],
                isExplicitBreakpointEnabled: true
            )

            let request = LLMChatRequest(
                model: model,
                apiKey: TestTokens.sampleAPIKey,
                messages: [
                    LLMChatMessage(role: .user, content: TestTokens.prompt1)
                ],
                systemPrompt: TestTokens.systemPrompt,
                tools: [TestTokens.toolRead],
                cacheHints: cacheHints
            )

            let bodyData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
            let json = try decodeJSON(bodyData)

            // prompt_cache_key не инжектируется
            #expect(json[AgentCacheTokens.promptCacheKeyField] == nil)

            let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
            #expect(messages.count == 2)

            // system и user остаются плоскими строками
            #expect(messages[0][AgentToolTokens.wireContentKey] as? String == TestTokens.systemPrompt)
            #expect(messages[1][AgentToolTokens.wireContentKey] as? String == TestTokens.prompt1)
        }
    }

    @Test("AC-1: OpenAIToolWireCodec for Google Gemini Direct and DeepSeek Direct sorts tools and preserves standard OpenAI payload")
    func openAICodecGeminiAndDeepSeekDirectSortsToolsAndPreservesStandardStructure() throws {
        let directModels = [TestTokens.geminiDirectModel, TestTokens.deepSeekDirectModel]
        let toolsUnsorted = [TestTokens.toolWrite, TestTokens.toolRead]

        for model in directModels {
            let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
                sessionID: UUID(),
                actorTag: .mainAgent,
                moduleKind: .execution,
                systemPrompt: TestTokens.systemPrompt,
                tools: toolsUnsorted,
                isExplicitBreakpointEnabled: true
            )

            let request = LLMChatRequest(
                model: model,
                apiKey: TestTokens.sampleAPIKey,
                messages: [
                    LLMChatMessage(role: .user, content: TestTokens.prompt1)
                ],
                systemPrompt: TestTokens.systemPrompt,
                tools: toolsUnsorted,
                cacheHints: cacheHints
            )

            let bodyData = try OpenAIToolWireCodec.encodeRequestBody(for: request)
            let json = try decodeJSON(bodyData)

            // В прямых Gemini и DeepSeek нет prompt_cache_key
            #expect(json[AgentCacheTokens.promptCacheKeyField] == nil)

            // Сообщения плоские
            let messages = try #require(json[AgentToolTokens.wireMessagesKey] as? [[String: Any]])
            #expect(messages[0][AgentToolTokens.wireContentKey] as? String == TestTokens.systemPrompt)
            #expect(messages[1][AgentToolTokens.wireContentKey] as? String == TestTokens.prompt1)

            // Инструменты отсортированы лексикографически ("read_file", "write_file")
            let tools = try #require(json[AgentToolTokens.wireToolsKey] as? [[String: Any]])
            #expect(tools.count == 2)
            let fn0 = try #require(tools[0][TestTokens.functionType] as? [String: Any])
            let fn1 = try #require(tools[1][TestTokens.functionType] as? [String: Any])
            #expect(fn0[AgentToolTokens.wireNameKey] as? String == AgentToolTokens.readFileToolName)
            #expect(fn1[AgentToolTokens.wireNameKey] as? String == AgentToolTokens.writeFileToolName)
        }
    }

    // MARK: - 3. Determinism, .sortedKeys Byte Identity & prefixSignatureHash Tests (AC-1)

    @Test("AC-1: Canonical JSON serialization guarantees byte-for-byte identical Data across 20 iterations under tool permutations")
    func byteIdentitySortedKeysDeterministicAcrossShuffledTools() throws {
        let permutations: [[AgentToolDefinition]] = [
            [TestTokens.toolWrite, TestTokens.toolEdit, TestTokens.toolRead],
            [TestTokens.toolRead, TestTokens.toolWrite, TestTokens.toolEdit],
            [TestTokens.toolEdit, TestTokens.toolRead, TestTokens.toolWrite],
            [TestTokens.toolEdit, TestTokens.toolWrite, TestTokens.toolRead]
        ]

        let sessionID = UUID()
        let canonicalTools = LLMPromptCacheWirePolicy.canonicalSortedTools(permutations[0])
        let cacheHints = LLMPromptCacheWirePolicy.makeCacheHints(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            systemPrompt: TestTokens.systemPrompt,
            tools: canonicalTools,
            isExplicitBreakpointEnabled: true
        )

        // 1. Проверка AnthropicToolWireCodec: 20 прогонов с перемешанными инструментами
        let baselineAnthropicRequest = LLMChatRequest(
            model: TestTokens.anthropicModel,
            apiKey: TestTokens.sampleAPIKey,
            messages: [LLMChatMessage(role: .user, content: TestTokens.prompt1)],
            systemPrompt: TestTokens.systemPrompt,
            tools: permutations[0],
            cacheHints: cacheHints
        )
        let baselineAnthropicData = try AnthropicToolWireCodec.encodeRequestBody(
            for: baselineAnthropicRequest,
            maxTokens: TestTokens.maxTokensAnthropic
        )

        for iteration in 0..<TestTokens.shuffleIterationsCount {
            let shuffledTools = permutations[iteration % permutations.count]
            let testRequest = LLMChatRequest(
                model: TestTokens.anthropicModel,
                apiKey: TestTokens.sampleAPIKey,
                messages: [LLMChatMessage(role: .user, content: TestTokens.prompt1)],
                systemPrompt: TestTokens.systemPrompt,
                tools: shuffledTools,
                cacheHints: cacheHints
            )
            let testData = try AnthropicToolWireCodec.encodeRequestBody(
                for: testRequest,
                maxTokens: TestTokens.maxTokensAnthropic
            )
            #expect(testData == baselineAnthropicData, "Iteration #\(iteration) yielded divergent Data for Anthropic")
        }

        // 2. Проверка OpenAIToolWireCodec: 20 прогонов с перемешанными инструментами
        let baselineOpenAIRequest = LLMChatRequest(
            model: TestTokens.openAIModel,
            apiKey: TestTokens.sampleAPIKey,
            messages: [LLMChatMessage(role: .user, content: TestTokens.prompt1)],
            systemPrompt: TestTokens.systemPrompt,
            tools: permutations[0],
            cacheHints: cacheHints
        )
        let baselineOpenAIData = try OpenAIToolWireCodec.encodeRequestBody(for: baselineOpenAIRequest)

        for iteration in 0..<TestTokens.shuffleIterationsCount {
            let shuffledTools = permutations[iteration % permutations.count]
            let testRequest = LLMChatRequest(
                model: TestTokens.openAIModel,
                apiKey: TestTokens.sampleAPIKey,
                messages: [LLMChatMessage(role: .user, content: TestTokens.prompt1)],
                systemPrompt: TestTokens.systemPrompt,
                tools: shuffledTools,
                cacheHints: cacheHints
            )
            let testData = try OpenAIToolWireCodec.encodeRequestBody(for: testRequest)
            #expect(testData == baselineOpenAIData, "Iteration #\(iteration) yielded divergent Data for OpenAI")
        }
    }

    @Test("AC-1, AC-2: prefixSignatureHash is invariant to tool order, but sensitive to prompt and tool definition modifications")
    func prefixSignatureHashDeterminismAndSensitivity() {
        let toolsOrderA = [TestTokens.toolWrite, TestTokens.toolEdit, TestTokens.toolRead]
        let toolsOrderB = [TestTokens.toolRead, TestTokens.toolWrite, TestTokens.toolEdit]
        let toolsOrderC = [TestTokens.toolEdit, TestTokens.toolRead, TestTokens.toolWrite]

        let hashA = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsOrderA
        )
        let hashB = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsOrderB
        )
        let hashC = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
            systemPrompt: TestTokens.systemPrompt,
            tools: toolsOrderC
        )

        // Инвариантность к перестановкам инструментов
        #expect(hashA == hashB)
        #expect(hashB == hashC)
        #expect(hashA.count == TestTokens.expectedShortHashLength)

        // Чувствительность к изменению системного промпта
        let hashAltSystem = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
            systemPrompt: TestTokens.altSystemPrompt,
            tools: toolsOrderA
        )
        #expect(hashAltSystem != hashA)

        // Чувствительность к изменению описания инструмента
        let hashAltToolDesc = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
            systemPrompt: TestTokens.systemPrompt,
            tools: [TestTokens.toolWrite, TestTokens.toolEdit, TestTokens.toolReadWithModifiedDescription]
        )
        #expect(hashAltToolDesc != hashA)

        // Чувствительность к удалению инструмента
        let hashSubsetTools = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
            systemPrompt: TestTokens.systemPrompt,
            tools: [TestTokens.toolWrite, TestTokens.toolEdit]
        )
        #expect(hashSubsetTools != hashA)
    }

    @Test("AC-1: LLMPromptCacheWirePolicy cryptographic helpers and endpoint resolver verify contract invariants")
    func wirePolicyCryptographicHelpersAndProviderResolver() {
        // SHA-256 hex длина 64 и нижний регистр
        let rawText = "test-string-for-hash"
        let hex = LLMPromptCacheWirePolicy.sha256Hex(rawText)
        #expect(hex.count == TestTokens.expectedSha256Length)
        #expect(hex == hex.lowercased())

        // shortSHA256Hex длина 12 и совпадение с префиксом
        let shortHex = LLMPromptCacheWirePolicy.shortSHA256Hex(rawText)
        #expect(shortHex.count == TestTokens.expectedShortHashLength)
        #expect(hex.hasPrefix(shortHex))

        // makePromptCacheKey детерминированность
        let sessionID = UUID()
        let key1 = LLMPromptCacheWirePolicy.makePromptCacheKey(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking
        )
        let key2 = LLMPromptCacheWirePolicy.makePromptCacheKey(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking
        )
        let key3 = LLMPromptCacheWirePolicy.makePromptCacheKey(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .decision
        )
        #expect(key1 == key2)
        #expect(key1 != key3)
        #expect(key1.count == TestTokens.expectedSha256Length)

        // LLMProviderEndpointKind resolver coverage
        #expect(LLMProviderEndpointKind.resolve(from: "OpenAI") == .openAI)
        #expect(LLMProviderEndpointKind.resolve(from: "openai") == .openAI)
        #expect(LLMProviderEndpointKind.resolve(from: "https://api.openai.com/v1/chat/completions") == .openAI)

        #expect(LLMProviderEndpointKind.resolve(from: "OpenRouter") == .openRouter)
        #expect(LLMProviderEndpointKind.resolve(from: "openrouter") == .openRouter)
        #expect(LLMProviderEndpointKind.resolve(from: "https://openrouter.ai/api/v1/chat/completions") == .openRouter)

        #expect(LLMProviderEndpointKind.resolve(from: "Anthropic") == .anthropic)
        #expect(LLMProviderEndpointKind.resolve(from: "anthropic") == .anthropic)
        #expect(LLMProviderEndpointKind.resolve(from: "https://api.anthropic.com/v1/messages") == .anthropic)

        #expect(LLMProviderEndpointKind.resolve(from: "Google Gemini") == .googleGemini)
        #expect(LLMProviderEndpointKind.resolve(from: "gemini") == .googleGemini)
        #expect(LLMProviderEndpointKind.resolve(from: "google") == .googleGemini)

        #expect(LLMProviderEndpointKind.resolve(from: "DeepSeek") == .deepSeek)
        #expect(LLMProviderEndpointKind.resolve(from: "deepseek") == .deepSeek)

        #expect(LLMProviderEndpointKind.resolve(from: "http://localhost:11434") == .custom)
    }
}
