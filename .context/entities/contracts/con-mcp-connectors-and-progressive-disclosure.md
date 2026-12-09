---
id: "con:engine-runtime.mcp-connectors"
entityType: "Contract"
title: "MCP Connectors, Streaming Seatbelt Stdio & Progressive Disclosure Contract"
summary: "Encapsulated MCP 0.12.1 session pooling, Seatbelt stdio pipes, Keychain OAuth 2.1 + PKCE, ToolAnnotations routing, and Eager <=20 / Lazy disclosure."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
tags: ["mcp-connectors", "oauth-pkce", "progressive-disclosure", "mcp-roots"]
relations: []
---

# MCP Connectors, Streaming Seatbelt Stdio & Progressive Disclosure Contract

Encapsulated MCP 0.12.1 session pooling, Seatbelt stdio pipes, Keychain OAuth 2.1 + PKCE, ToolAnnotations routing, and Eager <=20 / Lazy disclosure.

## 1. Scope & Boundary
- Governs live Model Context Protocol (`mcp-swift-sdk 0.12.1`) client pooling across local Seatbelt `Stdio` subprocesses and remote `Streamable HTTP` servers without leaking SDK types outside `EngineRuntime`.

## 2. Contract Guarantees
- **C1 (SDK Encapsulation & Auto-Handshake):** `MCP` is linked strictly via `internal import`; `client.connect(transport:)` performs initialization automatically (never calling deprecated `initialize()`), and `SIGTERM -> SIGKILL` process-group cleanup runs under cancellation shields on disconnect.
- **C2 (Scoped `.mcpStdioServer` Seatbelt & Secret Injection):** Long-lived `Stdio` servers run over non-blocking POSIX pipes under `sandbox-exec` allowing outbound network and active `MCP Roots` file access while denying host credential paths and injecting only per-server Keychain secrets.
- **C3 (Zero Plaintext Secrets & OAuth 2.1 + PKCE):** `mcp_config.json` and `.mcp.json` store only transport metadata and `envKeyNames` placeholders; raw tokens and `OAuth 2.1 (S256)` credentials live exclusively in `MCPKeychainStoring` with actor-coalesced token refresh.
- **C4 (Cognitive `ToolAnnotations` Gate):** In `Graph` mode with active `Execution`, `Thinking` accesses only `readOnlyHint == true` MCP tools/resources while mutating/destructive tools require `delegate_execution` to `Execution`; `Decision` always receives `tools = []`.
- **C5 (Progressive Disclosure `Eager <= 20` vs `Lazy` Bridge):** When active MCP tools total `<= 20`, full schemas register eagerly; above `20`, a compact `<available_mcp_tools>` XML summary is compiled and calls route through the single `call_mcp_tool(server_id, tool_name, arguments_json)` bridge.
- **C6 (Live `MCP Roots`, Quarantined `mcp://` & User Escalation):** Workspace/worktree switches emit `notifications/roots/list_changed`, `resources/read` payloads ingest into `0o600` `SessionArtifactStore`, and `401/403`, URL elicitation, or `destructiveHint` calls trigger `ModalRouter` user escalation.
- **C7 (Tool Poisoning, Rug-Pull Pinning, Trusted Loopback & LRU Pooling):** Tool and parameter descriptions strip control characters and prompt-injection tags with strict length caps (`512` / `256` chars); `MCPSessionPool` SHA-256 hash-pins discovered tool schemas per `(workspaceRootPath, serverID)` against rug-pull mutations, tracks monotonic `connectionEpochsByKey` with handshake/call timeout eviction and stale root/idle-session LRU pruning, and restricts loopback Streamable HTTP endpoints via `LoopbackOnlyGuardURLProtocol` strictly to global or trusted workspaces.
