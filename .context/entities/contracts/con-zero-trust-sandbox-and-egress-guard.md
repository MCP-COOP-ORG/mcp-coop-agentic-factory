---
id: "con:engine-sandbox.zero-trust-boundary"
entityType: "Contract"
title: "Zero-Trust Filesystem, Two-Tier Process Sandbox & Egress Proxy Contract"
summary: "Canonical path confinement, protected-path guards, Seatbelt Mach lockdown, Linux Micro-VM warm pool, sterile Git, and anti-SSRF loopback proxy."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
tags: ["path-confinement", "seatbelt-sbpl", "micro-vm", "anti-ssrf-proxy"]
relations: []
---

# Zero-Trust Filesystem, Two-Tier Process Sandbox & Egress Proxy Contract

Canonical path confinement, protected-path guards, Seatbelt Mach lockdown, Linux Micro-VM warm pool, sterile Git, and anti-SSRF loopback proxy.

## 1. Scope & Boundary
- Enforces deterministic host, filesystem, subprocess, Git, and outbound network confinement across every agent tool, external hook, and MCP stdio server.

## 2. Contract Guarantees
- **C1 (Realpath Confinement & Protected Subpaths — CVE-2026-48124):** Every candidate path resolves symlinks via `realpath` against `WorkspaceAuthority` (`0o700` `Scratch`, project checkout, or worktree) and blocks writes to `.git/hooks`, `.git/config`, `.agents`, and `.env*`.
- **C2 (Universal Host Credential Denials — OWASP ASI05):** Both `.standardCommand` and `.mcpStdioServer` Seatbelt profiles unconditionally deny read/write access to `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.kube`, `~/.config/gcloud`, `~/.npmrc`, `~/.netrc`, and `~/Library/Keychains`, paired with a sterile `CleanEnvironmentBuilder` stripping host tokens.
- **C3 (Curated Mach-Lookup Allowlist):** Blanket `(allow mach-lookup)` is forbidden; Seatbelt permits only essential toolchain services while explicitly denying `com.apple.pasteboard.1`, `launchservicesd` (`open`), `appleevents`, and `SecurityServer`.
- **C4 (Hybrid Seatbelt Tier 1 & Fail-Closed Micro-VM Tier 2):** Native build tools (`swift`, `xcodebuild`, `git`) route to `Seatbelt`; untrusted polyglot scripts route to `Virtualization.framework` Linux `Micro-VM` (`0 MB` bundled overhead, `SHA-256` on-demand image in `~/.mcp-coop/sandbox/vm/`, read-only `VirtioFS` + ephemeral `0o700` `OverlayFS`, `1` warm standby VM, fail-closed under `.preferMicroVM`).
- **C5 (Sterile Git & ACI Smart Subpath Fallback):** `/usr/bin/git` runs shell-free with `--no-optional-locks`, `GIT_CONFIG_NOSYSTEM=1`, and batch SSH; file tools auto-resolve omitted single top-level directory prefixes and return actionable directory hints on misses.
- **C6 (Authenticated Loopback Proxy & Post-DNS Anti-SSRF):** Child egress narrows to `127.0.0.1:<port>` with per-session `Proxy-Authorization`, resolving DNS on the host to block loopback, `RFC1918`, `CGNAT`, link-local/metadata (`169.254.0.0/16`), and IPv6 ULA/link-local ranges while escalating unknown domains (`Allow Once` / `Always Allow for Project`).
