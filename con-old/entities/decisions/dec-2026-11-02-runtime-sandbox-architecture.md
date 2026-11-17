---
id: "decision:2026-11-02.runtime-sandbox-architecture"
entityType: "DecisionLog"
title: "Runtime & Sandbox Architecture"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-12"
superseded_by: null
tags: ["agent-kernel", "seatbelt", "mach-lookup-allowlist", "host-credential-denial", "workspace-trust", "worktree-isolation", "hook-sha256", "jsonl-event-store", "cve-2026-48124", "mcp-stdio-sandbox"]
source_files: []
relations:
  - type: "EXPOSES"
    target: "contract:runtime.sandbox"
  - type: "EXPOSES"
    target: "contract:runtime.mcp-connectors"
  - type: "EXPOSES"
    target: "contract:runtime.local-permissions"
  - type: "EXPOSES"
    target: "contract:runtime.microvm-shadow"
  - type: "EXPOSES"
    target: "contract:runtime.hardened-browser"
  - type: "EXPOSES"
    target: "contract:runtime.decisions-api"
---

# Decision Log: Runtime & Sandbox Architecture (`decision:2026-11-02.runtime-sandbox-architecture`)

> Architectural decisions governing the actor-isolated offline runtime kernel, two-tier process sandboxing, zero-trust filesystem boundaries, SHA-256 hook verification, and append-only JSONL event sourcing.

## 1. Active Decisions (`status: active`)

### `DEC-2026-11-02-01`: Host Hardened Runtime & Child Process Sandboxing
- **Context:** Nested macOS App Sandbox entitlements block an IDE from spawning `sandbox-exec` child sandboxes and developer toolchains.
- **Decision:** Distribute the host app with `ENABLE_APP_SANDBOX = NO` and `ENABLE_HARDENED_RUNTIME = YES`, isolating all agent tool and hook child processes via `Seatbelt` (`sandbox-exec`) in [[mod-core-sandbox]].

### `DEC-2026-11-02-02`: Two-Tier Pluggable Process Sandbox (`Seatbelt` + `Micro-VM`)
- **Context:** Agent command execution requires strict deny-by-default filesystem and network isolation with sterile environment variables.
- **Decision:** Implement `SeatbeltProfileBuilder`, `CleanEnvironmentBuilder`, and `SandboxProcessRunner` alongside `MicroVMSandboxBackend` under [[con-runtime-sandbox]].

### `DEC-2026-11-02-03`: Zero-Trust Filesystem Boundary & Worktree Isolation (`CVE-2026-48124`)
- **Context:** Autonomous coding agents must be prevented from escaping the project root or tampering with `.git/hooks`, `.git/config`, `.agents`, or `.env*`.
- **Decision:** Enforce symlink-resolved path validation in `PathCanonicalizer`, provision `0o700` `Scratch` directories in `~/.mcp-coop/sandbox/scratch/`, and isolate parallel work via `git worktree` / APFS Copy-on-Write snapshots (`WorkspaceSnapshotService`).

### `DEC-2026-11-02-04`: Dual-Contour Hook Pipeline with `SHA-256` Gate
- **Context:** External lifecycle hooks found in repositories pose a supply-chain execution risk if run without explicit user trust.
- **Decision:** Execute built-in hooks natively in [[mod-core-runtime]] (`BuiltInSessionStartHook`) and require a matching `SHA-256` digest in `AppProfileStore.trustedHookDigests` before running external scripts inside `SandboxProcessRunner`.

### `DEC-2026-11-02-05`: Per-Agent Append-Only `JSONL` Event Sourcing & Blob Offloading
- **Context:** Multi-agent sessions require crash-safe conversation, tool, log, and diff replay without bloating event streams with large payloads.
- **Decision:** Persist each agent's timeline in `events-<agentCode>.jsonl` (`JSONLSessionEventStore`), offload payloads `> 64 KB` to `blobs/<sha256>.blob` (`SessionBlobStore`), and broadcast updates through `AgentEventBus` ([[mod-core-sandbox]], [[mod-core-runtime]]).

### `DEC-2026-11-08-06`: Scoped MCP Server Seatbelt Policy & Official `swift-sdk` Streaming Transport
- **Context:** Official `modelcontextprotocol/swift-sdk` clients require long-lived bidirectional `stdin/stdout` streams and outbound network connectivity for API-backed connectors, whereas one-shot bash commands in `SandboxProcessRunner` enforce `(deny network*)` and strip all secret keys in `CleanEnvironmentBuilder`.
- **Decision:** Introduce `SandboxStreamingProcessChannel` and `.mcpStdioServer(allowedRoots:)` in `SeatbeltProfileBuilder` + `CleanEnvironmentBuilder` under [[con-runtime-mcp-connectors]], allowing outbound network, `MCP Roots`-scoped file access, and Keychain-backed per-server secret injection while maintaining hard denials on `~/.ssh`, `~/.aws`, `.git/hooks`, `.git/config`, `.agents`, and `.env*`.

