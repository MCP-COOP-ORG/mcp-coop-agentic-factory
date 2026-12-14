---
id: "mod:engine-runtime.mcp"
entityType: "Module"
title: "EngineRuntime — MCP"
summary: "Encapsulated MCP client subsystem providing Seatbelt Stdio and OAuth 2.1 HTTP transports, session pooling, progressive tool disclosure, and resource quarantine."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
unit: "EngineRuntime"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["MCP"]
tags: ["mcp-client", "progressive-disclosure", "oauth-keychain"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPConnectorPresetCatalog.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPKeychainTokenStorage.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPProgressiveDisclosureCompiler.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPResourceAttachmentService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPSandboxStdioTransport.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPSessionPool+Connection.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPSessionPool+Hardening.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPSessionPool+StreamableHTTP.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPSessionPool.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPToolSchemaAdapter.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/MCPSchemaAndSessionPoolTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/MCPSessionPoolHardeningTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineRuntimeTests/MCPSettingsSeparationAndOverrideTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
---
# EngineRuntime — MCP

Encapsulated MCP client subsystem providing Seatbelt Stdio and OAuth 2.1 HTTP transports, session pooling, progressive tool disclosure, and resource quarantine.

## 1. Architectural Role
- Manages pooled MCP client sessions over Seatbelt-confined Stdio subprocesses and Streamable HTTP with Keychain-backed OAuth 2.1 tokens.
- Compiles Progressive Disclosure tool sets (capping eager tools and isolating cognitive Thinking/Decision nodes) and quarantines fetched mcp:// resources.

## 2. Hard Invariants & Boundaries
- Enforces strict internal import MCP; zero third-party SDK types may cross package boundaries.
- Fails closed on missing URL elicitation handlers, requires HTTPS with post-DNS `PrivateIPRangeGuard` + domain policy checks for Streamable HTTP, and launches Stdio children solely through Seatbelt channels with clean environments.

## 3. State & Data Rules
- Maintains actor-isolated single-flight MCP session handles keyed by `(workspaceRootPath, serverID)` in `MCPSessionPool` with timeout session eviction, stale root/workspace LRU pruning, SHA-256 tool schema pinning against mid-session rug-pull mutations, and sanitized/bounded tool descriptions. Persists OAuth credentials solely via `MCPKeychainStoring`.
