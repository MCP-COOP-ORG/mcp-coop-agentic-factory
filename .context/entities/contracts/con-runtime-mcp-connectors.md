---
id: "contract:runtime.mcp-connectors"
entityType: "Contract"
title: "Live MCP Runtime & Connectors"
layer: "Core"
status: "active"
valid_from: "2026-11-08"
updated_at: "2026-11-08"
superseded_by: null
tags: ["mcp-client", "stdio-stream-transport", "oauth2-pkce", "tool-annotations", "progressive-disclosure", "mcp-roots", "connectors-catalog"]
source_files:
  - "agentic-factory/Domain/Contracts/MCPRuntimeContracts.swift"
  - "agentic-factory/Domain/Models/Runtime/MCP/MCPConnectorDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/HarnessDomainModels.swift"
  - "agentic-factory/Domain/Models/AgentArtifactModels.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Sandbox/Execution/SandboxStreamingProcessChannel.swift"
  - "agentic-factory/Core/Sandbox/Execution/SeatbeltProfileBuilder.swift"
  - "agentic-factory/Core/Sandbox/Execution/CleanEnvironmentBuilder.swift"
  - "agentic-factory/Core/Persistence/ModelStore/MacOSKeychainService.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessMCPParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessMCPConfigParser.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessMCPConfigWriter.swift"
  - "agentic-factory/Core/Runtime/MCP/MCPSandboxStdioTransport.swift"
  - "agentic-factory/Core/Runtime/MCP/MCPKeychainTokenStorage.swift"
  - "agentic-factory/Core/Runtime/MCP/MCPSessionPool.swift"
  - "agentic-factory/Core/Runtime/MCP/Catalog/MCPConnectorPresetCatalog.swift"
  - "agentic-factory/Core/Runtime/MCP/Adapters/MCPToolSchemaAdapter.swift"
  - "agentic-factory/Core/Runtime/MCP/Adapters/MCPProgressiveDisclosureCompiler.swift"
  - "agentic-factory/Core/Runtime/MCP/Adapters/MCPResourceAttachmentService.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/MCPToolCallExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/AgentToolDispatcher.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/AgentCognitiveGraphRunner.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+MCPConnectors.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+ExecutionEngine.swift"
  - "agentic-factory/SystemHarness/Topology/SystemHarnessPromptCompiler.swift"
  - "agentic-factory/Features/Settings/Views/ConnectorsSettingsView.swift"
  - "agentic-factory/Features/Settings/Components/ConnectorsSettingsFormComponents.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceMCPServerPopoverView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceMCPEscalationBannerView.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+MCPConnectors.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptConnectorsResourcePickerSheet.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "DEPENDS_ON"
    target: "contract:runtime.harness-discovery"
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "DEPENDS_ON"
    target: "contract:runtime.cognitive-state-graph"
  - type: "DEPENDS_ON"
    target: "contract:inspector.artifacts-context"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Live MCP Runtime, Sandbox Transport & Connectors Ecosystem (`contract:runtime.mcp-connectors`)

> Specifies the official Apple / Anthropic `modelcontextprotocol/swift-sdk` client integration, bidirectional streaming `Seatbelt` transport (`MCPServerSandboxPolicy`), `Keychain` & `OAuth 2.1 + PKCE` secret management, `ToolAnnotations` cognitive graph routing (`[THK] ⇄ [DEC] → [EXC]`), `Progressive Disclosure` (`Eager <= 20` vs `Lazy`), `MCP Roots` synchronization, and the 3-surface `Connectors` UX.

