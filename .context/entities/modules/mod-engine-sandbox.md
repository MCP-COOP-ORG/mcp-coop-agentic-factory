---
id: "mod:engine-sandbox"
entityType: "Module"
title: "Engine Sandbox Hub"
summary: "Zero-trust security and persistence hub grouping path confinement, Seatbelt, Linux Micro-VM, Split-Horizon browser, anti-SSRF proxy, shell AST, and JSONL stores."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-24"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["Containerization"]
tags: ["sandbox-hub", "zero-trust", "process-isolation"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-boundary]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-browser-sandbox]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-micro-vm]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-network-guard]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-persistence]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-seatbelt]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox-shell-inspection]]"
---
# Engine Sandbox Hub

Zero-trust security and persistence hub grouping path confinement, Seatbelt, Linux Micro-VM, Split-Horizon browser, anti-SSRF proxy, shell AST, and JSONL stores.

## 1. Architectural Role
- Unifies the seven security, isolation, and local storage submodules of EngineSandbox under one nonisolated build unit.
- Guarantees that every agent file access, Git command, shell process, network socket, and web session passes deterministic policy enforcement.

## 2. Hard Invariants & Boundaries
- Zero SwiftUI or presentation dependencies; forbids unsandboxed subprocess execution, symlink escapes, and silent tier downgrades.

## 3. State & Data Rules
- Owns isolated ~/.mcp-coop/ storage hierarchies with 0o700 directories and 0o600 sensitive artifact permissions.
