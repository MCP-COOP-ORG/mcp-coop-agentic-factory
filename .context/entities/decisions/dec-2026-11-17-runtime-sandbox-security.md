---
id: "dec:2026-11-17.runtime-sandbox-security"
entityType: "DecisionLog"
title: "Runtime, Cognitive Engine & Zero-Trust Sandbox Decisions"
summary: "Backend security and execution decisions covering Seatbelt/Micro-VM isolation, path confinement, trust gates, invariant permissions, MCP, hardened browser, and Decisions API."
layer: "Infrastructure"
status: "active"
superseded_by: null
updated_at: "2026-11-30"
tags: ["zero-trust-sandbox", "seatbelt-microvm", "cognitive-runtime", "decisions-api"]
decisions:
  - id: "DEC-2026-11-17-06"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-07"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-08"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-09"
    status: "superseded"
    superseded_by: "DEC-2026-11-25-13"
  - id: "DEC-2026-11-17-10"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-11"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-12"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-25-13"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-30-14"
    status: "active"
    superseded_by: null
relations: []
---

# Runtime, Cognitive Engine & Zero-Trust Sandbox Decisions

Active security, isolation, and runtime orchestration decisions owned by `sys-engine`.

## `DEC-2026-11-17-06`: Hardened Unsandboxed Host + Two-Tier Child Sandboxing (`Seatbelt` & `Micro-VM`)
- **Why:** Host App Sandbox blocks spawning nested `sandbox-exec` child sandboxes and developer toolchains, whereas untrusted polyglot scripts benefit from hardware hypervisor isolation.
- **Decision:** Ship the host with `ENABLE_APP_SANDBOX = NO` + `ENABLE_HARDENED_RUNTIME = YES`, routing native commands through deny-default `Seatbelt` (`Tier 1`, curated Mach XPC allowlist + unconditional `~/.ssh`/`~/.aws` denials) and untrusted workloads through `Virtualization.framework` Linux `Micro-VM` warm standby pool (`Tier 2`, read-only `VirtioFS` + ephemeral `OverlayFS`).

## `DEC-2026-11-17-07`: Zero-Trust Filesystem Confinement, Sterile Worktrees & APFS Shadow Dry-Run (`CVE-2026-48124`)
- **Why:** Coding agents must be prevented from escaping workspace roots via symlinks, tampering with `.git/hooks`/`.agents`/`.env*`, or irreversibly corrupting live checkouts.
- **Decision:** Enforce `realpath` canonicalization in `PathCanonicalizer`, `0o700` `Scratch` roots, shell-free `/usr/bin/git` worktrees, and `Darwin.clonefile` `ShadowWorkspaceDryRunService` (`Inspect Diff / Apply / Discard`).

## `DEC-2026-11-17-08`: Workspace Trust Gate & `SHA-256` Verified Dual-Contour Hooks (`OWASP ASI01/ASI05`)
- **Why:** Auto-parsing `.mcp.json`, `hooks.json`, or `AGENTS.md` inside untrusted repositories creates Indirect Prompt Injection and supply-chain RCE vectors.
- **Decision:** Gate `.local` harness discovery behind explicit `ProjectResourceConfig.isTrusted` user consent and require matching `SHA-256` digests in `AppProfileStore.trustedHookDigests` before running external hook scripts inside `Seatbelt`.

## `DEC-2026-11-17-09`: Four-Tier Invariant Permissions, Stateless `[DEC]` Gate & Anti-SSRF Loopback Proxy
- **Why:** Changing LLM tool schemas per permission mode busts server KV caches, regex command filters are trivially bypassed via subshells, and open network egress risks Local SSRF.
- **Decision:** Keep tool schemas 100% invariant across `Request Review / Default / Auto / Turbo`, combine `O(N)` `ShellCommandRiskAnalyzer` with context-free `[DEC]` `StatelessCommandSafetyClassifier`, and force outbound child traffic through loopback `SandboxEgressProxyService` + post-DNS `PrivateIPRangeGuard`.

