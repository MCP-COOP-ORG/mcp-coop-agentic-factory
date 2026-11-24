---
id: "mod:engine-sandbox.micro-vm"
entityType: "Module"
title: "EngineSandbox — Micro VM"
summary: "Hardware-backed Linux Micro-VM execution tier using Virtualization.framework, SHA-256 verified image storage, warm standby pooling, and OverlayFS."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-24"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["micro-vm", "virtualization-tier", "overlayfs-isolation"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/AppleContainerSandboxRuntime.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/OCIImageManager.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/ZeroTrustSandboxV2Tests.swift"
relations:
  - type: "IMPLEMENTS"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
---
# EngineSandbox — Micro VM

Hardware-backed Linux Micro-VM execution tier using Virtualization.framework, SHA-256 verified image storage, warm standby pooling, and OverlayFS.

## 1. Architectural Role
- Implements Tier 2 of the AAIF OpenSandbox-aligned `SandboxRuntimePort` via Apple `Containerization` / `apple/container` (`OCIImageManager` + `AppleContainerSandboxRuntime`).
- Pulls, inspects, and removes OCI images, mounts workspaces via VirtioFS with CPU/RAM/timeout quotas, and destroys ephemeral microVM sessions inside `withTaskCancellationShield`.

## 2. Hard Invariants & Boundaries
- Fail-closed Tier 2 backend: never falls back silently to host Seatbelt under `.preferMicroVM` when OCI runtime or image is unavailable; live-wired in `AppComposition` with `com.apple.security.virtualization = true` (`0` `.periphery.yml` exemptions).

## 3. State & Data Rules
- Streams OCI image status snapshots (`notInstalled`, `pulling`, `ready`, `unavailable`, `failed`) and records fail-closed/quota events to `SecurityAuditLedgerStore`.
