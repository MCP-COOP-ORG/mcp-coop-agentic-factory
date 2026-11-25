---
id: "con:engine-sandbox.zero-trust-boundary"
entityType: "Contract"
title: "Zero-Trust Filesystem, Two-Tier Process Sandbox & Egress Proxy Contract"
summary: "Canonical path confinement, protected-path guards, Seatbelt Mach lockdown, embedded Apple Containerization Micro-VM, Zero-Secret gateway, DLP, and anti-SSRF proxy."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-25"
tags: ["path-confinement", "seatbelt-sbpl", "micro-vm", "anti-ssrf-proxy"]
relations: []
---

# Zero-Trust Filesystem, Two-Tier Process Sandbox & Egress Proxy Contract

Canonical path confinement, protected-path guards, Seatbelt Mach lockdown, embedded Apple Containerization Micro-VM, Zero-Secret gateway, DLP, and anti-SSRF proxy.

## 1. Scope & Boundary
- Enforces deterministic host, filesystem, subprocess, Git, and outbound network confinement across every agent tool, external hook, and MCP stdio server.

## 2. Contract Guarantees
- **C1 (Realpath Confinement & Protected Subpaths — CVE-2026-48124):** Every candidate path resolves symlinks via `realpath` against `WorkspaceAuthority` (`0o700` `Scratch`, project checkout, or worktree) and blocks writes to `.git/hooks`, `.git/config`, `.agents`, and `.env*`.
- **C2 (Universal Host Credential Denials & Zero-Secret Gateway — OWASP ASI03/ASI05):** Seatbelt profiles unconditionally deny `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.kube`, `~/.config/gcloud`, `~/.npmrc`, `~/.netrc`, and `~/Library/Keychains`; `CleanEnvironmentBuilder` injects only session placeholder tokens while `ZeroSecretGatewayService` (`127.0.0.1:<port>/vault/<service>`) injects Keychain secrets host-side over HTTPS without MITM CA.
- **C3 (Curated Mach-Lookup Allowlist & Anti-DoS Quotas):** Blanket `(allow mach-lookup)` is forbidden (`pasteboard`, `launchservicesd`, `appleevents`, `SecurityServer` denied); `SandboxResourceQuota` enforces CPU/RAM/timeout/output caps with process-group `setpgid` + `SIGTERM -> SIGKILL -pgid` teardown.
- **C4 (AAIF `OpenSandbox` `SandboxRuntimePort` — Seatbelt Tier 1 & Embedded OCI Micro-VM Tier 2):** `SeatbeltSandboxRuntime` handles native macOS toolchains (`swift`, `xcodebuild`, `git`); `KernelAssetManager` + `OCIImageManager` + `AppleContainerSandboxRuntime` run in-process via `internal import Containerization` (`0` external CLI/Docker, 1-click SHA-256 Kata ARM64 `vmlinux` + `vminit` + Wolfi OCI, fail-closed under `.preferMicroVM`, UI locks `.preferMicroVM` and `.turbo` until `.ready` with automatic fail-closed downgrade on removal).
- **C5 (Output DLP Redaction & Append-Only Security Audit):** `OutputDLPScrubber` deterministically masks leaked tokens (`ghp_`, `sk-`, `AKIA`, JWT, PEM) across `stdout`/`stderr`/MCP/DOM to `[REDACTED:<kind>]` before LLM/ledger ingestion; `SecurityAuditLedgerStore` records blocked events to `0o600` JSONL (`<= 10 MB` rotation).
- **C6 (Per-Session Loopback Proxy, `.allowForSession` vs `.allowForProject` Isolation & Concurrent Worktrees):** Child egress narrows to `127.0.0.1:<port>` with per-session `Proxy-Authorization`, unified `LocalPermissionTokens.matchesDomainPattern` wildcard evaluation, cancellation-safe `withTaskCancellationHandler` `NWConnection` I/O, and post-DNS `PrivateIPRangeGuard` anti-SSRF; `.allowForSession` grants ephemeral in-memory session access (`0` disk writes), whereas only `.allowForProject` persists domains to `ProjectResourceConfig`; busy `.directCheckout` projects auto-promote concurrent turns to `.isolatedSnapshot` worktrees.