## `DEC-2026-11-17-10`: Encapsulated `MCP` Seatbelt Stdio, `OAuth 2.1` Keychain & Progressive Disclosure
- **Why:** Official MCP clients require persistent bidirectional stdio/HTTP transports and credentials without leaking third-party SDK types or flooding LLM context with dozens of tool schemas.
- **Decision:** Isolate `MCP` via `internal import` in `mod-engine-runtime-mcp`, run Stdio servers over `SandboxStreamingProcessChannel` with `MCP Roots` + Keychain secret injection, and cap eager tools (`<= 20`) via `MCPProgressiveDisclosureCompiler`.

## `DEC-2026-11-17-11`: Hardened Ephemeral `[SA-4] Browser` & `Split-Horizon` Network Isolation
- **Why:** Allowing agents with write/shell tools to browse arbitrary pages exposes the OWASP Lethal Trifecta (hidden DOM injection, localhost SSRF, and drive-by downloads).
- **Decision:** Confine browsing to write-disabled `[SA-4] Browser` over `WKWebsiteDataStore.nonPersistent()`, mutually exclusive `Split-Horizon` (`.externalWeb` vs single-port `.localDevPreview`), isolated `WKContentWorld` DOM sanitization, `0o600` download quarantine, `<browser_host_facts>`, and human SSO/CAPTCHA takeover.

## `DEC-2026-11-17-12`: Stateless `Decisions API` (`0` Output Tokens), `5`-Contour KV-Cache & `JSONL` Ledgers
- **Why:** Generative chat calls in `[DEC]` waste output tokens and latency, while multi-agent sessions require prefix-stable KV caching and crash-safe replay without giant inline blobs.
- **Decision:** Power `[DEC]`, command safety, and `Foreman` loop gates via stateless `Decisions API` (`outputTokens == 0`), pin `5m` KV prefixes with `<context_graph_delta>` + `SHA-256` read deduplication, and persist per-agent `events-<role>.jsonl` ledgers with `> 64 KB` blob offloading.

## `DEC-2026-11-25-13`: Three-Mode Invariant Permissions, `.allowForSession` Separation & Cooperative Proxy Cancellation
- **Why:** Legacy `autoApprove` overlapped `Default`, conflating session-only escalation approval with `.allowForProject` silently persisted temporary domains to disk, and uncancelled `NWConnection`/escalation continuations hung stopped turns.
- **Decision:** Consolidate permissions into 3 KV-invariant modes (`Request Review / Default / Turbo`, gating `.turbo` on Micro-VM readiness), strictly separate `.allowForSession` (in-memory session rule + proxy allowlist) from `.allowForProject` (`ProjectResourceConfig` disk persistence) over unified `LocalPermissionTokens.matchesDomainPattern`, and wrap both escalation continuations and `SandboxEgressProxyService` `NWConnection` operations in `withTaskCancellationHandler`.

## `DEC-2026-11-30-14`: Embedded OCI Micro-VM Warm Pool, Local Zero-Secret Reverse-Proxy & Bounded Hardening
- **Why:** Custom `vmlinuz`/rootfs stubs required `.periphery.yml` exemptions, MITM root CAs widen host trust risk, and unbounded caches/pools/event streams degrade long-running multi-session stability.
- **Decision:** Run Tier 2 OCI Micro-VMs in-process via `internal import Containerization` (`WarmMicroVMContainerPool` with 3-minute idle TTL, slot-limited LRU, and 1-click SHA-256 Kata kernel, zero `.periphery.yml` exemptions), substitute Keychain secrets host-side via `ZeroSecretGatewayService` + `OutputDLPScrubber` (zero MITM CA), enforce RAM/LRU quotas across `AgentKernel`, `BranchPromptCacheCoordinator`, `ToolOutputReadCacheStore`, and `MCPSessionPool`, gate loopback MCP HTTP via `LoopbackOnlyGuardURLProtocol`, and split `AgentEventBus` into unbounded control/audit plus bounded `.turnDelta` channels.
