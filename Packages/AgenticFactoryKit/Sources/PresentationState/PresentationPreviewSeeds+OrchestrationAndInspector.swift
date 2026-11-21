// ABOUTME: PresentationState/PresentationPreviewSeeds+OrchestrationAndInspector.swift
// ROLE: Детерминированные демо-данные (включая 4 субагента, права ролей и рабочий контекст) для OrchestrationStore, SourceControlStore и DiagnosticsStore.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*, файловый ввод-вывод и случайные идентификаторы.
// CONTEXT: Питает #Preview и дымовые тесты UI-виджетов реалистичными снимками состояния без запуска движка.

package import Domain
package import Foundation

package extension PresentationPreviewSeeds {
    private enum Slice3BPreviewTokens {
        static let mainAgentID = "agent:main"
        static let mainAgentDescription = "Primary multi-agent workspace orchestrator."
        static let mainAgentPrompt = "Coordinate architecture slices and verify compilation gates."
        static let explorerAgentID = "agent:sa-1"
        static let explorerAgentName = "Explorer"
        static let explorerAgentDescription = "Fast read-only repository and context explorer."
        static let explorerAgentPrompt = "Inspect context nodes and summarize findings."
        static let subagentBriefSample = "Audit PresentationState store boundaries and preview seeds."
        static let touchedFilePath = "Packages/AgenticFactoryKit/Sources/PresentationState/OrchestrationStore.swift"
        static let contextRootNodeID = "graph:index"
        static let contextRootStem = "index"
        static let contextRootTitle = "Context Graph Index"
        static let contextRootSummary = "Root architectural map for Agentic Factory."
        static let contextRootBody = "# Index\nModular Swift 6 workspace map."
        static let contextRootCanonicalPath = "/Users/preview/Projects/agentic-factory/.context/index.md"
        static let contextRootRelativePath = ".context/index.md"
        static let contextUpdatedDate = "2026-11-15"
        static let contextTagArchitecture = "architecture-map"
        static let ruleEntityKey = "agents-md"
        static let ruleTitle = "AGENTS.md"
        static let ruleDisplayPath = ".agents/plugins/mcp-coop/rules/AGENTS.md"
        static let ruleCanonicalPath = "/Users/preview/Projects/agentic-factory/.agents/plugins/mcp-coop/rules/AGENTS.md"
        static let ruleHeadingQuality = "Code Quality & Language Standard"
        static let mcpServerID = "mcp-coop-harness"
        static let mcpServerTitle = "MCP Coop Harness"
        static let mcpDisplayPath = ".mcp.json"
        static let mcpCanonicalPath = "/Users/preview/Projects/agentic-factory/.mcp.json"
        static let mcpCommand = "npx"
        static let mcpArg = "@mcp-coop/harness-server"
        static let mcpEnvKey = "COOP_API_TOKEN"
        static let telemetryTurnID = UUID(uuidString: "55555555-5555-4555-8555-555555555501")!
        static let telemetryStepID = UUID(uuidString: "55555555-5555-4555-8555-555555555502")!
        static let telemetryProjectName = "agentic-factory"
        static let telemetryPromptPreview = "Design isolated @Observable stores for Phase 3A."
        static let telemetryModelID = "anthropic/claude-opus-4.5"
        static let telemetryModelTitle = "Claude Opus 4.5"
        static let telemetryPrefixHash = "sha256:9f86d081884c7d65"
        static let changedDirPresentation = "Packages/AgenticFactoryKit/Sources/PresentationState"
        static let changedFileOrchestration = "OrchestrationStore.swift"
        static let changedFileDiagnostics = "DiagnosticsStore.swift"
        static let changedFileOneID = UUID(uuidString: "66666666-6666-4666-8666-666666666601")!
        static let changedFileTwoID = UUID(uuidString: "66666666-6666-4666-8666-666666666602")!
        static let workspaceRootPath = "/Users/preview/Projects/agentic-factory"
        static let branchName = "feat/phase-3a-stores"
        static let commitHash = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678"
        static let commitShortHash = "a1b2c3d"
        static let commitSubject = "feat(state): add reactive orchestration and diagnostics stores"
        static let diffOldLineOne = "import Domain"
        static let diffOldLineTwo = "// placeholder"
        static let diffNewLineOne = "package import Domain"
        static let diffNewLineTwo = "import Observation"
        static let diffNewLineThree = "@Observable package final class OrchestrationStore {}"
        static let logEntryOneID = UUID(uuidString: "77777777-7777-4777-8777-777777777701")!
        static let logEntryTwoID = UUID(uuidString: "77777777-7777-4777-8777-777777777702")!
        static let logMessageBootstrap = "Loaded workspace authority and model chains."
        static let logMessageSubagent = "Subagent [SA-1] indexed 12 Swift symbols."
        static let artifactPlanID = UUID(uuidString: "88888888-8888-4888-8888-888888888801")!
        static let artifactPlanFileName = "implementation_plan.md"
        static let artifactPlanPath = "/Users/preview/.mcp-coop/artifacts/implementation_plan.md"
        static let artifactPlanSHA = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        static let browserURL = "https://developer.apple.com/documentation/observation"
        static let browserOrigin = "https://developer.apple.com"
        static let dryRunDeltaID = UUID(uuidString: "99999999-9999-4999-8999-999999999901")!
        static let dryRunCommand = "swift test --filter PresentationStateTests"
        static let dryRunShadowRoot = "/Users/preview/.mcp-coop/shadow/22222222-2222-4222-8222-222222222201"
        static let dryRunStdout = "Test run with 12 tests passed."
    }

    // MARK: - Оркестрация, Harness, Context Graph, MCP и Телеметрия

    static let sampleRuleEntityID = HarnessEntityDescriptor.makeDeterministicID(
        scope: .local,
        kind: .rule,
        uniqueKey: Slice3BPreviewTokens.ruleEntityKey
    )

    static let sampleMCPServerID = Slice3BPreviewTokens.mcpServerID

    static let sampleHarnessCatalog = HarnessCatalogSnapshot(
        items: [
            HarnessEntityDescriptor(
                id: sampleRuleEntityID,
                kind: .rule,
                scope: .local,
                title: Slice3BPreviewTokens.ruleTitle,
                sourceDisplayPath: Slice3BPreviewTokens.ruleDisplayPath,
                canonicalFilePath: Slice3BPreviewTokens.ruleCanonicalPath,
                payload: .rule(
                    sectionCount: 4,
                    estimatedTokens: 320,
                    sectionHeadings: [Slice3BPreviewTokens.ruleHeadingQuality]
                )
            ),
            HarnessEntityDescriptor(
                id: sampleMCPServerID,
                kind: .mcpServer,
                scope: .local,
                title: Slice3BPreviewTokens.mcpServerTitle,
                sourceDisplayPath: Slice3BPreviewTokens.mcpDisplayPath,
                canonicalFilePath: Slice3BPreviewTokens.mcpCanonicalPath,
                payload: .mcpServer(
                    transport: .stdio(
                        command: Slice3BPreviewTokens.mcpCommand,
                        args: [Slice3BPreviewTokens.mcpArg]
                    ),
                    envKeys: [Slice3BPreviewTokens.mcpEnvKey]
                )
            )
        ]
    )

    static let sampleMainAgentManifest = AgentManifestDescriptor(
        id: Slice3BPreviewTokens.mainAgentID,
        actorTag: .mainAgent,
        name: AgentActorTag.defaultMainAgentRoleTitle,
        description: Slice3BPreviewTokens.mainAgentDescription,
        systemPrompt: Slice3BPreviewTokens.mainAgentPrompt,
        capabilities: AgentCapabilityFlags(
            streamingSupported: true,
            subagentSpawningSupported: true,
            harnessMutationSupported: true,
            sandboxExecutionSupported: true
        ),
        boundRules: [Slice3BPreviewTokens.ruleTitle],
        boundMCPServers: [Slice3BPreviewTokens.mcpServerTitle],
        updatedAt: referenceTimestamp
    )

    static let sampleExplorerAgentManifest = AgentManifestDescriptor(
        id: Slice3BPreviewTokens.explorerAgentID,
        actorTag: .subAgent(index: 1),
        name: Slice3BPreviewTokens.explorerAgentName,
        description: Slice3BPreviewTokens.explorerAgentDescription,
        systemPrompt: Slice3BPreviewTokens.explorerAgentPrompt,
        updatedAt: referenceTimestamp
    )

    static let sampleAgentCatalog = AgentCatalogConfiguration(
        agents: [sampleMainAgentManifest, sampleExplorerAgentManifest]
    )

    static let sampleModelChainsByAgent: [AgentActorTag: [AgentModelModuleKind: [UUID]]] = [
        .mainAgent: [
            .thinking: [thinkingModelID],
            .decision: [decisionModelID],
            .execution: [executionModelID]
        ],
        .subAgent(index: 1): [
            .execution: [executionModelID]
        ]
    ]

    static let sampleSubagentLifecycleStates: [AgentActorTag: SubagentLifecycleState] = [
        .subAgent(index: 1): .standby,
        .subAgent(index: 2): .sleeping,
        .subAgent(index: 3): .working,
        .subAgent(index: 4): .sleeping
    ]

    static let sampleSubagentGridSnapshot = SessionTileListSnapshot(
        orderedTileIDs: ["SA-1", "SA-2", "SA-3", "SA-4"],
        pinnedTileIDs: ["SA-1"]
    )

    static let sampleRoleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec] = [
        .mainAgent: SystemHarnessAgentRoleSpec.defaultFallbackSpec(for: .mainAgent),
        .subAgent(index: 1): SystemHarnessAgentRoleSpec(
            id: "system.harness.role.explorer",
            actorTag: .subAgent(index: 1),
            roleSlug: "explorer",
            displayName: "Explorer",
            description: Slice3BPreviewTokens.explorerAgentDescription,
            promptTemplateName: "system-harness-subagent-explorer",
            allowedToolKinds: [.readFile, .searchCodebase, .queryContext],
            mcpAccessPolicy: .readOnly,
            filesystemWriteAllowed: false,
            includesContextGraphIndex: true,
            maxContextGraphDepth: 2
        ),
        .subAgent(index: 2): SystemHarnessAgentRoleSpec(
            id: "system.harness.role.coder",
            actorTag: .subAgent(index: 2),
            roleSlug: "coder",
            displayName: "Coder",
            description: "Implements modular Swift changes.",
            promptTemplateName: "system-harness-subagent-coder",
            allowedToolKinds: [.readFile, .writeFile, .editFile, .runCommand],
            mcpAccessPolicy: .inherited,
            filesystemWriteAllowed: true,
            includesContextGraphIndex: true,
            maxContextGraphDepth: 2
        ),
        .subAgent(index: 3): SystemHarnessAgentRoleSpec(
            id: "system.harness.role.reviewer",
            actorTag: .subAgent(index: 3),
            roleSlug: "reviewer",
            displayName: "Reviewer",
            description: "Verifies diffs, tests, and invariants.",
            promptTemplateName: "system-harness-subagent-reviewer",
            allowedToolKinds: [.readFile, .searchCodebase, .runCommand],
            mcpAccessPolicy: .readOnly,
            filesystemWriteAllowed: false,
            includesContextGraphIndex: false,
            maxContextGraphDepth: 1
        ),
        .subAgent(index: 4): SystemHarnessAgentRoleSpec(
            id: "system.harness.role.browser",
            actorTag: .subAgent(index: 4),
            roleSlug: "browser",
            displayName: "Browser",
            description: "Inspects web docs in sandboxed browser.",
            promptTemplateName: "system-harness-subagent-browser",
            allowedToolKinds: [.readFile, .browserNavigate, .browserSnapshot],
            mcpAccessPolicy: .none,
            filesystemWriteAllowed: false,
            includesContextGraphIndex: false,
            maxContextGraphDepth: 1
        )
    ]

    static let sampleSubagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot] = [
        .subAgent(index: 1): SubagentWorkingContextSnapshot(
            activeBrief: Slice3BPreviewTokens.subagentBriefSample,
            recommendedNodeIDs: [Slice3BPreviewTokens.contextRootNodeID],
            queriedNodeIDs: [Slice3BPreviewTokens.contextRootNodeID],
            touchedFiles: [
                SubagentTouchedFileEntry(
                    relativePath: Slice3BPreviewTokens.touchedFilePath,
                    wasModified: false,
                    estimatedTokens: 480
                )
            ],
            estimatedWindowTokens: 1920
        ),
        .subAgent(index: 3): SubagentWorkingContextSnapshot(
            activeBrief: "Verify Pipeline Mission Control state projections.",
            recommendedNodeIDs: [Slice3BPreviewTokens.contextRootNodeID],
            queriedNodeIDs: [],
            touchedFiles: [
                SubagentTouchedFileEntry(
                    relativePath: Slice3BPreviewTokens.touchedFilePath,
                    wasModified: true,
                    estimatedTokens: 640
                )
            ],
            estimatedWindowTokens: 2450
        )
    ]

    static let sampleContextRootNode = ContextGraphNodeDescriptor(
        id: Slice3BPreviewTokens.contextRootNodeID,
        fileStem: Slice3BPreviewTokens.contextRootStem,
        kind: .index,
        layer: .crossCutting,
        title: Slice3BPreviewTokens.contextRootTitle,
        summaryText: Slice3BPreviewTokens.contextRootSummary,
        markdownBody: Slice3BPreviewTokens.contextRootBody,
        updatedAt: Slice3BPreviewTokens.contextUpdatedDate,
        tags: [Slice3BPreviewTokens.contextTagArchitecture],
        sourceFiles: [],
        missingSourceFiles: [],
        relations: [],
        astSymbols: [],
        validationIssues: [],
        canonicalFilePath: Slice3BPreviewTokens.contextRootCanonicalPath,
        relativeDisplayPath: Slice3BPreviewTokens.contextRootRelativePath,
        markdownTokens: 180,
        querySliceTokens: 120
    )

    static let sampleContextGraph = ContextGraphSnapshot(
        rootIndexNode: sampleContextRootNode,
        nodesByID: [sampleContextRootNode.id: sampleContextRootNode],
        orderedNodes: [sampleContextRootNode],
        systemPromptIndexTokens: 120,
        indexMarkdownTokens: 180,
        totalMarkdownTokens: 180
    )

    static let sampleMCPServerSnapshot = MCPServerSessionSnapshot(
        serverID: Slice3BPreviewTokens.mcpServerID,
        serverTitle: Slice3BPreviewTokens.mcpServerTitle,
        scope: .local,
        transport: .stdio(
            command: Slice3BPreviewTokens.mcpCommand,
            args: [Slice3BPreviewTokens.mcpArg]
        ),
        requiredEnvKeys: [Slice3BPreviewTokens.mcpEnvKey],
        status: .connected(toolsCount: 4, resourcesCount: 2, promptsCount: 1)
    )

    static let sampleMCPSnapshotsByServerID: [String: MCPServerSessionSnapshot] = [
        sampleMCPServerSnapshot.serverID: sampleMCPServerSnapshot
    ]

    static let sampleMCPConnectorPresets: [MCPConnectorPresetDescriptor] = [
        MCPConnectorPresetDescriptor(
            id: "github",
            title: "GitHub",
            summary: "Repositories, issues, and pull requests",
            symbolName: "chevron.left.forwardslash.chevron.right",
            defaultTransport: .streamableHTTP(url: "https://api.githubcopilot.com/mcp/"),
            requiredEnvKeys: ["GITHUB_TOKEN"]
        ),
        MCPConnectorPresetDescriptor(
            id: "filesystem",
            title: "Filesystem",
            summary: "Workspace file read/write tools",
            symbolName: "folder",
            defaultTransport: .stdio(command: "npx", args: ["-y", "@modelcontextprotocol/server-filesystem", "."]),
            requiredEnvKeys: []
        )
    ]

    static let sampleSessionTelemetry: AgentSessionTelemetrySnapshot = sampleTelemetryByAgent[.mainAgent] ?? .empty(
        sessionID: projectSessionID,
        agentActor: .mainAgent
    )

    static let sampleTelemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] = {
        let t1ID = Slice3BPreviewTokens.telemetryTurnID
        let t2ID = UUID(uuidString: "55555555-5555-4555-8555-555555555511")!
        let t3ID = UUID(uuidString: "55555555-5555-4555-8555-555555555512")!
        let maSteps = [
            makeTelemetryStep(
                id: Slice3BPreviewTokens.telemetryStepID,
                turnID: t1ID,
                turnIndex: 1,
                stepIndex: 1,
                prompt: Slice3BPreviewTokens.telemetryPromptPreview,
                actor: .mainAgent,
                module: .thinking,
                modelID: Slice3BPreviewTokens.telemetryModelID,
                modelName: Slice3BPreviewTokens.telemetryModelTitle,
                input: 2400,
                output: 640,
                cached: 1800,
                reasoning: 220,
                ttft: 310,
                duration: 1420,
                toolDuration: 0,
                toolFailures: 0,
                bust: .coldStart
            ),
            makeTelemetryStep(
                id: UUID(uuidString: "55555555-5555-4555-8555-555555555503")!,
                turnID: t2ID,
                turnIndex: 2,
                stepIndex: 1,
                prompt: "Add Swift Charts stacked bars and model rings",
                actor: .mainAgent,
                module: .decision,
                modelID: "openai/gpt-4.1",
                modelName: "GPT-4.1",
                input: 4800,
                output: 920,
                cached: 3600,
                reasoning: 180,
                ttft: 240,
                duration: 1850,
                toolDuration: 340,
                toolFailures: 0,
                bust: .none
            ),
            makeTelemetryStep(
                id: UUID(uuidString: "55555555-5555-4555-8555-555555555504")!,
                turnID: t3ID,
                turnIndex: 3,
                stepIndex: 1,
                prompt: "Verify unit tests and audit DAG",
                actor: .mainAgent,
                module: .execution,
                modelID: "deepseek/deepseek-chat",
                modelName: "DeepSeek V3",
                input: 6200,
                output: 1150,
                cached: 5100,
                reasoning: 0,
                ttft: 190,
                duration: 1640,
                toolDuration: 420,
                toolFailures: 1,
                bust: .none
            )
        ]
        let saSteps = [
            makeTelemetryStep(
                id: UUID(uuidString: "55555555-5555-4555-8555-555555555505")!,
                turnID: t2ID,
                turnIndex: 2,
                stepIndex: 1,
                prompt: "Add Swift Charts stacked bars and model rings",
                actor: .subAgent(index: 1),
                module: .execution,
                modelID: "deepseek/deepseek-chat",
                modelName: "DeepSeek V3",
                input: 3100,
                output: 780,
                cached: 2400,
                reasoning: 0,
                ttft: 210,
                duration: 1180,
                toolDuration: 260,
                toolFailures: 0,
                bust: .none
            )
        ]
        return [
            .mainAgent: AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: projectSessionID,
                agentActor: .mainAgent,
                from: maSteps
            ),
            .subAgent(index: 1): AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: projectSessionID,
                agentActor: .subAgent(index: 1),
                from: saSteps
            )
        ]
    }()

    private static func makeTelemetryStep(
        id: UUID, turnID: UUID, turnIndex: Int, stepIndex: Int, prompt: String, actor: AgentActorTag,
        module: AgentModelModuleKind, modelID: String, modelName: String,
        input: Int, output: Int, cached: Int, reasoning: Int, ttft: Int, duration: Int,
        toolDuration: Int, toolFailures: Int, bust: AgentCacheBustReason
    ) -> AgentTelemetryStepRecord {
        AgentTelemetryStepRecord(
            id: id, timestamp: referenceTimestamp, projectID: primaryProjectID,
            projectName: Slice3BPreviewTokens.telemetryProjectName, sessionID: projectSessionID,
            turnID: turnID, turnIndex: turnIndex, promptPreview: prompt, stepIndex: stepIndex,
            agentActor: actor, engineeringMode: .graph, moduleKind: module,
            providerKind: LLMProviderPreset.openRouter.rawValue, modelID: modelID, modelDisplayName: modelName,
            usage: LLMTokenUsage(
                inputTokens: input,
                outputTokens: output,
                cacheReadInputTokens: cached,
                reasoningOutputTokens: reasoning
            ),
            systemPromptTokens: 520, declaredToolCount: 8, toolCallsEmittedCount: toolDuration > 0 ? 2 : 0,
            ttftMilliseconds: ttft, durationMilliseconds: duration, finishStatus: .completed,
            cacheAnalytics: AgentStepCacheAnalytics(
                windowState: bust == .coldStart ? .coldExpired : .hot, cacheBustReason: bust,
                prefixHash: Slice3BPreviewTokens.telemetryPrefixHash, isSystemPromptPinned: true,
                branchIsolatedSavedTokens: 420, progressiveDisclosureSavedTokens: 960,
                readCacheHitsCount: 2, readCacheSavedTokens: 310, compactionApplied: turnIndex >= 3,
                compactedMessagesCount: turnIndex >= 3 ? 4 : 0, compactionSavedTokens: turnIndex >= 3 ? 540 : 0
            ),
            toolExecutionDurationMilliseconds: toolDuration, toolFailuresCount: toolFailures, wasFailoverAttempt: false
        )
    }

    // MARK: - Контроль версий Git, Диффы и Диагностика

    static let sampleBranchName = Slice3BPreviewTokens.branchName

    static let sampleChangedFiles: [AgentChangedFileItem] = [
        AgentChangedFileItem(
            id: Slice3BPreviewTokens.changedFileOneID,
            directoryPath: Slice3BPreviewTokens.changedDirPresentation,
            fileName: Slice3BPreviewTokens.changedFileOrchestration,
            kind: .added,
            addedLines: 92,
            deletedLines: 0,
            timestamp: referenceTimestamp,
            actorTag: .mainAgent,
            workspaceRootPath: Slice3BPreviewTokens.workspaceRootPath
        ),
        AgentChangedFileItem(
            id: Slice3BPreviewTokens.changedFileTwoID,
            directoryPath: Slice3BPreviewTokens.changedDirPresentation,
            fileName: Slice3BPreviewTokens.changedFileDiagnostics,
            kind: .modified,
            addedLines: 48,
            deletedLines: 6,
            timestamp: referenceTimestamp.addingTimeInterval(-30),
            actorTag: .subAgent(index: 1),
            workspaceRootPath: Slice3BPreviewTokens.workspaceRootPath
        )
    ]

    static let sampleUnpushedCommits: [AgentUnpushedCommitItem] = [
        AgentUnpushedCommitItem(
            commitHash: Slice3BPreviewTokens.commitHash,
            shortHash: Slice3BPreviewTokens.commitShortHash,
            subject: Slice3BPreviewTokens.commitSubject,
            addedLines: 140,
            deletedLines: 6,
            timestamp: referenceTimestamp.addingTimeInterval(-120)
        )
    ]

    static func makeSampleDiffDocument(for fileItem: AgentChangedFileItem) -> AgentFileDiffDocument {
        AgentFileDiffDocument.build(
            for: fileItem,
            oldLines: [Slice3BPreviewTokens.diffOldLineOne, Slice3BPreviewTokens.diffOldLineTwo],
            newLines: [
                Slice3BPreviewTokens.diffNewLineOne,
                Slice3BPreviewTokens.diffNewLineTwo,
                Slice3BPreviewTokens.diffNewLineThree
            ]
        )
    }

    static let sampleDiffDocument = makeSampleDiffDocument(for: sampleChangedFiles[0])

    static let sampleShadowDryRunOutcome = ShadowDryRunOutcome(
        executionResult: SandboxExecutionResult(
            exitCode: 0,
            stdout: Data(Slice3BPreviewTokens.dryRunStdout.utf8),
            durationMilliseconds: 140
        ),
        delta: ShadowExecutionDelta(
            id: Slice3BPreviewTokens.dryRunDeltaID,
            sessionID: projectSessionID,
            commandLine: Slice3BPreviewTokens.dryRunCommand,
            executedTier: .seatbeltProcess,
            shadowRootPath: Slice3BPreviewTokens.dryRunShadowRoot,
            modifiedRelativePaths: [Slice3BPreviewTokens.touchedFilePath]
        )
    )

    static let sampleRuntimeLogs: [AgentRuntimeLogRecord] = [
        AgentRuntimeLogRecord(
            id: Slice3BPreviewTokens.logEntryOneID,
            level: .info,
            actorTag: .mainAgent,
            message: Slice3BPreviewTokens.logMessageBootstrap,
            timestamp: referenceTimestamp.addingTimeInterval(-90)
        ),
        AgentRuntimeLogRecord(
            id: Slice3BPreviewTokens.logEntryTwoID,
            level: .success,
            actorTag: .subAgent(index: 1),
            message: Slice3BPreviewTokens.logMessageSubagent,
            timestamp: referenceTimestamp
        )
    ]

    static let sampleArtifacts: [AgentArtifactItem] = [
        AgentArtifactItem(
            id: Slice3BPreviewTokens.artifactPlanID,
            fileName: Slice3BPreviewTokens.artifactPlanFileName,
            kind: .plan,
            timestamp: referenceTimestamp,
            actorTag: .mainAgent,
            artifactFilePath: Slice3BPreviewTokens.artifactPlanPath,
            byteCount: 2048,
            sha256Hex: Slice3BPreviewTokens.artifactPlanSHA
        )
    ]

    static let sampleBrowserHostFacts = BrowserHostFactsSnapshot(
        horizonMode: .externalWeb,
        currentURL: Slice3BPreviewTokens.browserURL,
        currentOrigin: Slice3BPreviewTokens.browserOrigin,
        visitedOrigins: [Slice3BPreviewTokens.browserOrigin]
    )
}
