// ABOUTME: PresentationStateTests/TelemetryObservatoryProjectionTests.swift
// ROLE: Юнит-тесты честной модели метаданных LLMModelTelemetryMetadata, проектора 3-зонной обсерватории и legacy JSONL.
// BOUNDARIES: Тестирует исключительно чистые неизолированные типы Domain без UI и файловой системы.
// CONTEXT: Верифицирует приоритет колец (HTTP -> Context -> Session Share), отсутствие фейковых $ и совместимость декодирования.

@testable import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("TelemetryObservatoryProjectionEngine & Model Telemetry Metadata")
struct TelemetryObservatoryProjectionTests {
    @Test
    func `Computes exact token cost and server cache savings only when pricing metadata is configured`() {
        let pricing = LLMModelTokenPricing(
            uncachedInputUSD: 0.15,
            cacheReadInputUSD: 0.0375,
            cacheCreationInputUSD: 0.15,
            outputUSD: 0.60,
            reasoningOutputUSD: 3.50
        )
        let usage = LLMTokenUsage(
            inputTokens: 1_000_000,
            outputTokens: 500_000,
            cacheReadInputTokens: 400_000,
            cacheCreationInputTokens: 100_000,
            reasoningOutputTokens: 200_000
        )

        let cost = pricing.estimateCostUSD(for: usage)
        let expectedCost = 0.5 * 0.15 + 0.4 * 0.0375 + 0.1 * 0.15 + 0.3 * 0.60 + 0.2 * 3.50
        #expect(abs(cost - expectedCost) < 0.0001)

        let savings = pricing.estimateCacheSavingsUSD(for: usage)
        let expectedSavings = 0.4 * (0.15 - 0.0375)
        #expect(abs(savings - expectedSavings) < 0.0001)
        #expect(pricing.estimateCostUSD(for: .zero) == 0)
    }

    @Test
    func `Decodes legacy LLMModelDescriptor JSON without telemetryMetadata and round-trips with metadata`() throws {
        let descriptor = LLMModelDescriptor(
            title: "Claude Sonnet",
            provider: "OpenRouter",
            modelIdentifier: "anthropic/claude-sonnet-4",
            telemetryMetadata: LLMModelTelemetryMetadata(
                contextWindowTokens: 200_000,
                rateLimitRequestsPerMinute: 60,
                pricingPerMillionTokens: LLMModelTokenPricing(
                    uncachedInputUSD: 3.0,
                    cacheReadInputUSD: 0.3,
                    cacheCreationInputUSD: 3.75,
                    outputUSD: 15.0
                )
            )
        )
        let encoded = try JSONEncoder().encode(descriptor)
        let decoded = try JSONDecoder().decode(LLMModelDescriptor.self, from: encoded)
        #expect(decoded.telemetryMetadata == descriptor.telemetryMetadata)

        let legacyModel = LLMModelDescriptor(
            title: "Local",
            provider: "Ollama",
            modelIdentifier: "qwen2.5",
            telemetryMetadata: nil
        )
        let legacyData = try JSONEncoder().encode(legacyModel)
        let decodedLegacy = try JSONDecoder().decode(LLMModelDescriptor.self, from: legacyData)
        #expect(decodedLegacy.telemetryMetadata == nil)
    }