### `DEC-2026-11-11-07`: Hardened Seatbelt Mach Allowlist, Universal Credential Denials & Workspace Trust Gate (`OWASP ASI01` / `ASI05`)
- **Context:** Blanket `(allow mach-lookup)` in `SeatbeltProfileBuilder` allowed sandboxed child processes to reach host XPC services (`com.apple.pasteboard.1` via `pbpaste`, `com.apple.coreservices.launchservicesd` via `open`, AppleEvents, and SecurityServer), host credential subpath denials were previously applied only to `.mcpStdioServer`, and opening an untrusted third-party repository immediately parsed local `.mcp.json`, `hooks.json`, and `AGENTS.md`/`SKILL.md` (Indirect Prompt Injection & supply-chain vector).
- **Decision:** Replace global `(allow mach-lookup)` with a curated `global-name` allowlist + explicit high-risk XPC service denials in `SeatbeltProfileBuilder` (`AC-11`), enforce `ProtectedPathPolicy.hostCredentialHomeSubpaths` read/write denials unconditionally across both `.standardCommand` and `.mcpStdioServer` (`AC-12`), and gate `.local` harness discovery in `WorkspaceHarnessScanner` behind explicit `ProjectResourceConfig.isTrusted` user consent surfaced via `WorkspaceTrustBannerView` ([[mod-feature-workspace]]) and `Settings -> Projects` ([[mod-feature-detail-settings]]) under [[con-runtime-sandbox]] (`AC-13`).

### `DEC-2026-11-11-08`: Four-Tier Local Permissions, Context-Free `[DEC]` Command Gate & Loopback Domain Proxy (`OWASP ASI01` / `ASI02` / `ASI05`)
- **Context:** Coarse binary network rules cannot prevent data exfiltration or Local SSRF/DNS Rebinding from network-enabled tools, while naive regex command allowlists are trivially bypassed via shell subshells/pipes and full-context LLM judges are vulnerable to Indirect Prompt Injection and break KV-cache prefixes if tools change per mode.
- **Decision:** Introduce `AgentLocalPermissionMode` (`Request Review`, `Default`, `Auto`, `Turbo`), deterministic `ShellCommandRiskAnalyzer` + context-free `.decision` (`[DEC]`) `StatelessCommandSafetyClassifier`, and loopback `SandboxEgressProxyService` (`127.0.0.1:<port>` + `PrivateIPRangeGuard` + domain allowlist escalation) under [[con-runtime-local-permissions]], narrowing Seatbelt network rules to the local proxy port while keeping LLM tool schemas 100% invariant.

### `DEC-2026-11-11-09`: Hybrid `Virtualization.framework` Micro-VM Pool & APFS CoW Shadow Dry-Run (`OWASP ASI05`)
- **Context:** Untrusted polyglot scripts (`python`, `node`/`npx`, shell pipelines) benefit from hardware hypervisor isolation (`Tier 2`), whereas native Apple builds (`swift`, `xcodebuild`) require host macOS SDKs (`Tier 1`); meanwhile, risky mutating commands in either tier need reversible dry-run inspection before touching the live repository.
- **Decision:** Implement on-demand `SHA-256`-verified Linux Micro-VM image provisioning (`MicroVMImageStore`), read-only `VirtioFS` + `VirtioSocket` execution with a single-instance warm `MicroVMStandbyPool`, `SandboxTierRouter`, and `Darwin.clonefile`-backed `ShadowWorkspaceDryRunService` (`Inspect Diff` / `Apply` / `Discard`) under [[con-runtime-microvm-shadow]].

### `DEC-2026-11-12-10`: Hardened Ephemeral `WKWebView`, `Split-Horizon` Isolation & Declarative `[SA-4] Browser` (`OWASP ASI01` / `ASI02`)
- **Context:** Allowing coding agents with filesystem write or shell execution tools to browse arbitrary web pages exposes the host to the OWASP "Lethal Trifecta" (Indirect Prompt Injection via hidden DOM text, Local SSRF / DNS Rebinding against `localhost` services, drive-by downloads, and credential leakage).
- **Decision:** Isolate web browsing inside declarative squad subagent `[SA-4] Browser` (`filesystemWriteAllowed = false`, `mcpAccessPolicy = "none"`) backed by `WKWebsiteDataStore.nonPersistent()`, mutually exclusive `Split-Horizon` routing (`.externalWeb` via `SandboxEgressProxyService` + `WKContentRuleList` loopback block vs single-port `.localDevPreview(port:)`), isolated `WKContentWorld` DOM sanitization, `SessionArtifactStore` `0o600` download/screenshot quarantine, host-verified `<browser_host_facts>`, and interactive human takeover on SSO/payment/CAPTCHA gates under [[con-runtime-hardened-browser]].

### `DEC-2026-11-12-11`: Stateless System One `Decisions API` Engine, `[DEC]` Slot Isolation & Unified Runtime Gates
- **Context:** Generative SSE chat calls in `[DEC]` (`RESOLVED:` prose and multi-turn `.decision` history) added output-token cost, latency, and an extra `[THK]` round-trip when mandated on every turn, while auto-substituting a generative `Default` chat model into `[DEC]` is incompatible with non-generative `/decisions` endpoints (`gemini-decision-1`, `typesafe/jev-*`).
- **Decision:** Migrate `[DEC]` exclusively to stateless `Decisions API` calls (`0` output tokens, Google `/v1beta/decisions` + OpenRouter `/api/alpha/decisions`) via a unified `DecisionsChainExecutor` under [[con-runtime-decisions-api]], isolate `.decision` catalog auto-binding to `.decision`-tagged models only, make `consult_decision` an optional pattern-driven tool in both `Loop` and `Graph` with `Short-Circuit` user escalation, and power `StatelessCommandSafetyClassifier` + `CognitiveLoopForemanEvaluator` on the same engine.
