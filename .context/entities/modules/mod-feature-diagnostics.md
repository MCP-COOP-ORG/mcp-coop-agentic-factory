---
id: "mod:feature-diagnostics"
entityType: "Module"
title: "Feature Diagnostics"
summary: "Position-independent runtime observability widgets for unified 5-kind/sortable session & security logs, quarantined artifacts with Handoffs filter, and hardened browser takeover."
layer: "Features"
status: "active"
updated_at: "2026-12-11"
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
  - "Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Logs/SecurityAuditEventRowView.swift"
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
  - type: "USES"
    target: "[[con-eval-golden-dataset-and-cli]]"
---
# Feature Diagnostics

Position-independent runtime observability widgets for unified 5-kind/sortable session & security logs, quarantined artifacts with `Handoffs` filter and lazy envelope inspection, and hardened `browser` specialist browser takeover.

## 1. Architectural Role
- Exports `DiagnosticsLogsWidget` (unified activity + security audit feed with 5-kind `DSIconFilterBar`, `DiagnosticsLogSortOrder` + actor menu, regression flagging to Golden Dataset, two-way `Save as Lesson` / `Remove from lessons` toggle synchronized with `OrchestrationStore` via `signatureSHA256` and `WorkbenchEventDispatcher`, and `SecurityAuditEventRowView`), `DiagnosticsArtifactsWidget` (including `AgentArtifactKind.handoff` filtering and lazy `HandoffEnvelope` popover inspection), and `BrowserTakeoverModalWidget`.
- Displays live injected browser viewports with Desktop/Tablet/Mobile framing, fixed-width HTTP/ms telemetry, host-verified security audit details, human handoff banners, and Finder/delete actions for quarantined session artifacts.

## 2. Hard Invariants & Boundaries
- Pure declarative views reading `DiagnosticsStore` and `ModalRouter`; zero `WebKit`, `FileManager`, `NSWorkspace`, or `Engine*` imports.

## 3. State & Data Rules
- Holds zero local subtab or sort state; reads unified `filteredLogFeedItems`, `selectedLogFilter`, `logSortOrder`, artifact groups, cached `loadedHandoffEnvelopesByID`, and browser snapshots directly from `DiagnosticsStore`.
