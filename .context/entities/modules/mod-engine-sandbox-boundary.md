---
id: "mod:engine-sandbox.boundary"
entityType: "Module"
title: "EngineSandbox — Boundary"
summary: "EngineSandbox — Boundary module within build unit EngineSandbox (14 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["boundary"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/GitAndShellTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/GitStatusOutputParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/MicroVMAndBrowserTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/PathCanonicalizer.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/SafeGitCommandRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/SandboxPathTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/ScratchWorkspaceProvider.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/SeatbeltProfileTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/ShadowWorkspaceDryRunService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceChangesRevertService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceChangesScanner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceFileDiffProvider.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceSafeFileWalker.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Boundary/WorkspaceSnapshotService.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/BoundaryAndCanonicalizerTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/GitChangesDiffAndShadowTests.swift"
relations: []
---
# EngineSandbox — Boundary

EngineSandbox — Boundary module within build unit EngineSandbox (14 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->
