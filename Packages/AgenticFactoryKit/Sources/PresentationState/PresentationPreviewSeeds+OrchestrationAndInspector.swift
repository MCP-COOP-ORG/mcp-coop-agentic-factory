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
        static let explorerAgentID = "agent:explorer-1"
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
        static let changedDirPresentation = "Packages/AgenticFactoryKit/Sources/PresentationState"
        static let changedFileOrchestration = "OrchestrationStore.swift"
        static let changedFileDiagnostics = "DiagnosticsStore.swift"
        static let changedFileOneID = UUID(uuidString: "66666666-6666-4666-8666-666666666601") ?? UUID()
        static let changedFileTwoID = UUID(uuidString: "66666666-6666-4666-8666-666666666602") ?? UUID()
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
        static let logEntryOneID = UUID(uuidString: "77777777-7777-4777-8777-777777777701") ?? UUID()
        static let logEntryTwoID = UUID(uuidString: "77777777-7777-4777-8777-777777777702") ?? UUID()
        static let logMessageBootstrap = "Loaded workspace authority and model chains."
        static let logMessageSubagent = "Explorer #1 indexed 12 Swift symbols."
        static let artifactPlanID = UUID(uuidString: "88888888-8888-4888-8888-888888888801") ?? UUID()
        static let artifactPlanFileName = "implementation_plan.md"
        static let artifactPlanPath = "/Users/preview/.mcp-coop/artifacts/implementation_plan.md"
        static let artifactPlanSHA = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        static let browserURL = "https://developer.apple.com/documentation/observation"
        static let browserOrigin = "https://developer.apple.com"
        static let dryRunDeltaID = UUID(uuidString: "99999999-9999-4999-8999-999999999901") ?? UUID()
        static let dryRunCommand = "swift test --filter PresentationStateTests"
        static let dryRunShadowRoot = "/Users/preview/.mcp-coop/shadow/22222222-2222-4222-8222-222222222201"
        static let dryRunStdout = "Test run with 12 tests passed."
    }

    private enum PreviewMetrics {
        static let ruleSectionCount = 4
        static let ruleEstimatedTokens = 320
        static let explorerTouchedTokens = 480
        static let explorerWindowTokens = 1920
        static let reviewerTouchedTokens = 640
        static let reviewerWindowTokens = 2450
        static let contextMarkdownTokens = 180
        static let contextQuerySliceTokens = 120
        static let mcpToolsCount = 4
        static let addedLinesOne = 92
        static let addedLinesTwo = 48
        static let deletedLinesTwo = 6
        static let commitAddedLines = 140
        static let dryRunDurationMilliseconds = 140
        static let artifactByteCount = 2048
        static let thirtySecondsAgoOffset: TimeInterval = -30
        static let ninetySecondsAgoOffset: TimeInterval = -90
        static let twoMinutesAgoOffset: TimeInterval = -120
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
                    sectionCount: PreviewMetrics.ruleSectionCount,
                    estimatedTokens: PreviewMetrics.ruleEstimatedTokens,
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
        actorTag: .defaultRoot,
        name: AgentActorTag.defaultRoot.defaultRoleTitle,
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
        actorTag: AgentInstanceID(roleSlug: "explorer"),
        name: Slice3BPreviewTokens.explorerAgentName,
        description: Slice3BPreviewTokens.explorerAgentDescription,
        systemPrompt: Slice3BPreviewTokens.explorerAgentPrompt,
        updatedAt: referenceTimestamp
    )

    static let sampleAgentCatalog = AgentCatalogConfiguration(
        agents: [sampleMainAgentManifest, sampleExplorerAgentManifest]
    )

    static let sampleModelChainsByAgent: [AgentActorTag: [AgentModelModuleKind: [UUID]]] = [
        .defaultRoot: [
            .thinking: [thinkingModelID],
            .decision: [decisionModelID],
            .execution: [executionModelID]
        ],
        AgentInstanceID(roleSlug: "explorer"): [
            .execution: [executionModelID]
        ]
    ]

    static let sampleSubagentLifecycleStates: [AgentActorTag: SubagentLifecycleState] = [
        AgentInstanceID(roleSlug: "explorer"): .standby,
        AgentInstanceID(roleSlug: "implementer"): .sleeping,
        AgentInstanceID(roleSlug: "reviewer"): .working,
        AgentInstanceID(roleSlug: "browser"): .sleeping
    ]

    static let sampleSubagentGridSnapshot = SessionTileListSnapshot(
        orderedTileIDs: ["explorer-1", "implementer-1", "reviewer-1", "browser-1"],
        pinnedTileIDs: ["explorer-1"]
    )

    static let sampleRoleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec] = [
        .defaultRoot: SystemHarnessAgentRoleSpec.defaultFallbackSpec(
            forRoleSlug: AgentInstanceID.defaultRootRoleSlug
        ),
        AgentInstanceID(roleSlug: "explorer"): SystemHarnessAgentRoleSpec(
            id: "system.harness.role.explorer",
            roleSlug: "explorer",
            displayName: "Explorer",
            department: .researchAndDiscovery,
            summary: Slice3BPreviewTokens.explorerAgentDescription,
            promptTemplateName: "system-harness-subagent-explorer",
            allowedToolKinds: [.readFile, .searchCodebase, .queryContext],
            mcpAccessPolicy: .readOnly,
            filesystemWriteAllowed: false,
            includesContextGraphIndex: true,
            maxContextGraphDepth: 2
        ),
        AgentInstanceID(roleSlug: "implementer"): SystemHarnessAgentRoleSpec(
            id: "system.harness.role.implementer",
            roleSlug: "implementer",
            displayName: "Implementer",
            department: .engineering,
            summary: "Implements modular Swift changes.",
            promptTemplateName: "system-harness-subagent-implementer",
            allowedToolKinds: [.readFile, .writeFile, .editFile, .runCommand],
            mcpAccessPolicy: .inherited,
            filesystemWriteAllowed: true,
            includesContextGraphIndex: true,
            maxContextGraphDepth: 2
        ),
        AgentInstanceID(roleSlug: "reviewer"): SystemHarnessAgentRoleSpec(
            id: "system.harness.role.reviewer",
            roleSlug: "reviewer",
            displayName: "Reviewer",
            department: .qaAndAudit,
            summary: "Verifies diffs, tests, and invariants.",
            promptTemplateName: "system-harness-subagent-reviewer",
            allowedToolKinds: [.readFile, .searchCodebase, .runCommand],
            mcpAccessPolicy: .readOnly,
            filesystemWriteAllowed: false,
            includesContextGraphIndex: false,
            maxContextGraphDepth: 1
        ),
        AgentInstanceID(roleSlug: "browser"): SystemHarnessAgentRoleSpec(
            id: "system.harness.role.browser",
            roleSlug: "browser",
            displayName: "Browser",
            department: .researchAndDiscovery,
            summary: "Inspects web docs in sandboxed browser.",
            promptTemplateName: "system-harness-subagent-browser",
            allowedToolKinds: [.readFile, .browserNavigate, .browserSnapshot],
            mcpAccessPolicy: .none,
            filesystemWriteAllowed: false,
            includesContextGraphIndex: false,
            maxContextGraphDepth: 1
        )
    ]

    static let sampleSubagentWorkingContexts: [AgentActorTag: SubagentWorkingContextSnapshot] = [
        AgentInstanceID(roleSlug: "explorer"): SubagentWorkingContextSnapshot(
            activeBrief: Slice3BPreviewTokens.subagentBriefSample,
            recommendedNodeIDs: [Slice3BPreviewTokens.contextRootNodeID],
            queriedNodeIDs: [Slice3BPreviewTokens.contextRootNodeID],
            touchedFiles: [
                SubagentTouchedFileEntry(
                    relativePath: Slice3BPreviewTokens.touchedFilePath,
                    wasModified: false,
                    estimatedTokens: PreviewMetrics.explorerTouchedTokens
                )
            ],
            estimatedWindowTokens: PreviewMetrics.explorerWindowTokens
        ),
        AgentInstanceID(roleSlug: "reviewer"): SubagentWorkingContextSnapshot(
            activeBrief: "Verify Pipeline Mission Control state projections.",
            recommendedNodeIDs: [Slice3BPreviewTokens.contextRootNodeID],
            queriedNodeIDs: [],
            touchedFiles: [
                SubagentTouchedFileEntry(
                    relativePath: Slice3BPreviewTokens.touchedFilePath,
                    wasModified: true,
                    estimatedTokens: PreviewMetrics.reviewerTouchedTokens
                )
            ],
            estimatedWindowTokens: PreviewMetrics.reviewerWindowTokens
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
        markdownTokens: PreviewMetrics.contextMarkdownTokens,
        querySliceTokens: PreviewMetrics.contextQuerySliceTokens
    )

    static let sampleContextGraph = ContextGraphSnapshot(
        rootIndexNode: sampleContextRootNode,
        nodesByID: [sampleContextRootNode.id: sampleContextRootNode],
        orderedNodes: [sampleContextRootNode],
        systemPromptIndexTokens: PreviewMetrics.contextQuerySliceTokens,
        indexMarkdownTokens: PreviewMetrics.contextMarkdownTokens,
        totalMarkdownTokens: PreviewMetrics.contextMarkdownTokens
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
        status: .connected(toolsCount: PreviewMetrics.mcpToolsCount, resourcesCount: 2, promptsCount: 1)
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

    // MARK: - Контроль версий Git, Диффы и Диагностика

    static let sampleBranchName = Slice3BPreviewTokens.branchName

    static let sampleChangedFiles: [AgentChangedFileItem] = [
        AgentChangedFileItem(
            id: Slice3BPreviewTokens.changedFileOneID,
            directoryPath: Slice3BPreviewTokens.changedDirPresentation,
            fileName: Slice3BPreviewTokens.changedFileOrchestration,
            kind: .added,
            addedLines: PreviewMetrics.addedLinesOne,
            deletedLines: 0,
            timestamp: referenceTimestamp,
            actorTag: .defaultRoot,
            workspaceRootPath: Slice3BPreviewTokens.workspaceRootPath
        ),
        AgentChangedFileItem(
            id: Slice3BPreviewTokens.changedFileTwoID,
            directoryPath: Slice3BPreviewTokens.changedDirPresentation,
            fileName: Slice3BPreviewTokens.changedFileDiagnostics,
            kind: .modified,
            addedLines: PreviewMetrics.addedLinesTwo,
            deletedLines: PreviewMetrics.deletedLinesTwo,
            timestamp: referenceTimestamp.addingTimeInterval(PreviewMetrics.thirtySecondsAgoOffset),
            actorTag: AgentInstanceID(roleSlug: "explorer"),
            workspaceRootPath: Slice3BPreviewTokens.workspaceRootPath
        )
    ]

    static let sampleUnpushedCommits: [AgentUnpushedCommitItem] = [
        AgentUnpushedCommitItem(
            commitHash: Slice3BPreviewTokens.commitHash,
            shortHash: Slice3BPreviewTokens.commitShortHash,
            subject: Slice3BPreviewTokens.commitSubject,
            addedLines: PreviewMetrics.commitAddedLines,
            deletedLines: PreviewMetrics.deletedLinesTwo,
            timestamp: referenceTimestamp.addingTimeInterval(PreviewMetrics.twoMinutesAgoOffset)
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
            durationMilliseconds: PreviewMetrics.dryRunDurationMilliseconds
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
            actorTag: .defaultRoot,
            message: Slice3BPreviewTokens.logMessageBootstrap,
            timestamp: referenceTimestamp.addingTimeInterval(PreviewMetrics.ninetySecondsAgoOffset)
        ),
        AgentRuntimeLogRecord(
            id: Slice3BPreviewTokens.logEntryTwoID,
            level: .success,
            actorTag: AgentInstanceID(roleSlug: "explorer"),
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
            actorTag: .defaultRoot,
            artifactFilePath: Slice3BPreviewTokens.artifactPlanPath,
            byteCount: PreviewMetrics.artifactByteCount,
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
