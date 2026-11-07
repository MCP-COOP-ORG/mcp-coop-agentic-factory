---
id: "module:tests.suite"
entityType: "Module"
title: "Mirrored Unit & UI Verification Suites"
layer: "Tests"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-06"
superseded_by: null
tags: ["macos", "swift-testing", "xcuitest", "unit-tests", "ui-tests", "sandbox", "seatbelt", "runtime", "llm", "changes-scanner", "worktree", "system-harness", "terminal"]
source_files:
  - "agentic-factoryTests/Core/Persistence/AppProfileStoreTests.swift"
  - "agentic-factoryTests/Core/Persistence/JSONLSessionEventStoreTests.swift"
  - "agentic-factoryTests/Core/Persistence/SessionArtifactStoreTests.swift"
  - "agentic-factoryTests/Core/Runtime/AgentKernelSessionStartTests.swift"
  - "agentic-factoryTests/Core/Runtime/AgentReActLoopRunnerTests.swift"
  - "agentic-factoryTests/Core/Runtime/AgentToolExecutorsTests.swift"
  - "agentic-factoryTests/Core/Runtime/HarnessSystemPromptBuilderTests.swift"
  - "agentic-factoryTests/Core/Runtime/LLMModelRuntimeTests.swift"
  - "agentic-factoryTests/Core/Runtime/LLMToolWireCodecTests.swift"
  - "agentic-factoryTests/Core/Runtime/SessionCatalogServiceTests.swift"
  - "agentic-factoryTests/Core/Runtime/SystemHarnessDatasetLoaderTests.swift"
  - "agentic-factoryTests/Core/Runtime/SystemHarnessRuntimeIntegrationTests.swift"
  - "agentic-factoryTests/Core/Runtime/SystemHarnessTopologyGraphTests.swift"
  - "agentic-factoryTests/Core/Runtime/WorkspaceHarnessScannerTests.swift"
  - "agentic-factoryTests/Core/Runtime/SwiftASTSymbolScannerTests.swift"
  - "agentic-factoryTests/Core/Runtime/WorkspaceContextGraphScannerTests.swift"
  - "agentic-factoryTests/Core/Runtime/QueryContextToolAndTreeTests.swift"
  - "agentic-factoryTests/Core/Sandbox/SandboxTestSupport.swift"
  - "agentic-factoryTests/Core/Sandbox/PathCanonicalizerTests.swift"
  - "agentic-factoryTests/Core/Sandbox/ScratchWorkspaceProviderTests.swift"
  - "agentic-factoryTests/Core/Sandbox/WorkspaceSnapshotServiceTests.swift"
  - "agentic-factoryTests/Core/Sandbox/WorkspaceChangesScannerTests.swift"
  - "agentic-factoryTests/Core/Sandbox/WorkspaceFileDiffProviderTests.swift"
  - "agentic-factoryTests/Core/Sandbox/SeatbeltProfileBuilderTests.swift"
  - "agentic-factoryTests/Core/Sandbox/CleanEnvironmentBuilderTests.swift"
  - "agentic-factoryTests/Core/Sandbox/SandboxProcessRunnerTests.swift"
  - "agentic-factoryTests/Core/Localization/Manager/LanguageManagerTests.swift"
  - "agentic-factoryTests/Core/Localization/Models/AppLanguageTests.swift"
  - "agentic-factoryTests/Core/Theme/Manager/ThemeManagerTests.swift"
  - "agentic-factoryTests/Core/Theme/Models/ThemeTypeTests.swift"
  - "agentic-factoryTests/Features/Workspace/ViewModels/WorkspaceViewModelTests.swift"
  - "agentic-factoryTests/Features/WorkspaceTerminal/WorkspaceTerminalSessionPoolTests.swift"
  - "agentic-factoryTests/Features/Inspector/ViewModels/InspectorViewModelTests.swift"
  - "agentic-factoryTests/Features/AgentLogs/ViewModels/AgentLogsViewModelTests.swift"
  - "agentic-factoryTests/Features/AgentChanges/ViewModels/AgentChangesViewModelTests.swift"
  - "agentic-factoryTests/Features/AgentChanges/AgentDiffViewerViewModelTests.swift"
  - "agentic-factoryTests/Features/AgentArtifacts/ViewModels/AgentArtifactsViewModelTests.swift"
  - "agentic-factoryTests/Features/PromptComposer/ViewModels/PromptComposerViewModelTests.swift"
  - "agentic-factoryTests/Features/Settings/Models/SettingsSectionTests.swift"
  - "agentic-factoryTests/Features/Settings/ViewModels/SettingsViewModelTests.swift"
  - "agentic-factoryTests/Features/Sidebar/Models/SidebarModeTests.swift"
  - "agentic-factoryTests/Features/Sidebar/Models/SidebarSectionKindTests.swift"
  - "agentic-factoryTests/Features/Sidebar/ViewModels/SidebarViewModelTests.swift"
  - "agentic-factoryUITests/Core/UITestTokens.swift"
  - "agentic-factoryUITests/Features/Inspector/InspectorUITests.swift"
  - "agentic-factoryUITests/Features/AgentLogs/AgentLogsUITests.swift"
  - "agentic-factoryUITests/Features/AgentChanges/AgentChangesUITests.swift"
  - "agentic-factoryUITests/Features/Settings/SettingsModalUITests.swift"
  - "agentic-factoryUITests/Features/Sidebar/SidebarUITests.swift"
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
    target: "module:feature.sidebar"
  - type: "DEPENDS_ON"
    target: "module:feature.workspace"
  - type: "DEPENDS_ON"
    target: "module:feature.inspector"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-logs"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-changes"
  - type: "DEPENDS_ON"
    target: "module:feature.detail-settings"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Module: `Tests.Suite` (`module:tests.suite`)