## 1. Scope & Architectural Invariants
- **Official Protocol Engine (`modelcontextprotocol/swift-sdk` `0.12.1` — Zero Deprecated APIs):**
  - Uses `mcp-swift-sdk @ 0.12.1` (MCP Specification `2025-11-25`).
  - **Handshake:** `try await client.connect(transport:)` automatically performs `Initialize` and sends `InitializedNotification`; NEVER call the deprecated `client.initialize()` method.
  - **Stdio Composition (`100% DRY`):** `MCPSandboxStdioTransport` spawns the child process under `/usr/bin/sandbox-exec` via `SandboxStreamingProcessChannel` and delegates `O_NONBLOCK` I/O and newline JSON-RPC framing directly to `MCP.StdioTransport(input: FileDescriptor, output: FileDescriptor)`, adding deterministic child process termination on `disconnect()`.
  - **OAuth 2.1 & HTTP Composition (`100% DRY`):** Uses `swift-sdk 0.12.1`'s built-in `MCP.OAuthAuthorizer` (`HTTPClientAuthorizer`), `MCP.OAuthConfiguration`, and `MCP.HTTPClientTransport(endpoint:authorizer:requestModifier:)`, backed by `MCPKeychainTokenStorage: MCP.TokenStorage` persisting `MCP.OAuthAccessToken` inside `MacOSKeychainService`.
  - **Roots & Elicitation:** Uses `Client.Capabilities(elicitation: .init(form: .init(), url: .init()), roots: .init(listChanged: true))`, `client.withRootsHandler`, `client.notifyRootsChanged()`, and `client.withElicitationHandler`.
  - **Non-Deprecated Content Matching:** Matches `Tool.Content` using `0.12.1` cases `.text(text:annotations:_meta:)`, `.image(data:mimeType:annotations:_meta:)`, `.audio(data:mimeType:annotations:_meta:)`, `.resource(resource:annotations:_meta:)`, and `.resourceLink(...)`.
- **Bidirectional Streaming Sandbox (`MCPServerSandboxPolicy`):** Local `Stdio` MCP servers execute as long-lived child processes under `/usr/bin/sandbox-exec` via `SandboxStreamingProcessChannel` (`stdin` write pipe, `stdout` read pipe bridged to `System.FileDescriptor`, and bounded `stderr` ring buffer). Unlike one-shot bash commands, `.mcpStdioServer(allowedRoots:)` permits `(allow network-outbound)` and scoped read/write within active `MCP Roots` while preserving strict denials on `~/.ssh`, `~/.aws`, and protected workspace paths (`.git/hooks`, `.git/config`, `.agents`, `.env*`).
- **Zero Plaintext Secrets on Disk:** API tokens, `env` secrets, and `OAuth 2.1` tokens (`MCP.OAuthAccessToken`) are stored exclusively in `MacOSKeychainService` (`MCPKeychainStoring` with `InMemoryKeychainStore` fallback in isolated test runs). Config files (`mcp_config.json`, `.mcp.json`) persist only server transport metadata and expected secret key names (`envKeyNames`).
- **Strict SRP & Zero God-Files:** Every runtime, sandbox, and UI file MUST hold a single responsibility and stay within `<= 220` lines.

## 2. Acceptance Criteria (`SDD AC-1 .. AC-12`)
- **`AC-1` (Official `modelcontextprotocol/swift-sdk` Integration & Session Pool):** `MCPSessionPool` manages live `MCP.Client` connections per bound server (`Stdio` & `Streamable HTTP`), performing lazy handshake (`initialize`), caching discovered tools/resources/prompts, handling `notifications/tools/list_changed`, and publishing real-time `MCPServerRuntimeStatus` updates.
- **`AC-2` (Bidirectional Streaming Sandbox Transport):** `SandboxStreamingProcessChannel` and `MCPSandboxStdioTransport` provide a non-blocking `MCP.Transport` implementation over POSIX pipes under `sandbox-exec`, ensuring deterministic `SIGTERM -> SIGKILL` process group cleanup inside `withTaskCancellationShield` on session close or app termination.
- **`AC-3` (Scoped Seatbelt & Environment Policy for `Stdio` Servers):** `SeatbeltProfileBuilder` supports `.mcpStdioServer(allowedRoots:)` (allowing outbound network and root-scoped file access while blocking host credential directories and protected repo paths), and `CleanEnvironmentBuilder` injects only explicitly configured `scopedServerSecrets` for that specific server.
- **`AC-4` (`Keychain` Secret Vault & `OAuth 2.1 + PKCE` Flow):** `MacOSKeychainService` implements `MCPKeychainStoring` (`100% DRY` shared secret engine), and `MCPOAuthCoordinator` implements `OAuth 2.1` with `PKCE (S256)` (`ASWebAuthenticationSession` / loopback callback, token exchange, and actor-coalesced token refresh).
- **`AC-5` (Cognitive State-Graph `[THK] ⇄ [DEC] → [EXC]` Routing via `ToolAnnotations`):**
  - `[THK]` (Thinking) receives direct access to read-only MCP tools (`readOnlyHint == true`) and MCP resources; mutating/destructive MCP tools (`readOnlyHint == false` or `destructiveHint == true`) are blocked in `[THK]` when `[EXC]` is active and must be delegated via `delegate_execution`.
  - `[DEC]` (Decision) remains a 100% isolated tool-free arbitrator (`tools = []`).
  - `[EXC]` (Execution) receives full access to all bound MCP tools.
