---
id: "con:engine-sandbox.hardened-browser"
entityType: "Contract"
title: "Hardened Ephemeral WKWebView & Split-Horizon Browser specialist Contract"
summary: "Lethal-Trifecta isolation via write-disabled Browser specialist, non-persistent WebKit, Split-Horizon routing, isolated DOM sanitization, and human handoff."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
tags: ["browser-sandbox", "split-horizon", "dom-sanitization", "human-handoff"]
relations: []
---

# Hardened Ephemeral WKWebView & Split-Horizon Browser specialist Contract

Lethal-Trifecta isolation via write-disabled Browser specialist, non-persistent WebKit, Split-Horizon routing, isolated DOM sanitization, live XL viewport supervision, and human handoff.

## 1. Scope & Boundary
- Severs the OWASP Agentic Lethal Trifecta (`ASI01`/`ASI02`) by confining untrusted web navigation to declarative subagent `Browser specialist` with zero filesystem write, shell, or MCP capabilities while providing a hardened XL live viewport for observation and interactive takeover.

## 2. Contract Guarantees
- **C1 (Ephemeral State & URL Scheme Lockdown):** Sessions use `WKWebsiteDataStore.nonPersistent()`, disable Web Inspector and auto-popups, and block `file://`, `javascript:`, `data:`, and custom app schemes (`ssh://`, `vscode://`, `mailto:`), allowing only `https`, `http`, and `about:blank` (canonicalized in `BrowserURLPolicyTokens`).
- **C2 (Mutually Exclusive Split-Horizon Network Policy & Per-Project URL Policy):** `.externalWeb` routes through `SandboxEgressProxyService` (enforcing per-project `blockedDomains` with priority over `allowedDomains`, session rules, and `.networkDomainConfirmation` escalation, throwing `blockedHorizonOrigin` with `<browser_host_facts>` tracking on denial) and blocks all loopback/private IPs via `WKContentRuleList` + navigation guards; `.localDevPreview(port:)` blocks all external hosts and permits strictly `127.0.0.1:<port>` / `localhost:<port>`.
- **C3 (Isolated `WKContentWorld` & Audited Prompt-Injection Sanitizer):** Accessibility `[ref=N]` snapshots and `click/fill/select/scroll` actions execute inside a dedicated `WKContentWorld` invisible to page JS, stripping hidden/zero-opacity/`aria-hidden` nodes (recording `.browserPromptInjectionStripped` in `SecurityAuditLedgerStore`) and wrapping output in `<untrusted_web_content>`.
- **C4 (Policy-Gated Quarantined Downloads, Screenshots & Staged Uploads):** `BrowserDownloadPolicy` governs downloads (`.denyAll` default for untrusted projects, `.quarantineWithApproval` default for trusted, `.quarantineAuto`); approved downloads (`<= 10 MB`) and PNG screenshots stream directly into `SessionArtifactStore` (`0o600`, never `~/Downloads`); file-chooser panels resolve strictly from session-staged upload files without opening Finder.
- **C5 (Host-Verified `<browser_host_facts>` Ledger & Native Telemetry):** Every `browser_*` tool result appends host-verified `visitedOrigins`, `blockedOrigins`, `currentURL`, `horizonMode`, `quarantinedDownloadPaths`, `latestScreenshotArtifactPath`, and `detectedInjectionSignals`; live UI additionally streams KVO progress, TLS status, HTTP status code, and `ContinuousClock` load duration via `BrowserPageTelemetrySnapshot`.
- **C6 (Non-Bypass Human Takeover Gate & Resume):** Detecting SSO/2FA login, payment checkout, or CAPTCHA/anti-bot challenges immediately pauses `browser` specialist without automated bypass attempts and surfaces interactive takeover in the XL `BrowserTakeoverModalWidget`; clicking Resume Agent clears `pendingHandoff`, returns to Observe mode, and signals continuation to the active idle chat session.
- **C7 (Hardware, Media & Fullscreen Lockdown):** `WKUIDelegate` unconditionally denies camera/microphone capture requests (`.deny`), disables element fullscreen (`isElementFullscreenEnabled = false`), and safely dismisses blocking JS alert/confirm/prompt dialogs.
- **C8 (Zero Cross-Horizon Leakage on Manual Switch):** Manual user URL navigation validates allowed `http`/`https` schemes before switching between `.externalWeb` and `.localDevPreview(port:)`, wiping `WKWebsiteDataStore` completely before applying the new Split-Horizon policy.
- **C9 (Non-Bypassable Policy for Human Navigation & External Open):** Manual address-bar navigation traverses the same `BrowserSplitHorizonPolicy` and `SandboxEgressProxyService` domain authorization pipeline as `browser` specialist; opening in the system default browser is restricted to validated `http`/`https` URLs via `DiagnosticsActionPort`.
- **C10 (Ephemeral Session Reset & Audit Popover):** Users can inspect host-verified visited/blocked origins, quarantined downloads, and injection signals in `BrowserSecurityAuditPopover` and trigger `resetEphemeralData()` to wipe all website data and return to `about:blank`.
- **C11 (AppKit Read-Only Shield & Responsive Viewport Isolation):** In `Observe` mode, `BrowserHostContainerView` overrides AppKit `hitTest(_:)` and `scrollWheel(with:)` to block user pointer/scroll interference while preserving live visibility; `FeatureDiagnostics` never imports `WebKit` or `AppKit`.
