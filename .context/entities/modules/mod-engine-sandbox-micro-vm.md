---
id: "mod:engine-sandbox.micro-vm"
entityType: "Module"
title: "EngineSandbox — Micro VM"
summary: "Embedded in-process Linux Micro-VM execution tier using Apple Containerization SPM (Virtualization.framework), SHA-256 verified Kata kernel, and 1-click OCI provisioning."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["Containerization"]
tags: ["micro-vm", "virtualization-tier", "overlayfs-isolation"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/AppleContainerSandboxRuntime.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/KernelAssetManager.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/OCIImageManager.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/WarmMicroVMContainerPool+Lifecycle.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/WarmMicroVMContainerPool.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/EmbeddedMicroVMTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/WarmMicroVMAndPathHardeningTests.swift"
relations:
  - type: "IMPLEMENTS"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
---
# EngineSandbox — Micro VM

Embedded in-process Linux Micro-VM execution tier using Apple Containerization SPM (`Virtualization.framework`), SHA-256 verified Kata ARM64 kernel, and 1-click OCI provisioning.

## 1. Architectural Role
- Implements Tier 2 of the AAIF OpenSandbox-aligned `SandboxRuntimePort` in-process via `internal import Containerization` (`KernelAssetManager` + `OCIImageManager` + `WarmMicroVMContainerPool` + `AppleContainerSandboxRuntime`), with zero external CLI or Docker dependencies.
- Provisions Kata ARM64 `vmlinux` (SHA-256 verified), `vminit` initfs, and the hardened Wolfi OCI image in 1 click, mounts workspaces via VirtioFS with CPU/RAM/timeout quotas, executes commands via `LinuxContainer.exec` in a per-chat single-flight warm container pool (`chatSessionID` isolation, 3-minute idle TTL, blocking slot-limited LRU cap, startup failure cleanup), and destroys containers on `.timedOut`, `evictSession`, idle eviction, crash recovery, or `shutdownAll()` inside cancellation shielding.

## 2. Hard Invariants & Boundaries
- Fail-closed Tier 2 backend: checks `VZVirtualMachine.isSupported`, never falls back silently to host Seatbelt under `.preferMicroVM` when OCI runtime or image is unavailable, and encapsulates `Containerization` strictly inside `EngineSandbox` (`com.apple.security.virtualization = true`).

## 3. State & Data Rules
- Publishes OCI provisioning snapshots (`notInstalled`, `pulling`, `ready`, `unavailable`, `failed`) for UI gating (`.preferMicroVM` and `.turbo` locked until `.ready`) and records fail-closed/quota events to `SecurityAuditLedgerStore`.
