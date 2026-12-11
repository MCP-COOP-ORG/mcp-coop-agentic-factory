---
id: "mod:engine-sandbox.boundary"
entityType: "Module"
title: "EngineSandbox — Boundary"
summary: "Filesystem confinement boundary enforcing realpath canonicalization, protected path guards, sterile Git execution, APFS CoW shadow runs, and workspace diffs."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-11"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["Containerization"]
tags: ["path-confinement", "sterile-git", "shadow-cow"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/BoundaryProcessExecutor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/CleanEnvironmentBuilder.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/GitAndShellTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/GitStatusOutputParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/MicroVMAndBrowserTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/OutputDLPScrubber.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/PathCanonicalizer.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/SafeGitCommandRunner+Async.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/SafeGitCommandRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/SandboxPathTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/ScratchWorkspaceProvider.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/SeatbeltProfileTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/ShadowWorkspaceDryRunService+GC.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/ShadowWorkspaceDryRunService+Race.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/ShadowWorkspaceDryRunService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceChangesRevertService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceChangesScanner+Enumeration.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceChangesScanner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceFileDiffProvider.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceSafeFileWalker.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceSnapshotService.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/BoundaryAndCanonicalizerTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/DLPScrubberExtendedRulesTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/GitBranchListAndCheckoutTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/GitChangesDiffAndShadowTests+ShadowDryRun.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/GitChangesDiffAndShadowTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/SandboxHardeningTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
  - type: "IMPLEMENTS"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---
# EngineSandbox — Boundary

Filesystem confinement boundary enforcing realpath canonicalization, protected path guards, sterile Git execution, APFS CoW shadow runs, and workspace diffs.

## 1. Architectural Role
- Validates canonical paths via PathCanonicalizer, blocks symlink escapes and protected path mutations (.git/hooks, .agents, .env*), and executes shell-free /usr/bin/git commands (including main-first local branch listing and validated branch checkout).
- Manages ephemeral 0o700 Scratch directories, speculative APFS Copy-on-Write shadow dry runs and named race candidate clones (`ShadowWorkspaceDryRunService.createRaceClone`, `buildRaceDelta`, `discardShadowDirectory`), unified/Myers file diffs, and granular change reverts.

## 2. Hard Invariants & Boundaries
- Forbids shell command interpolation, host user git-config leakage during status scans, and any file access outside WorkspaceAuthority roots.

## 3. State & Data Rules
- Maintains actor-isolated shadow clone staging directories, serializes `git worktree add/remove` per `projectRootPath` via `GitWorktreeCoordinator` with `git worktree remove --force` teardown, and produces immutable Git/APFS workspace change snapshots.