    @Test
    func `Builds honest zero state with nil cost and 0% session share when no metadata is configured`() {
        let model = LLMModelDescriptor(title: "Gemini", provider: "OpenRouter", modelIdentifier: "google/gemini-3.1")
        let snapshot = TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: [:],
                boundModelsBySlot: [.thinking: model],
                allModels: [model],
                rateLimitsByModelKey: [:],
                groupingMode: .byAgent,
                selectedTurnID: nil,
                selectedModelKey: nil,
                undoRollbacksCount: 0
            )
        )

        #expect(snapshot.isEmptySession == true)
        #expect(snapshot.turns.isEmpty)
        #expect(snapshot.summary.totalTokens == 0)
        #expect(snapshot.economics.estimatedTotalCostUSD == nil)
        #expect(snapshot.modelRings.count == 1)
        #expect(snapshot.modelRings.first?.outerRingSource == .sessionShareFallback)
        #expect(snapshot.modelRings.first?.outerRingRatio == 0.0)
        #expect(snapshot.modelRings.first?.cacheHitRatio == 0.0)
    }

    @Test
    func `Uses priority order for outer ring: HTTP quota > telemetryMetadata context > session share`() throws {
        let sessionID = UUID()
        let now = Date()
        let (snapA, snapB, modelB) = makeOuterRingPriorityFixtures(sessionID: sessionID, now: now)

        let proj = TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: [.defaultRoot: snapA, AgentInstanceID(roleSlug: "explorer"): snapB],
                boundModelsBySlot: [.execution: modelB],
                allModels: [modelB],
                rateLimitsByModelKey: [:],
                groupingMode: .byAgent,
                selectedTurnID: nil,
                selectedModelKey: nil,
                undoRollbacksCount: 0,
                referenceDate: now
            )
        )

        #expect(proj.economics.estimatedTotalCostUSD == nil)
        #expect(proj.economics.totalDeclaredTools == 30)
        #expect(proj.economics.totalEmittedTools == 6)
        #expect(proj.economics.averageSystemPromptTokens == 200)
        #expect(proj.performanceAndReliability.stepsCount == 2)
        // В шагах нет tool_duration_ms и tool_failures_count -> честный nil для прочерка "—"
        #expect(proj.performanceAndReliability.toolDurationMilliseconds == nil)
        #expect(proj.performanceAndReliability.toolFailuresCount == nil)
        #expect(proj.performanceAndReliability.toolSuccessRatePercentage == nil)

        let keyA = LLMModelCapabilitiesTokens.makeModelKey(provider: "OpenRouter", modelID: "model-a")
        let keyB = LLMModelCapabilitiesTokens.makeModelKey(provider: "OpenAI", modelID: "model-b")
        let ringA = try #require(proj.modelRings.first(where: { $0.modelKey == keyA }))
        let ringB = try #require(proj.modelRings.first(where: { $0.modelKey == keyB }))

        #expect(ringA.outerRingSource == .sessionShareFallback)
        #expect(ringA.outerRingPrimaryLabel == "67%")
        #expect(ringB.outerRingSource == .contextWindowMetadata)

        // Фильтрация по selectedModelKey: нижняя зона пересчитывается строго по шагам Model B, но верхний график
        // остаётся полным
        let filteredProj = TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: [.defaultRoot: snapA, AgentInstanceID(roleSlug: "explorer"): snapB],
                boundModelsBySlot: [.execution: modelB],
                allModels: [modelB],
                rateLimitsByModelKey: [:],
                groupingMode: .byModel,
                selectedTurnID: nil,
                selectedModelKey: keyB,
                undoRollbacksCount: 0,
                referenceDate: now
            )
        )
        #expect(filteredProj.turns.count == 1)
        #expect(filteredProj.summary.totalTokens == 3000)
        #expect(filteredProj.modelRings.count == 2)
        #expect(filteredProj.economics.totalUsage.totalTokens == 1000)
        #expect(filteredProj.economics.totalDeclaredTools == 10)
        #expect(filteredProj.economics.totalEmittedTools == 2)
        #expect(filteredProj.performanceAndReliability.stepsCount == 1)
    }

    private func makeOuterRingPriorityFixtures(
        sessionID: UUID,
        now: Date
    ) -> (AgentSessionTelemetrySnapshot, AgentSessionTelemetrySnapshot, LLMModelDescriptor) {
        let t1 = UUID()
        let stepA = makeStep(
            sessionID: sessionID, turnID: t1, turnIndex: 1, stepIndex: 1,
            actor: .defaultRoot, module: .thinking, provider: "OpenRouter",
            modelID: "model-a", modelName: "Model A",
            input: 1500, output: 500, cached: 600, sysPrompt: 300,
            declared: 20, emitted: 4, ttft: 200, duration: 1000, timestamp: now
        )
        let stepB = makeStep(
            sessionID: sessionID, turnID: t1, turnIndex: 1, stepIndex: 1,
            actor: AgentInstanceID(roleSlug: "explorer"), module: .execution, provider: "OpenAI",
            modelID: "model-b", modelName: "Model B",
            input: 800, output: 200, cached: 400, sysPrompt: 100,
            declared: 10, emitted: 2, ttft: 300, duration: 1200, timestamp: now.addingTimeInterval(1)
        )
        let modelB = LLMModelDescriptor(
            title: "Model B",
            provider: "OpenAI",
            modelIdentifier: "model-b",
            telemetryMetadata: LLMModelTelemetryMetadata(contextWindowTokens: 100_000)
        )
        let snapA = AgentSessionTelemetrySnapshot.rebuilding(
            sessionID: sessionID,
            agentActor: .defaultRoot,
            from: [stepA]
        )
        let snapB = AgentSessionTelemetrySnapshot.rebuilding(
            sessionID: sessionID,
            agentActor: AgentInstanceID(roleSlug: "explorer"),
            from: [stepB]
        )
        return (snapA, snapB, modelB)
    }

    @Test
    func `Computes P95 TTFT across 20 steps, protects tok/s, and scopes bottom deck to selectedTurnID`() {
        let sessionID = UUID()
        let t1 = UUID()
        let t2 = UUID()
        let now = Date()

        var t1Steps: [AgentTelemetryStepRecord] = []
        for idx in 1 ... 19 {
            t1Steps.append(makeStep(
                sessionID: sessionID, turnID: t1, turnIndex: 1, stepIndex: idx,
                actor: .defaultRoot, module: .execution, provider: "OpenAI", modelID: "gpt-4o", modelName: "GPT-4o",
                input: 1000, output: 100, cached: 500, sysPrompt: 150,
                declared: 4, emitted: 1, ttft: idx * 100, duration: idx * 100 + 500,
                timestamp: now.addingTimeInterval(TimeInterval(idx)), bust: idx == 1 ? .coldStart : .none,
                toolDuration: 100, toolFailures: 0
            ))
        }
        let t2Step = makeStep(
            sessionID: sessionID, turnID: t2, turnIndex: 2, stepIndex: 1,
            actor: .defaultRoot, module: .thinking, provider: "OpenAI", modelID: "gpt-4o", modelName: "GPT-4o",
            input: 500, output: 100, cached: 0, sysPrompt: 150,
            declared: 4, emitted: 2, ttft: 5000, duration: 4000,
            timestamp: now.addingTimeInterval(25), bust: .ttlExpired,
            toolDuration: 250, toolFailures: 1
        )

        let snap = AgentSessionTelemetrySnapshot.rebuilding(
            sessionID: sessionID,
            agentActor: .defaultRoot,
            from: t1Steps + [t2Step]
        )
        let fullProj = TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: [.defaultRoot: snap], boundModelsBySlot: [:], rateLimitsByModelKey: [:],
                groupingMode: .byAgent, selectedTurnID: nil, selectedModelKey: nil,
                undoRollbacksCount: 2, referenceDate: now
            )
        )
        #expect(fullProj.performanceAndReliability.p95TTFTMilliseconds == 1900)
        #expect(fullProj.performanceAndReliability.averageTokensPerSecond > 0)
        #expect(fullProj.performanceAndReliability.toolDurationMilliseconds == 2150)
        #expect(fullProj.performanceAndReliability.toolSuccessRatePercentage == 95)

        let scopedProj = TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: [.defaultRoot: snap], boundModelsBySlot: [:], rateLimitsByModelKey: [:],
                groupingMode: .byAgent, selectedTurnID: t2, selectedModelKey: nil,
                undoRollbacksCount: 2, referenceDate: now
            )
        )
        #expect(scopedProj.selectedTurnSteps.count == 1)
        #expect(scopedProj.economics.totalUsage.inputTokens == 500)
        #expect(scopedProj.performanceAndReliability.toolSuccessRatePercentage == 50)
    }

    @Test
    func `Orders models Pinned -> Unpinned and isolates Drag & Drop reordering within each group`() {
        let catalog = ["m1", "m2", "m3", "m4"]
        let step1 = TelemetryModelOrderEngine.togglePin("m3", catalogKeys: catalog, orderedKeys: [], pinnedKeys: [])
        #expect(step1.pinnedKeys == ["m3"])
        #expect(step1.orderedKeys == ["m3", "m1", "m2", "m4"])

        let step2 = TelemetryModelOrderEngine.togglePin(
            "m4",
            catalogKeys: catalog,
            orderedKeys: step1.orderedKeys,
            pinnedKeys: step1.pinnedKeys
        )
        #expect(step2.pinnedKeys == ["m3", "m4"])
        #expect(step2.orderedKeys == ["m3", "m4", "m1", "m2"])

        // Перестановка внутри Pinned разрешена
        let movedPinned = TelemetryModelOrderEngine.move(
            sourceKey: "m4",
            before: "m3",
            catalogKeys: catalog,
            orderedKeys: step2.orderedKeys,
            pinnedKeys: step2.pinnedKeys
        )
        #expect(movedPinned.orderedKeys == ["m4", "m3", "m1", "m2"])

        // Перестановка внутри Unpinned разрешена
        let movedUnpinned = TelemetryModelOrderEngine.move(
            sourceKey: "m2",
            before: "m1",
            catalogKeys: catalog,
            orderedKeys: movedPinned.orderedKeys,
            pinnedKeys: movedPinned.pinnedKeys
        )
        #expect(movedUnpinned.orderedKeys == ["m4", "m3", "m2", "m1"])

        // Перенос между Pinned и Unpinned запрещён
        let crossGroup = TelemetryModelOrderEngine.move(
            sourceKey: "m1",
            before: "m4",
            catalogKeys: catalog,
            orderedKeys: movedUnpinned.orderedKeys,
            pinnedKeys: movedUnpinned.pinnedKeys
        )
        #expect(crossGroup.orderedKeys == ["m4", "m3", "m2", "m1"])
    }

    @Test
    func `Combines selectedTurnID and selectedModelKey filters, preserves legacy nil tool metrics, and keeps Summary equal to turns sum`() {
        let sessionID = UUID()
        let turn1ID = UUID()
        let turn2ID = UUID()
        let now = Date()
        let telemetryByAgent = makeCombinedFilterTelemetry(
            sessionID: sessionID,
            turn1ID: turn1ID,
            turn2ID: turn2ID,
            now: now
        )

        let byAgent = TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: telemetryByAgent,
                boundModelsBySlot: [:],
                rateLimitsByModelKey: [:],
                groupingMode: .byAgent,
                selectedTurnID: nil,
                selectedModelKey: nil,
                undoRollbacksCount: 0,
                referenceDate: now
            )
        )
        let byModel = TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: telemetryByAgent,
                boundModelsBySlot: [:],
                rateLimitsByModelKey: [:],
                groupingMode: .byModel,
                selectedTurnID: nil,
                selectedModelKey: nil,
                undoRollbacksCount: 0,
                referenceDate: now
            )
        )

        #expect(byAgent.turns.count == 2)
        #expect(byAgent.summary.totalTokens == byAgent.turns.reduce(0) { $0 + $1.totalTokens })
        #expect(byAgent.summary.totalTokens == byModel.summary.totalTokens)
        #expect(byAgent.performanceAndReliability.toolDurationMilliseconds == nil)
        #expect(byAgent.performanceAndReliability.toolSuccessRatePercentage == nil)

        let claudeKey = LLMModelCapabilitiesTokens.makeModelKey(provider: "Anthropic", modelID: "claude-b")
        let combined = TelemetryObservatoryProjectionEngine.project(
            .init(
                telemetryByAgent: telemetryByAgent,
                boundModelsBySlot: [:],
                rateLimitsByModelKey: [:],
                groupingMode: .byModel,
                selectedTurnID: turn1ID,
                selectedModelKey: claudeKey,
                undoRollbacksCount: 0,
                referenceDate: now
            )
        )
        #expect(combined.selectedTurnSteps.count == 1)
        #expect(combined.selectedTurnSteps.first?.modelDisplayName == "Claude-B")
        #expect(combined.economics.totalUsage.totalTokens == 2300)
    }

    private func makeCombinedFilterTelemetry(
        sessionID: UUID,
        turn1ID: UUID,
        turn2ID: UUID,
        now: Date
    ) -> [AgentActorTag: AgentSessionTelemetrySnapshot] {
        let mainT1 = makeStep(
            sessionID: sessionID, turnID: turn1ID, turnIndex: 1, stepIndex: 1,
            actor: .defaultRoot, module: .thinking, provider: "OpenAI", modelID: "gpt-a", modelName: "GPT-A",
            input: 1000, output: 200, cached: 400, sysPrompt: 300, declared: 10, emitted: 2,
            ttft: 400, duration: 1000, timestamp: now
        )
        let subT1 = makeStep(
            sessionID: sessionID, turnID: turn1ID, turnIndex: 1, stepIndex: 2,
            actor: AgentInstanceID(roleSlug: "explorer"), module: .execution, provider: "Anthropic",
            modelID: "claude-b",
            modelName: "Claude-B",
            input: 2000, output: 300, cached: 1000, sysPrompt: 250, declared: 8, emitted: 3,
            ttft: 300, duration: 900, timestamp: now.addingTimeInterval(1)
        )
        let mainT2 = makeStep(
            sessionID: sessionID, turnID: turn2ID, turnIndex: 2, stepIndex: 1,
            actor: .defaultRoot, module: .thinking, provider: "OpenAI", modelID: "gpt-a", modelName: "GPT-A",
            input: 1500, output: 250, cached: 500, sysPrompt: 300, declared: 10, emitted: 1,
            ttft: 350, duration: 800, timestamp: now.addingTimeInterval(2)
        )
        return [
            .defaultRoot: AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: .defaultRoot,
                from: [mainT1, mainT2]
            ),
            AgentInstanceID(roleSlug: "explorer"): AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: AgentInstanceID(roleSlug: "explorer"),
                from: [subT1]
            )
        ]
    }

    // swiftlint:disable:next function_parameter_count
    private func makeStep(
        sessionID: UUID,
        turnID: UUID,
        turnIndex: Int,
        stepIndex: Int,
        actor: AgentActorTag,
        module: AgentModelModuleKind,
        provider: String,
        modelID: String,
        modelName: String,
        input: Int,
        output: Int,
        cached: Int,
        sysPrompt: Int,
        declared: Int,
        emitted: Int,
        ttft: Int,
        duration: Int,
        timestamp: Date,
        bust: AgentCacheBustReason = .none,
        toolDuration: Int? = nil,
        toolFailures: Int? = nil
    ) -> AgentTelemetryStepRecord {
        AgentTelemetryStepRecord(
            timestamp: timestamp,
            projectName: "test",
            sessionID: sessionID,
            turnID: turnID,
            turnIndex: turnIndex,
            promptPreview: "Turn \(turnIndex)",
            stepIndex: stepIndex,
            agentActor: actor,
            engineeringMode: .graph,
            moduleKind: module,
            providerKind: provider,
            modelID: modelID,
            modelDisplayName: modelName,
            usage: LLMTokenUsage(inputTokens: input, outputTokens: output, cacheReadInputTokens: cached),
            systemPromptTokens: sysPrompt,
            declaredToolCount: declared,
            toolCallsEmittedCount: emitted,
            ttftMilliseconds: ttft,
            durationMilliseconds: duration,
            finishStatus: .completed,
            cacheAnalytics: AgentStepCacheAnalytics(
                windowState: bust == .none ? .hot : .coldExpired,
                cacheBustReason: bust,
                isSystemPromptPinned: true
            ),
            toolExecutionDurationMilliseconds: toolDuration,
            toolFailuresCount: toolFailures
        )
    }
}
