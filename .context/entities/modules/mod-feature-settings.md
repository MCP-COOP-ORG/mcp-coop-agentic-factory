---
id: "mod:feature-settings"
entityType: "Module"
title: "Feature Settings"
summary: "Application preferences and modal editor suite covering appearance/locale, external IDEs, runtime/sandbox policies, LLM model chains, and MCP connectors."
layer: "Features"
status: "active"
updated_at: "2026-11-21"
unit: "FeatureSettings"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["preferences-ui", "model-catalog", "mcp-configuration"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/MCPConnectorEditorModalWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/ModelAndMCPEditorModals.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Models/ModelsCatalogSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/GeneralAppearanceSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/ProjectSettingsModalWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/Sections/RuntimeSandboxSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSettings/SettingsModalWidget.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/WorkbenchAndFeatureWidgetsSmokeTests.swift"
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[con-llm-streaming-and-decisions-wire]]"
  - type: "USES"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
  - type: "USES"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
  - type: "IMPLEMENTS"
    target: "[[con-sidebar-projects-and-conversations]]"
---
# Feature Settings

Application preferences and modal editor suite covering appearance/locale, external IDEs, runtime/sandbox policies, LLM model chains, and MCP connectors.

## 1. Architectural Role
- Provides SettingsModalWidget alongside ModelEditorModalWidget and MCPConnectorEditorModalWidget inside DSModalFrame.
- Configures theme/language overrides, engineering/rate-limit/sandbox modes, Keychain-backed LLM model descriptors, and MCP server presets.

## 2. Hard Invariants & Boundaries
- Consumes SettingsStore, OrchestrationStore, and ModalRouter via environment; forbids direct UserDefaults, Keychain, file panel, or Engine* calls.

## 3. State & Data Rules
- Manages local form draft buffers inside modal editors and commits validated changes via store action ports.
