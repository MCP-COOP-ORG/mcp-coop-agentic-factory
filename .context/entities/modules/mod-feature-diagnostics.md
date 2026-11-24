---
id: "mod:feature-diagnostics"
entityType: "Module"
title: "Feature Diagnostics"
summary: "Position-independent runtime observability widgets for actor/level-filtered session logs, quarantined artifacts, and hardened [SA-4] browser takeover."
layer: "Features"
status: "active"
updated_at: "2026-11-24"
unit: "FeatureDiagnostics"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["runtime-logs", "quarantined-artifacts", "browser-takeover"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Artifacts/DiagnosticsArtifactsWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Browser/BrowserFooterBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Browser/BrowserHeaderBarView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Browser/BrowserModalTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Browser/BrowserSecurityAuditPopover.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Browser/BrowserTakeoverModalWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Logs/DiagnosticsLogsWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Logs/SecurityAuditLogView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Shared/DiagnosticsSidebarScaffold.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[con-hardened-browser-split-horizon]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
  - type: "IMPLEMENTS"
    target: "[[con-trailing-sidebar-diagnostics-and-changes]]"
---
# Feature Diagnostics

Position-independent runtime observability widgets for actor/level-filtered session logs, quarantined artifacts, and hardened [SA-4] browser takeover.

## 1. Architectural Role
- Exports DiagnosticsLogsWidget, DiagnosticsArtifactsWidget, and the XL BrowserTakeoverModalWidget (with BrowserHeaderBarView, BrowserFooterBarView, and BrowserSecurityAuditPopover) over shared DesignSystem primitives.
- Displays live injected browser viewports with Desktop/Tablet/Mobile framing, fixed-width HTTP/ms telemetry, host-verified security audit details, human handoff banners, and Finder/delete actions for quarantined session artifacts.

## 2. Hard Invariants & Boundaries
- Pure declarative views reading DiagnosticsStore and ModalRouter; zero WebKit, FileManager, NSWorkspace, or Engine* imports.

## 3. State & Data Rules
- Holds only local UI filter selections while sourcing log entries, artifact groups, and browser snapshots from DiagnosticsStore.