- **`AC-6` (`Progressive Disclosure` — `Eager <= 20` vs `Lazy` Bridge):** `MCPProgressiveDisclosureCompiler` injects full `AgentToolDefinition` schemas (`Eager`) when an agent's active MCP tools total `<= 20` (`SandboxTokens.mcpEagerToolsLimit`). When exceeding `20`, it compiles a compact `<available_mcp_tools>` XML summary into the system prompt and exposes the unified `call_mcp_tool(server_id, tool_name, arguments_json)` bridge tool (`Lazy`).
- **`AC-7` (Automatic `MCP Roots` Synchronization):** `MCPRootsSynchronizer` exposes the active session root (`projectFolder`, `Scratch`, or subagent `git worktree` / APFS snapshot) in `roots/list` and emits `notifications/roots/list_changed` whenever the workspace root or checkout branch/worktree changes.
- **`AC-8` (Hook Pipeline & Telemetry Integration):** Every MCP tool call (`mcp__<server>__<tool>` or `call_mcp_tool`) routes through `HookPipelineDispatcher` (`PreToolUse` / `PostToolUse`), records an interactive step row in `AgentOutput`, and emits structured telemetry to `Inspector -> Logs`.
- **`AC-9` (Controlled User Escalation):** When an MCP server requires authentication (`401/403` or missing Keychain secret), requests `URL Elicitation`, or invokes a tool marked `destructiveHint == true`, the runtime emits an `MCPUserEscalationRequest` rendered in `WorkspaceMCPEscalationBannerView` (`Allow Once`, `Sign In`, `Deny`) without hanging or crashing the agent turn.
- **`AC-10` (`Settings -> Connectors` Catalog & Custom Server Management):** `SettingsModalView` includes a `Connectors` section (`SettingsSection.connectors`) featuring a preset catalog of popular connectors (`MCPConnectorPresetCatalog`), a connected servers table with live status / `Health Check` / `Keychain` secret configuration / OAuth sign-in, and a custom `Stdio` / `Streamable HTTP` server creation form (`Global` vs `Project` scope via `HarnessMCPConfigWriter`).
- **`AC-11` (Live `Harness / Pipeline -> MCP` Tile Status & Quick Auth Popover):** MCP tiles in `Workspace` display real-time status badges (`Connected`, `Auth Required`, `Connecting`, `Error`) and discovered counts (`Tools (N)`, `Resources (N)`), and open `WorkspaceMCPServerPopoverView` for 1-click secret entry, OAuth sign-in, health check, or navigation to `Settings -> Connectors`.
- **`AC-12` (`+ Add Context -> Connectors` Resource Quarantine Attachment):** `PromptAddContextMenuButton` includes `.connectors` (`PromptContextAttachmentMode.connectors`), opening `PromptConnectorsResourcePickerSheet` to browse and read MCP resources (`resources/read`) via `MCPResourceAttachmentService` directly into `SessionArtifactStore` as standard `AgentArtifactItem` chips.

