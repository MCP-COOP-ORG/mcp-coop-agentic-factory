---
id: "mod:engine-context"
entityType: "Module"
title: "Engine Context"
summary: "Headless .context/ v3.0 graph scanner, 7-contour integrity validator, AST symbol extractor, TechStack detector, and token estimator."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-11"
unit: "EngineContext"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["context-graph", "ast-scanner", "token-budget"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineContext/GraphScanner/ContextGraphDiffImpactAnalyzer.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/GraphScanner/ContextGraphIntegrityValidator+Validation.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/GraphScanner/ContextGraphIntegrityValidator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/GraphScanner/ContextGraphNodeParser.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/GraphScanner/ContextGraphTokenEstimator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/GraphScanner/WorkspaceContextGraphScanner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/ObsidianBridge/ObsidianGraphBridgeService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/SwiftAST/SwiftASTSymbolScanner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/TechStack/BundledTechStackCatalogLoader.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/TechStack/TechStackManifestDependencyExtractor.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineContext/TechStack/WorkspaceTechStackScanner.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineContextTests/ContextGraphDiffImpactAnalyzerTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineContextTests/ContextGraphEdgeCasesAndTokenTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineContextTests/SwiftASTSymbolScannerTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineContextTests/TechStackScannerAndCatalogTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineContextTests/WorkspaceContextGraphScannerTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-context-graph-v3]]"
  - type: "IMPLEMENTS"
    target: "[[con-context-graph-v3]]"
---
# Engine Context

Headless infrastructure module that parses `.context/` (`SCHEMA.md v3.0`), extracts declaration-level `#L` anchors, detects workspace technology manifests, and builds token-enriched `ContextGraphSnapshot` values.

## 1. Architectural Role
- Parses strict YAML `v3.0` frontmatter (`workspace` manifest, module boundary passports, `source_files`, `test_files`, and `Tier A / Tier B` relations) across `index.md` and `entities/{systems,modules,contracts,workflows,decisions}`.
- Validates all `7` integrity contours, computes `treeDepth` and `parentNodeID` over the `CONTAINS` spanning tree, and orders nodes via deterministic pre-order DFS.
- Formats `<project_context_slice>` XML payloads, enforces the **Parent-Hub Traversal Guard** as a single source of truth shared with `mod-engine-runtime-execution`, and provides deterministic zero-disk-I/O diff impact analysis (`ContextGraphDiffImpactAnalyzer`) mapping changed paths to owning modules, linked `IMPLEMENTS`/`USES` contracts, and untracked files.

## 2. Hard Invariants & Boundaries
- Zero UI, `EngineRuntime`, or `EngineSandbox` imports; communicates exclusively through pure `mod-domain` entities and protocols.
- Zero hardcoded project directory names: untracked file discovery reads `index.md -> workspace` roots, extensions, and ignored directories.
- `ObsidianGraphBridgeService` is strictly optional and updates `.obsidian/graph.json` only when `.obsidian/` already exists.

## 3. State & Data Rules
- Stateless `Sendable` value services; every scan returns a fresh immutable `ContextGraphSnapshot` (or `.empty` for scratch workspaces and malformed root manifests).
