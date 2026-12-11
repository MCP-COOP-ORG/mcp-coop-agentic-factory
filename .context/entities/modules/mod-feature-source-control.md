---
id: "mod:feature-source-control"
entityType: "Module"
title: "Feature Source Control"
summary: "Git workflow widget suite isolating STTextView TextKit 2 unified diff rendering, flat A/M/D changes list with Commit/Push and Revert All confirmation, checkout switching, and shadow dry-run review."
layer: "Features"
status: "active"
updated_at: "2026-12-11"
unit: "FeatureSourceControl"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: ["STTextView"]
tags: ["source-control", "diff-viewer", "worktree-selector"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/Changes/SourceControlChangesRowComponents.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/Changes/SourceControlChangesWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/Changes/WorkspaceCheckoutSelectorWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/DiffIntentHeaderStripView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/MultiFileDiffViewerModalWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/STUnifiedDiffTextViewBridge.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/ShadowDryRunArenaHeaderView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/ShadowDryRunReviewModalWidget.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/WorkbenchAndFeatureWidgetsSmokeTests.swift"
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
  - type: "IMPLEMENTS"
    target: "[[con-trailing-sidebar-diagnostics-and-changes]]"
---
# Feature Source Control

Git workflow widget suite isolating STTextView TextKit 2 unified diff rendering, flat A/M/D changes list with Commit/Push and Revert All confirmation, checkout switching, and shadow dry-run review.

## 1. Architectural Role
- Provides `SourceControlChangesWidget` (flat chromeless A/M/D icon filter bar, file rows with highlighted extensions and colored `+N / -M` deltas, green `Commit` popover, red `Revert All` confirmation, bottom-pinned `Unpushed Commits` section with yellow `Push`), `WorkspaceCheckoutSelectorWidget`, `MultiFileDiffViewerModalWidget`, `ShadowDryRunReviewModalWidget`, and `DiffIntentHeaderStripView` (`#H-N` handoff attribution chips, affected `.context/` contracts/untracked badges, and 1-click `Reject & Explain` feedback popover).
- Encapsulates high-performance TextKit 2 unified diff rendering and hunk/file revert actions behind `STUnifiedDiffTextViewBridge`.
- Renders interactive review of speculative APFS Copy-on-Write shadow dry-runs and 2-candidate Arena comparisons (`ShadowDryRunArenaHeaderView`, `Candidate A | B` selector, verification/judge badges, `Apply Winner` / `Discard Both`) before applying changes to the active workspace.

## 2. Hard Invariants & Boundaries
- Sole target permitted to link `STTextView` via `internal import STTextView`; zero `STTextView` or `AppKit` types escape package signatures.
- Zero direct `git` process executions; dispatches all Git mutations, commits, pushes, and reverts via `SourceControlActionPort` in `AppComposition`.

## 3. State & Data Rules
- Reads working-tree status, unified diffs, intent-linked diff metadata (`diffIntentMetadata`), and speculative shadow dry-run deltas from `SourceControlStore` and `AppWorkspaceContext`; routes diff rejection comments through `WorkbenchEventDispatcher` (`.submitDiffHunkFeedback`) without importing `FeatureChat`.
- Binds Git branch selection and workspace isolation modes (`.standard`, `.gitBranch`, `.apfsShadowCow`) to active session context.
