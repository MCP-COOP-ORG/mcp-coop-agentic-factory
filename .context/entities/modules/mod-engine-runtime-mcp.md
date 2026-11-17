---
id: "mod:engine-runtime.mcp"
entityType: "Module"
title: "EngineRuntime — MCP"
summary: "EngineRuntime — MCP module within build unit EngineRuntime (7 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["mcp"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPConnectorPresetCatalog.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPKeychainTokenStorage.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPProgressiveDisclosureCompiler.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPResourceAttachmentService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPSandboxStdioTransport.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPSessionPool.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPToolSchemaAdapter.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/MCPSchemaAndSessionPoolTests.swift"
relations:
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
---
# EngineRuntime — MCP

EngineRuntime — MCP module within build unit EngineRuntime (7 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->
