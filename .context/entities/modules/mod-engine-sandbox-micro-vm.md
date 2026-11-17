---
id: "mod:engine-sandbox.micro-vm"
entityType: "Module"
title: "EngineSandbox — Micro VM"
summary: "EngineSandbox — Micro VM module within build unit EngineSandbox (4 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["micro-vm"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMImageStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMInstanceController.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMSandboxBackend.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMStandbyPool.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/MicroVMPoolAndBackendTests.swift"
relations: []
---
# EngineSandbox — Micro VM

EngineSandbox — Micro VM module within build unit EngineSandbox (4 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->
