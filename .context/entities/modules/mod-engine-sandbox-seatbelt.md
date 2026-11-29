---
id: "mod:engine-sandbox.seatbelt"
entityType: "Module"
title: "EngineSandbox — Seatbelt"
summary: "Deny-default Seatbelt SBPL profile generator, sterile Clean ENV builder, tier router, and streaming/bounded sandboxed subprocess runners."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["Containerization"]
tags: ["seatbelt-sbpl", "clean-env", "tier-routing"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Seatbelt/SandboxProcessRunner+PipeDrain.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Seatbelt/SandboxProcessRunner+ProcessSpawn.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Seatbelt/SandboxProcessRunner.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Seatbelt/SandboxStreamingProcessChannel.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Seatbelt/SandboxTierRouter.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Seatbelt/SeatbeltProfileBuilder.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/Seatbelt/SeatbeltSandboxRuntime.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/SeatbeltAndProcessRunnerTests.swift"
relations:
  - type: "IMPLEMENTS"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
  - type: "USES"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
---
# EngineSandbox — Seatbelt

Deny-default Seatbelt SBPL profile generator, sterile Clean ENV builder, tier router, and streaming/bounded sandboxed subprocess runners.

## 1. Architectural Role
- Generates role-scoped SBPL v1 profiles (read-only for Explorer/Reviewer, workspace-confined read-write for Implementer) while blocking host credential paths.
- Strips parent ProcessInfo.environment, injects scoped MCP secrets/proxy vars, routes commands between Seatbelt (Tier 1) and Micro-VM (Tier 2), and runs bounded or stdio-streaming child processes.

## 2. Hard Invariants & Boundaries
- Direct unsandboxed Process spawning outside this module is forbidden; enforces output byte caps, execution timeouts, and non-blocking pipe I/O.

## 3. State & Data Rules
- Stateless profile/environment builders paired with thread-safe streaming process channels.
