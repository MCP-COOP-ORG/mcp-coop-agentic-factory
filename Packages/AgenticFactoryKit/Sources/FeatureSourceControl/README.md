# FeatureSourceControl

Self-contained `@MainActor` Git workflow widget providing the `Local Checkout / Worktree` isolation selector, live working-tree change lists, unpushed commit actions, and the multi-file TextKit 2 Diff Viewer modal with hunk/file revert. This is the only target permitted to link the external `STTextView` package (`internal import STTextView`). Reads reactive diff and shadow-run state from `SourceControlStore`.
