---
id: "module:tests.suite"
entityType: "Module"
title: "Unit & UI Verification Suites"
layer: "Tests"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-10"
superseded_by: null
tags: ["swift-testing", "xcuitest", "seatbelt-integration", "worktree-tests", "context-graph-tests", "react-loop-tests"]
source_files:
  - "agentic-factoryTests/Core/Localization/Manager/LanguageManagerTests.swift"
  - "agentic-factoryTests/Core/Localization/Models/AppLanguageTests.swift"
  - "agentic-factoryTests/Core/Persistence/AppProfileStoreTests.swift"
  - "agentic-factoryTests/Core/Persistence/JSONLSessionEventStoreTests.swift"
  - "agentic-factoryTests/Core/Persistence/JSONLTelemetryStoreTests.swift"
  - "agentic-factoryTests/Core/Persistence/SessionArtifactStoreTests.swift"
  - "agentic-factoryTests/Core/Runtime/AgentCacheLifecycleAndCompactionTests.swift"
  - "agentic-factoryTests/Core/Runtime/AgentCognitiveGraphRunnerTests.swift"
  - "agentic-factoryTests/Core/Runtime/AgentKernelSessionStartTests.swift"
  - "agentic-factoryTests/Core/Runtime/AgentReActLoopRunnerTests.swift"
  - "agentic-factoryTests/Core/Runtime/AgentToolExecutorsTests.swift"
  - "agentic-factoryTests/Core/Runtime/HarnessSystemPromptBuilderTests.swift"
  - "agentic-factoryTests/Core/Runtime/LLMModelRuntimeTests.swift"
  - "agentic-factoryTests/Core/Runtime/LLMRateLimitStrategyTests.swift"
  - "agentic-factoryTests/Core/Runtime/LLMPromptCacheWireCodecTests.swift"
  - "agentic-factoryTests/Core/Runtime/LLMTokenUsageCodecTests.swift"
  - "agentic-factoryTests/Core/Runtime/LLMToolWireCodecTests.swift"
  - "agentic-factoryTests/Core/Runtime/QueryContextToolAndTreeTests.swift"
  - "agentic-factoryTests/Core/Runtime/SessionCatalogServiceTests.swift"
  - "agentic-factoryTests/Core/Runtime/SwiftASTSymbolScannerTests.swift"
  - "agentic-factoryTests/Core/Runtime/SystemHarnessDatasetLoaderTests.swift"
  - "agentic-factoryTests/Core/Runtime/SystemHarnessRuntimeIntegrationTests.swift"
  - "agentic-factoryTests/Core/Runtime/SystemHarnessTopologyGraphTests.swift"
  - "agentic-factoryTests/Core/Runtime/WorkspaceContextGraphScannerTests.swift"
  - "agentic-factoryTests/Core/Runtime/WorkspaceTechStackScannerTests.swift"
  - "agentic-factoryTests/Core/Runtime/WorkspaceHarnessScannerTests.swift"
  - "agentic-factoryTests/Core/Sandbox/CleanEnvironmentBuilderTests.swift"
  - "agentic-factoryTests/Core/Sandbox/PathCanonicalizerTests.swift"
  - "agentic-factoryTests/Core/Sandbox/SandboxProcessRunnerTests.swift"
  - "agentic-factoryTests/Core/Sandbox/SandboxTestSupport.swift"
  - "agentic-factoryTests/Core/Sandbox/ScratchWorkspaceProviderTests.swift"
  - "agentic-factoryTests/Core/Sandbox/SeatbeltProfileBuilderTests.swift"
  - "agentic-factoryTests/Core/Sandbox/WorkspaceChangesScannerTests.swift"
  - "agentic-factoryTests/Core/Sandbox/WorkspaceFileDiffProviderTests.swift"
  - "agentic-factoryTests/Core/Sandbox/WorkspaceSnapshotServiceTests.swift"
  - "agentic-factoryTests/Core/Theme/Manager/ThemeManagerTests.swift"
  - "agentic-factoryTests/Core/Theme/Models/ThemeTypeTests.swift"
  - "agentic-factoryTests/Features/AgentArtifacts/ViewModels/AgentArtifactsViewModelTests.swift"
  - "agentic-factoryTests/Features/AgentChanges/AgentDiffViewerViewModelTests.swift"
  - "agentic-factoryTests/Features/AgentChanges/ViewModels/AgentChangesViewModelTests.swift"
  - "agentic-factoryTests/Features/AgentLogs/ViewModels/AgentLogsViewModelTests.swift"
  - "agentic-factoryTests/Features/AgentOutput/ViewModels/AgentOutputViewModelTests.swift"
  - "agentic-factoryTests/Features/Inspector/ViewModels/InspectorViewModelTests.swift"
  - "agentic-factoryTests/Features/PromptComposer/ViewModels/PromptComposerViewModelTests.swift"
  - "agentic-factoryTests/Features/Settings/Models/SettingsSectionTests.swift"
  - "agentic-factoryTests/Features/Settings/ViewModels/SettingsViewModelTests.swift"
  - "agentic-factoryTests/Features/Sidebar/Models/SidebarModeTests.swift"
  - "agentic-factoryTests/Features/Sidebar/Models/SidebarSectionKindTests.swift"
  - "agentic-factoryTests/Features/Sidebar/ViewModels/SidebarViewModelTests.swift"
  - "agentic-factoryTests/Features/Workspace/ViewModels/WorkspaceViewModelTests.swift"
  - "agentic-factoryTests/Features/Workspace/WorkspaceTelemetryTileTreeBuilderTests.swift"
  - "agentic-factoryTests/Features/WorkspaceTerminal/WorkspaceTerminalSessionPoolTests.swift"
  - "agentic-factoryTests/MCPSandboxAndSessionPoolTests.swift"
  - "agentic-factoryTests/MCPToolRoutingAndDisclosureTests.swift"
  - "agentic-factoryTests/MCPConnectorsViewModelTests.swift"
  - "agentic-factoryUITests/Core/BaseUITestCase.swift"
  - "agentic-factoryUITests/Core/UITestTokens.swift"
  - "agentic-factoryUITests/Features/AgentArtifacts/AgentArtifactsUITests.swift"
  - "agentic-factoryUITests/Features/AgentChanges/AgentChangesUITests.swift"
  - "agentic-factoryUITests/Features/AgentLogs/AgentLogsUITests.swift"
  - "agentic-factoryUITests/Features/AgentOutput/AgentOutputUITests.swift"
  - "agentic-factoryUITests/Features/Inspector/InspectorUITests.swift"
  - "agentic-factoryUITests/Features/PromptComposer/PromptComposerUITests.swift"
  - "agentic-factoryUITests/Features/Settings/SettingsModalUITests.swift"
  - "agentic-factoryUITests/Features/Sidebar/SidebarUITests.swift"
  - "agentic-factoryUITests/Features/Workspace/WorkspaceUITests.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.sandbox"
  - type: "DEPENDS_ON"
    target: "module:core.runtime"
  - type: "DEPENDS_ON"
    target: "module:system.harness"
  - type: "DEPENDS_ON"
    target: "module:feature.sidebar"
  - type: "DEPENDS_ON"
    target: "module:feature.workspace"
  - type: "DEPENDS_ON"
    target: "module:feature.workspace-terminal"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-output"
  - type: "DEPENDS_ON"
    target: "module:feature.prompt-composer"
  - type: "DEPENDS_ON"
    target: "module:feature.inspector"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-logs"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-changes"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-artifacts"
  - type: "DEPENDS_ON"
    target: "module:feature.detail-settings"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Module: Unit & UI Verification Suites (`module:tests.suite`)

