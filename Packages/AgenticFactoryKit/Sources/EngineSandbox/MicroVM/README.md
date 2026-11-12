# EngineSandbox / MicroVM

Manages the Apple Silicon `Virtualization.framework` Linux Micro-VM warm standby pool, OCI/kernel image store, and `VirtioFS` read-only root mounts with ephemeral `OverlayFS` upper layers. High-risk or untrusted commands are routed here by the sandbox tier router for hardware-backed isolation. All lifecycle controllers operate asynchronously off the main thread.