## 3. Key Protocols, Domain Types & Target File Topology
- **Domain Layer (`agentic-factory/Domain/`):**
  - `Domain/Models/Runtime/MCP/MCPConnectorDomainModels.swift` — `MCPServerRuntimeStatus`, `MCPToolAnnotationHints`, `MCPDiscoveredToolDescriptor`, `MCPDiscoveredResourceDescriptor`, `MCPConnectorPresetDescriptor`, `MCPUserEscalationRequest`, `MCPCustomServerDraft`.
  - `Domain/Contracts/MCPRuntimeContracts.swift` — `MCPSessionPooling`, `MCPKeychainStoring`, `MCPConnectorConfigWriting`, `MCPResourceAttaching`.
- **Sandbox & Persistence Layer (`agentic-factory/Core/Sandbox/` & `Core/Persistence/`):**
  - `Core/Sandbox/Execution/SandboxStreamingProcessChannel.swift` — Bidirectional POSIX pipe channel under `sandbox-exec`.
  - `Core/Sandbox/Execution/SeatbeltProfileBuilder.swift` — `SandboxExecutionPolicyKind.mcpStdioServer(allowedRoots:)`.
  - `Core/Sandbox/Execution/CleanEnvironmentBuilder.swift` — Scoped secret injection for MCP servers.
  - `Core/Persistence/ModelStore/MacOSKeychainService.swift` — Unified `MCPKeychainStoring` + `LLMKeychainStoring` engine.
- **MCP Runtime Layer (`agentic-factory/Core/Runtime/MCP/` & `Core/Runtime/Tools/`):**
  - `Core/Runtime/MCP/MCPSandboxStdioTransport.swift` — `MCP.Transport` actor wrapping `SandboxStreamingProcessChannel` + `MCP.StdioTransport(input:output:)`.
  - `Core/Runtime/MCP/MCPKeychainTokenStorage.swift` — `MCP.TokenStorage` implementation persisting `MCP.OAuthAccessToken` in `MCPKeychainStoring` + factory for `MCP.OAuthAuthorizer` and `MCP.HTTPClientTransport`.
  - `Core/Runtime/MCP/MCPSessionPool.swift` — Actor managing live `MCP.Client` (`0.12.1`) connections, `withRootsHandler`, `notifyRootsChanged()`, `withElicitationHandler`, and tool/resource caches.
  - `Core/Runtime/MCP/Catalog/MCPConnectorPresetCatalog.swift` — Curated connector presets (`GitHub`, `Linear`, `Slack`, `Postgres`, `Sentry`, `Google Drive`, `Filesystem`).
  - `Core/Runtime/Harness/Parsers/HarnessMCPConfigWriter.swift` — Safe JSON writer for `mcp_config.json` and `.mcp.json`.
  - `Core/Runtime/MCP/Adapters/MCPToolSchemaAdapter.swift` — Converts `MCP.Tool` schemas and `ToolAnnotations` to `AgentToolDefinition`.
  - `Core/Runtime/MCP/Adapters/MCPProgressiveDisclosureCompiler.swift` — Hybrid `Eager <= 20` vs `Lazy` (`<available_mcp_tools>`) compiler.
  - `Core/Runtime/MCP/Adapters/MCPResourceAttachmentService.swift` — Quarantines MCP `resources/read` payloads into `SessionArtifactStore`.
  - `Core/Runtime/Tools/Executors/MCPToolCallExecutor.swift` — Executes direct `mcp__<server>__<tool>` and lazy `call_mcp_tool` invocations with `[THK]` read-only gate enforcement.
- **Features Layer (`agentic-factory/Features/`):**
  - `Features/Settings/Views/ConnectorsSettingsView.swift` & `Features/Settings/Components/ConnectorsSettingsFormComponents.swift`
  - `Features/Workspace/Components/WorkspaceMCPServerPopoverView.swift` & `Features/Workspace/Components/WorkspaceMCPEscalationBannerView.swift`
  - `Features/PromptComposer/Components/PromptConnectorsResourcePickerSheet.swift`

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-system-harness]], [[mod-feature-detail-settings]], [[mod-feature-workspace]], [[mod-feature-prompt-composer]], [[mod-tests-suite]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
