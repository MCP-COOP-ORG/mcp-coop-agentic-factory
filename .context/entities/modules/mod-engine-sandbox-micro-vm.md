---
id: "mod:engine-sandbox.micro-vm"
entityType: "Module"
title: "EngineSandbox — Micro VM"
summary: "Hardware-backed Linux Micro-VM execution tier using Virtualization.framework, SHA-256 verified image storage, warm standby pooling, and OverlayFS."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-21"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["micro-vm", "virtualization-tier", "overlayfs-isolation"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMImageStore+Models.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMImageStore.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMInstanceController+FrameCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMInstanceController.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMSandboxBackend.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMStandbyPool.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/MicroVMPoolAndBackendTests+Mocks.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/MicroVMPoolAndBackendTests.swift"
relations:
  - type: "IMPLEMENTS"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
---
# EngineSandbox — Micro VM

Hardware-backed Linux Micro-VM execution tier using Virtualization.framework, SHA-256 verified image storage, warm standby pooling, and OverlayFS.

## 1. Architectural Role
- Downloads and verifies guest Linux kernel/rootfs images, maintains a single warm standby VM instance, and executes untrusted commands over vsock RPC.
- Mounts workspace roots read-only via VirtioFS paired with ephemeral 0o700 OverlayFS upper directories wiped between runs.

## 2. Hard Invariants & Boundaries
- Fail-closed Tier 2 backend: never falls back silently to host Seatbelt when a required Micro-VM image is missing; confines VZVirtualMachine calls to dedicated serial queues.
- Staged integration status: engine-tested (`MicroVMPoolAndBackendTests`) and explicitly retained in `.periphery.yml` pending `FeatureSettings` UI & `com.apple.security.virtualization` entitlement wiring (`spec/microvm-settings-integration-sdd.md`).

## 3. State & Data Rules
- Manages atomic installed image manifests in MicroVMImageStore and idle-timeout lifecycle transitions in MicroVMStandbyPool.
