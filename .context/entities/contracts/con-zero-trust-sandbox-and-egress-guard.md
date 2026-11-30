---
id: "con:engine-sandbox.zero-trust-boundary"
entityType: "Contract"
title: "Zero-Trust Filesystem, Two-Tier Process Sandbox & Egress Proxy Contract"
summary: "Canonical path confinement, protected-path guards, Seatbelt Mach lockdown, embedded Apple Containerization Micro-VM, Zero-Secret gateway, DLP, and anti-SSRF proxy."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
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
- **C3 (Curated Mach-Lookup Allowlist, Scoped `process-info*` & Anti-DoS Quotas):** Blanket `(allow mach-lookup)` is forbidden (`pasteboard`, `launchservicesd`, `appleevents`, `SecurityServer` denied), `(allow process-info*)` is narrowed to `(target same-sandbox)`, workspace secret files (`.env*`, `*.key`, `*.pem`, SSH private keys) deny child reads while keeping `.git/config` readable; `SandboxResourceQuota` enforces CPU (`2` vCPU, `1..8`), RAM (`1024 MB`, `256..8192`), timeout (`120s`, `10..600s`), output (`512 KB`, `64 KB..4 MB`), and concurrency (`2`, `1..4`) caps with `SIGTERM -> 500ms -> SIGKILL -pgid` and shielded Tier 2 teardown.
- **C4 (AAIF `OpenSandbox` `SandboxRuntimePort` — Seatbelt Tier 1 & Warm Embedded OCI Micro-VM Tier 2):** `SeatbeltSandboxRuntime` handles native macOS toolchains (`swift`, `xcodebuild`, `git`); `KernelAssetManager` + `OCIImageManager` + `WarmMicroVMContainerPool` + `AppleContainerSandboxRuntime` run in-process via `internal import Containerization` (`0` external CLI/Docker, 1-click SHA-256 Kata ARM64 `vmlinux` + `vminit` + Wolfi OCI, per-chat single-flight warm pool with 3m idle TTL and LRU slot cap, fail-closed under `.preferMicroVM`, UI locks `.preferMicroVM` and `.turbo` until `.ready` with automatic downgrade on removal).
- **C5 (Output DLP Redaction, `0o600` Atomic Integrity & Bounded Audits):** `OutputDLPScrubber` deterministically replaces leaked tokens (`ghp_`/`ghu_`/`ghs_`/`ghr_`, `sk-`, "AKIA"/"ASIA", "AIza", `glpat-`, `npm_`, `pypi-`, `xoxp-`/`xoxa-`), JWT, complete or truncated PEM/PGP private blocks, URL credentials (`://user:pass@`), and session secrets with `[REDACTED:<kind>]` across stdout/stderr/MCP/DOM before LLM/ledger ingestion; `SessionBlobStore` enforces `^[0-9a-f]{64}$` digest paths, atomic writes re-apply `0o600` permissions, and rotated `<= 10 MB` security/telemetry ledgers plus orphan shadow directories are retention-bounded.
- **C6 (Per-Session Loopback Proxy, Transition CIDR Blocking & Worktrees):** Child egress narrows to `127.0.0.1:<port>` with per-session `Proxy-Authorization`, bounded connect/idle timeouts, `withTaskCancellationHandler` `NWConnection` I/O, and `@concurrent` `PrivateIPRangeGuard` blocking IPv4/IPv6 private and transition CIDRs (`NAT64`, `::/96`, `6to4`, `Teredo`, `192.0.0.0/24`, `198.18.0.0/15`, `240.0.0.0/4`); `.allowForSession` grants ephemeral session access (`0` disk writes), whereas only `.allowForProject` persists to `ProjectResourceConfig`.