## Responsibility
Provides 100% automated verification across Unit tests (`Swift Testing` framework in `agentic-factoryTests`) and End-to-End UI tests (`XCUITest` in `agentic-factoryUITests`), mirroring the main target's directory hierarchy.

## Key Suites
* **Unit Tests (`agentic-factoryTests`):**
  * `Core/Persistence`: [`AppProfileStoreTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Persistence/AppProfileStoreTests.swift), [`JSONLSessionEventStoreTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Persistence/JSONLSessionEventStoreTests.swift)
  * `Core/Sandbox`: [`SandboxTestSupport`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Sandbox/SandboxTestSupport.swift), [`PathCanonicalizerTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Sandbox/PathCanonicalizerTests.swift), [`ScratchWorkspaceProviderTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Sandbox/ScratchWorkspaceProviderTests.swift), [`WorkspaceSnapshotServiceTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Sandbox/WorkspaceSnapshotServiceTests.swift), [`WorkspaceChangesScannerTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Sandbox/WorkspaceChangesScannerTests.swift), [`SeatbeltProfileBuilderTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Sandbox/SeatbeltProfileBuilderTests.swift), [`CleanEnvironmentBuilderTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Sandbox/CleanEnvironmentBuilderTests.swift), [`SandboxProcessRunnerTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Sandbox/SandboxProcessRunnerTests.swift)
  * `Core/Runtime`: [`AgentKernelSessionStartTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Runtime/AgentKernelSessionStartTests.swift), [`SessionCatalogServiceTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Runtime/SessionCatalogServiceTests.swift)
  * `Core/Localization`: [`AppLanguageTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Localization/Models/AppLanguageTests.swift), [`LanguageManagerTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Localization/Manager/LanguageManagerTests.swift)
  * `Core/Theme`: [`ThemeTypeTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Theme/Models/ThemeTypeTests.swift), [`ThemeManagerTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Core/Theme/Manager/ThemeManagerTests.swift)
  * `Features/Workspace`: [`WorkspaceViewModelTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Features/Workspace/ViewModels/WorkspaceViewModelTests.swift)
  * `Features/Inspector`: [`InspectorViewModelTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Features/Inspector/ViewModels/InspectorViewModelTests.swift)
  * `Features/AgentLogs`: [`AgentLogsViewModelTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Features/AgentLogs/ViewModels/AgentLogsViewModelTests.swift)
  * `Features/AgentChanges`: [`AgentChangesViewModelTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Features/AgentChanges/ViewModels/AgentChangesViewModelTests.swift)
  * `Features/Settings`: [`SettingsSectionTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Features/Settings/Models/SettingsSectionTests.swift), [`SettingsViewModelTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Features/Settings/ViewModels/SettingsViewModelTests.swift)
  * `Features/Sidebar`: [`SidebarModeTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Features/Sidebar/Models/SidebarModeTests.swift), [`SidebarSectionKindTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Features/Sidebar/Models/SidebarSectionKindTests.swift), [`SidebarViewModelTests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryTests/Features/Sidebar/ViewModels/SidebarViewModelTests.swift)
* **UI Tests (`agentic-factoryUITests`):**
  * [`UITestTokens`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryUITests/Core/UITestTokens.swift), [`InspectorUITests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryUITests/Features/Inspector/InspectorUITests.swift), [`AgentLogsUITests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryUITests/Features/AgentLogs/AgentLogsUITests.swift), [`AgentChangesUITests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryUITests/Features/AgentChanges/AgentChangesUITests.swift), [`SidebarUITests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryUITests/Features/Sidebar/SidebarUITests.swift), [`SettingsModalUITests`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factoryUITests/Features/Settings/SettingsModalUITests.swift)
