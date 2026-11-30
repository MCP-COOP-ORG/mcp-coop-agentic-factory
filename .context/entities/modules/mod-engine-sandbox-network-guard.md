---
id: "mod:engine-sandbox.network-guard"
entityType: "Module"
title: "EngineSandbox — Network Guard"
summary: "Per-session loopback HTTP/CONNECT egress proxy enforcing project domain allowlists and post-DNS PrivateIPRangeGuard anti-SSRF protection."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["Containerization"]
tags: ["egress-proxy", "anti-ssrf", "domain-allowlist"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/EgressPolicyCoordinator.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/PrivateIPRangeGuard+TransitionCIDRs.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/PrivateIPRangeGuard.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/PrivateIPRangeGuardTransitionTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/SandboxEgressProxyService+NetworkIO.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/SandboxEgressProxyService.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/ZeroSecretGatewayService+HTTPCodec.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/ZeroSecretGatewayService+NetworkIO.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/ZeroSecretGatewayService.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/EgressPolicyCoordinatorTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/NetworkAndShellInspectionTests.swift"
relations:
  - type: "IMPLEMENTS"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
  - type: "USES"
    target: "[[con-hardened-browser-split-horizon]]"
---
# EngineSandbox — Network Guard

Per-session loopback HTTP/CONNECT egress proxy enforcing project domain allowlists and post-DNS PrivateIPRangeGuard anti-SSRF protection.

## 1. Architectural Role
- Terminates outbound HTTP and TLS CONNECT traffic from sandboxed processes and external browser sessions on an authenticated localhost listener.
- Resolves DNS via `@concurrent` helpers and blocks loopback, RFC1918, CGNAT, link-local, multicast, cloud metadata, and IPv6 transition CIDRs (`NAT64`, `::/96`, `6to4`, `Teredo`) with recursive embedded IPv4 validation.

## 2. Hard Invariants & Boundaries
- Enforces per-session Proxy-Authorization, canonicalized plain HTTP Host/Connection headers, non-redirecting pinned-IP TLS SNI upstream delivery in `ZeroSecretGatewayService`, handler cleanup on stop/finalization, bounded connect/idle timeouts, and DNS-rebinding SSRF blocking before socket connect.

## 3. State & Data Rules
- Holds actor-isolated single-flight listener endpoints, per-session `sessionAllowedDomainsBySessionID` and `allowedLoopbackPortsBySessionID` allowlists in `SandboxEgressProxyService`, and per-session `placeholdersBySessionID` / `evictSession` secret bindings in `ZeroSecretGatewayService`.