> Provides mirrored `Swift Testing` unit suites and `XCUITest` end-to-end UI verification suites validating all core services, runtime sandboxes, and feature workflows.

## 1. Architectural Responsibility
- Verifies `Core`, `SystemHarness`, and `Features` modules through 44 isolated unit test suites (`agentic-factoryTests`) and 11 end-to-end UI test suites (`agentic-factoryUITests`).
- Executes real temporary filesystem, Git worktree, and `sandbox-exec` Seatbelt integration tests alongside deterministic mock-driven ViewModel tests.
- Enforces zero magic strings in UI automation by querying elements exclusively through centralized `UITestTokens` mirrored from `AppAccessibilityIDs`.

## 2. Key Subsystems & Types
- **Sandbox & Persistence Unit Suites (`Core/Sandbox`, `Core/Persistence`)** — Validates `PathCanonicalizer`, `SeatbeltProfileBuilder`, `SandboxProcessRunner`, `WorkspaceSnapshotService`, `WorkspaceChangesScanner`, `WorkspaceFileDiffProvider`, `JSONLSessionEventStore`, and `SessionArtifactStore`.
- **Runtime, ReAct & Context Graph Unit Suites (`Core/Runtime`)** — Tests `AgentKernel`, `AgentReActLoopRunner`, the 6 coding tool executors, `WorkspaceContextGraphScanner`, `SwiftASTSymbolScanner`, `WorkspaceHarnessScanner`, and LLM wire codecs.
- **SystemHarness, Theme & Localization Unit Suites** — Verifies bundled dataset loading, topology compilation, `ThemeManager` KVO appearance resolution, and `LanguageManager` bundle switching.
- **Feature ViewModel Unit Suites (`Features/*`)** — Tests state transitions across `SidebarViewModel`, `WorkspaceViewModel`, `WorkspaceTerminalSessionPool`, `AgentOutputViewModel`, `PromptComposerViewModel`, `InspectorViewModel`, and `SettingsViewModel`.
- **`BaseUITestCase`, `UITestTokens` & Feature UI Suites (`agentic-factoryUITests`)** — End-to-end `XCUITest` suites verifying window layouts, keyboard shortcuts, and interactive flows across all feature columns.

## 3. Graph Relations
- **Implements / Exposes:** None
- **Depends On:** [[mod-core-theme]], [[mod-core-localization]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-system-harness]], [[mod-feature-sidebar]], [[mod-feature-workspace]], [[mod-feature-workspace-terminal]], [[mod-feature-agent-output]], [[mod-feature-prompt-composer]], [[mod-feature-inspector]], [[mod-feature-agent-logs]], [[mod-feature-agent-changes]], [[mod-feature-agent-artifacts]], [[mod-feature-detail-settings]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
