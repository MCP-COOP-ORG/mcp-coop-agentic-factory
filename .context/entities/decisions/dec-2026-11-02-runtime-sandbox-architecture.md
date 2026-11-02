---
id: "decision:2026-11-02.runtime-sandbox-architecture"
entityType: "DecisionLog"
title: "Offline Agent Runtime Kernel, Seatbelt/Micro-VM Sandbox, Trust Handoff Protection & Per-Agent JSONL Persistence"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-02"
superseded_by: null
tags: ["macos", "swift", "architecture", "runtime", "sandbox", "seatbelt", "hooks", "jsonl", "sdd"]
source_files:
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Sandbox/Execution/SeatbeltProfileBuilder.swift"
  - "agentic-factory/Core/Persistence/SessionStore/JSONLSessionEventStore.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
relations:
  - type: "EXPOSES"
    target: "contract:runtime.sandbox"
---

# Decision Log: `Runtime & Sandbox Architecture` (`decision:2026-11-02.runtime-sandbox-architecture`)

## Summary of Approved Architectural Decisions (`AC-1 .. AC-10`)
1. **Distribution & Entitlements (`ENABLE_APP_SANDBOX = NO` + `ENABLE_HARDENED_RUNTIME = YES`)**: Adopted the Developer ID + Notarization + Hardened Runtime model for the host IDE app so it can spawn and sandbox child tools/hooks via `sandbox-exec` without nested App Sandbox restrictions.
2. **Two-Tier Pluggable Process Sandbox (`AC-5`, `AC-6`)**: `SandboxExecuting` provides fast native macOS `Seatbelt` isolation (`(version 1) (deny default) (deny network*)`, escaped literal `(subpath ...)` rules, and a sterile `Clean ENV` that never reads `ProcessInfo.processInfo.environment`) alongside a `MicroVMSandboxBackend` adapter stub for `apple/containerization`.
3. **Filesystem Boundary, Hidden `~/.mcp-coop/` Profile Hierarchy, Scratch `0o700` & Trust Handoff Defense (`AC-1..AC-4`, `CVE-2026-48124`)**: Standalone chats outside folders run in `~/.mcp-coop/sandbox/scratch/<SessionUUID>` (`0o700`) with promotion to project folders registered in `~/.mcp-coop/config/projects/<id>.json` (`ProjectConfigStore`); `PathCanonicalizer` and `SeatbeltProfileBuilder` unconditionally block writes to `.git/hooks`, `.git/config`, `.agents`, and `.env*`; parallel subagents (`[SA-1..3]`) receive isolated `git worktree` or `Darwin.clonefile` APFS Copy-on-Write snapshots inside `~/.mcp-coop/sandbox/worktrees/`.
4. **Dual-Contour Hook Engine (`AC-9`)**: System lifecycle hooks (`BuiltInSessionStartHook`) execute natively in Swift, whereas external user/project scripts require a matching `SHA-256` digest in `AppProfileStore.trustedHookDigests` and run inside the `Seatbelt` sandbox.
5. **Per-Agent Append-Only `JSONL` Event Sourcing & CQRS Knowledge Base Hook (`AC-7`, `AC-8`, `AC-10`)**: Each agent's events are stored in a dedicated `events-<agentCode>.jsonl` file with `> 64 KB` blobs offloaded to `blobs/<sha256>.blob`, subagents receive only a bounded `SubagentContextSlice`, and `AgentEventBus` exposes `KnowledgeBaseIndexingSink` for future personal knowledge base indexing (`SQLite FTS5 / Vector / Graph DB`).
