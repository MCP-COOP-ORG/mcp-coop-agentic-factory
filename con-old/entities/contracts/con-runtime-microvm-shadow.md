---
id: "contract:runtime.microvm-shadow"
entityType: "Contract"
title: "Micro-VM & APFS CoW Shadow Dry-Run"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-11"
updated_at: "2026-11-11"
superseded_by: null
tags: ["micro-vm", "virtualization-framework", "virtiofs-overlay", "standby-pool", "tier-router", "apfs-clonefile", "shadow-dry-run"]
source_files: []
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Micro-VM & APFS CoW Shadow Dry-Run (`contract:runtime.microvm-shadow`)

> Establishes the `Virtualization.framework` Linux Micro-VM tier (`Tier 2`), warm standby VM pooling, hybrid `Seatbelt` vs `Micro-VM` command routing, and speculative APFS Copy-on-Write / OverlayFS shadow dry-run execution with atomic diff review (`Inspect Diff`, `Apply`, `Discard`).

## 1. Scope & Architectural Invariants
- Activates `SandboxTier.microVMContainer` on Apple Silicon via `com.apple.security.virtualization` without bundling bloated guest images inside the `.app` (`0 MB` baseline overhead until on-demand download into `~/.mcp-coop/sandbox/vm/` with `0o700` permissions and `SHA-256` verification).
- Mounts workspace directories into guest Micro-VMs strictly `readOnly = true` over `VZVirtioFileSystemDeviceConfiguration`, capturing guest mutations inside an ephemeral upper layer and routing guest network traffic through `SandboxEgressProxyService` (`contract:runtime.local-permissions`).
- Preserves native macOS SDK performance by routing Apple toolchains (`swift`, `xcodebuild`, `xcrun`, `git`) to `Tier 1 (Seatbelt)` while routing untrusted interpreters/scripts (`python3`, `node`, `npm`, `npx`, `pip`, shell pipelines) to `Tier 2 (Micro-VM)` when available, paired with `Darwin.clonefile` APFS CoW shadow dry-runs for risky workspace mutations.

## 2. Acceptance Criteria
- **`AC-1` (`MicroVMImageStore` & `SHA-256` On-Demand Provisioning):** Manages kernel + rootfs manifests in `~/.mcp-coop/sandbox/vm/` (`0o700`), streams download progress (`notInstalled`, `downloading(progress:)`, `ready(sizeBytes:)`, `failed`), verifies `SHA-256` digests before activation, and supports atomic removal.
- **`AC-2` (`MicroVMInstanceController` & Read-Only `VirtioFS` + `VirtioSocket`):** Configures `VZVirtualMachineConfiguration` (configurable vCPU/RAM tokens, `VZVirtioFileSystemDeviceConfiguration` with `readOnly = true`, `VZVirtioSocketDeviceConfiguration` framing `stdin/stdout/stderr/exitCode` and forwarding `SandboxEgressProxyEndpoint`), abstracted behind a protocol driver so unit tests validate lifecycle deterministically without booting a full kernel.
- **`AC-3` (`MicroVMStandbyPool` Warm Instance & Idle Reclamation):** Maintains at most `1` warm standby VM instance (`< 10 ms` command dispatch), resets ephemeral `OverlayFS` upper directories between invocations, and shuts down the VM after `idleTimeout` or application termination.
- **`AC-4` (Fail-Closed `MicroVMSandboxBackend`):** Extracts `MicroVMSandboxBackend` into `Core/Sandbox/MicroVM/`, conforming to `SandboxExecuting` and failing closed with `.microVMRuntimeUnavailable` whenever a strict `Micro-VM` execution policy is requested without a verified local image.
- **`AC-5` (`SandboxTierRouter` & `SandboxRoutingPolicy`):** Evaluates `SandboxRoutingPolicy` (`.autoHybrid` `[default]`, `.seatbeltOnly`, `.preferMicroVM`) against `ShellCommandRiskAnalyzer` segments — keeping macOS-native toolchains in `Seatbelt` while routing interpreter/package/script workloads to `Micro-VM` when installed (gracefully falling back to `Seatbelt` under `.autoHybrid` if the image is not installed, and failing closed under `.preferMicroVM` if required).
- **`AC-6` (`ShadowWorkspaceDryRunService` via APFS `clonefile` & Protected-Path Guard):** Executes risky mutating commands inside an ephemeral APFS Copy-on-Write shadow directory (`Darwin.clonefile`), computes `ShadowExecutionDelta` (`createdRelativePaths`, `modifiedRelativePaths`, `deletedRelativePaths`), rejects any delta touching `ProtectedPathPolicy` targets, and exposes atomic `commitDeltaToWorkspace()` and `discardShadowWorkspace()` operations.
- **`AC-7` (Settings `Sandbox & Micro-VM Runtime` Card):** Extends `GeneralSettingsView` and `SettingsViewModel` with routing policy selection (`Auto Hybrid` / `Seatbelt Only` / `Prefer Micro-VM`) and live Micro-VM image status (`Download Runtime` / progress / disk size / `Remove Image`) persisted in `AppProfileStore`.
- **`AC-8` (`WorkspaceShadowRunReviewBannerView` & Multi-File Diff Inspection):** Surfaces pending shadow dry-run deltas in `WorkspaceView` (`+N created, ~M modified, -K deleted`) with `Inspect Diff` (opening `AgentDiffViewerModalView` over shadow vs live files), `Discard`, and `Apply Changes` actions, backed by 100% `en`/`ru` localization and accessibility IDs.

## 3. Key Protocols & Domain Types
- **`SandboxRoutingPolicy`, `MicroVMRuntimeStatus` & `ShadowExecutionDelta`** — Domain models for hybrid tier selection, image lifecycle, and speculative file deltas.
- **`MicroVMImageStoring`, `MicroVMInstanceControlling` & `MicroVMStandbyPooling`** — Actor-isolated Micro-VM image and warm-pool abstractions.
- **`SandboxTierRouting` & `ShadowWorkspaceDryRunning`** — Hybrid command tier router and APFS CoW shadow dry-run coordinator.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-feature-detail-settings]], [[mod-feature-workspace]], [[mod-core-localization]], [[mod-core-navigation-accessibility]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
