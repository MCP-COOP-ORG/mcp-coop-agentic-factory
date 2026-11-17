---
id: "contract:runtime.hardened-browser"
entityType: "Contract"
title: "Hardened WKWebView & [SA-4] Browser"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-12"
updated_at: "2026-11-12"
superseded_by: null
tags: ["wkwebview-sandbox", "split-horizon-network", "browser-subagent", "isolated-content-world", "host-facts-verification", "artifact-quarantine", "human-handoff"]
source_files: []
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Hardened WKWebView & [SA-4] Browser (`contract:runtime.hardened-browser`)

> Establishes a hardened ephemeral `WKWebView` browser engine, `Split-Horizon` network isolation (`External Web` via `SandboxEgressProxyService` vs single-port `Local Dev Preview`), isolated `WKContentWorld` DOM accessibility sanitization, `SessionArtifactStore` download/screenshot quarantine, declarative `[SA-4] Browser` subagent tool separation, host-verified `<browser_host_facts>`, and interactive human takeover for SSO, payment, and anti-bot gates (`OWASP ASI01` / `ASI02`).

## 1. Scope & Architectural Invariants
- Severs the OWASP Agentic Top 10 "Lethal Trifecta" (`ASI01` / `ASI02`) by isolating all untrusted web interaction inside declarative squad member `[SA-4] Browser` (`roleSlug: "browser"`) with `filesystemWriteAllowed = false`, `mcpAccessPolicy = "none"`, and zero access to `write_file`, `edit_file`, or `run_command`.
- Enforces 100% ephemeral browser state via `WKWebsiteDataStore.nonPersistent()`, disables developer inspection (`isInspectable = false`) and automatic popups (`javaScriptCanOpenWindowsAutomatically = false`), and runs all DOM snapshot and `[ref=N]` action scripts inside a dedicated `WKContentWorld` invisible to page scripts.
- Guarantees zero silent host filesystem pollution: downloads and PNG screenshots stream directly into `SessionArtifactStore` (`0o700` directory / `0o600` files without `+x`, `10 MB` download ceiling), and file-upload prompts (`runOpenPanelWith`) resolve strictly from an explicit session staging directory without invoking Finder.

## 2. Acceptance Criteria
- **`AC-1` (Declarative `[SA-4] Browser` Squad Member & Zero Role Hardcode):** Declares `SA-4` (`roleSlug: "browser"`, `displayName: "Browser"`, `allowedTools: ["browser_navigate", "browser_snapshot", "browser_act", "browser_screenshot"]`, `mcpAccessPolicy: "none"`, `filesystemWriteAllowed: false`) and the 4 browser tool schemas in `system-harness-catalog.json` + `system-harness-browser-prompt.md` without hardcoded role switches in Swift.
- **`AC-2` (Ephemeral Hardened `WKWebView` & URL Scheme Lockdown):** Instantiates `WKWebViewConfiguration` with `WKWebsiteDataStore.nonPersistent()`, blocks `file://`, `javascript:`, `data:` top-level navigations, and external custom app schemes (`ssh://`, `vscode://`, `mailto:`, `tel:`), permitting only `https`, `http`, and `about:blank`.
- **`AC-3` (`Split-Horizon` Network Policy — `External Web` vs `Local Dev Preview`):** Enforces mutually exclusive network horizons:
  - `.externalWeb` binds `WKWebsiteDataStore.proxyConfigurations` to `SandboxEgressProxyService` (`HTTP CONNECT` endpoint) and compiles a `WKContentRuleList` + navigation guard blocking `localhost`, `127.0.0.0/8`, `::1`, and private/link-local ranges (`PrivateIPRangeGuard`).
  - `.localDevPreview(port:)` blocks all external hosts via `WKContentRuleList` + navigation guard and permits requests strictly to `127.0.0.1:<port>` / `localhost:<port>`.
- **`AC-4` (Isolated `WKContentWorld` Accessibility Bridge & Injection Sanitizer):** Executes compact interactive DOM extraction (`[ref=N] <role> "<label>"`) and deterministic actions (`click`, `fill`, `select`, `scroll`) inside `WKContentWorld.world(name: SandboxTokens.browserAgentContentWorldName)`; strips hidden/zero-opacity/zero-font/`aria-hidden` subtrees, `<script>`, `<style>`, and comments, flags obvious prompt-injection directives, and wraps snapshots in `<untrusted_web_content>`.
- **`AC-5` (`SessionArtifactStore` Download, Screenshot & Staging-Only Upload Quarantine):** Captures `WKDownloadDelegate` transfers (`<= 10 MB`) and `takeSnapshot` PNG images directly into `SessionArtifactStore` (`0o600` permissions), and restricts `WKUIDelegate.runOpenPanelWith` to session-staged upload files (denying panel requests when none are staged).
- **`AC-6` (Host-Verified `BrowserHostFactsSnapshot` Ledger):** Tracks host-verified `visitedOrigins`, `blockedOrigins`, `currentURL`, `horizonMode`, `latestScreenshotArtifactPath`, `quarantinedDownloadPaths`, and `detectedInjectionSignals`, automatically appending `<browser_host_facts>` to every `browser_*` tool output.
- **`AC-7` (Sensitive-Flow Handoff & Anti-Bot Non-Bypass):** Detects SSO/login/2FA, payment checkout, and CAPTCHA/anti-bot challenges (`BrowserHumanHandoffReason`), immediately pauses `[SA-4]` without attempting automated bypass, and surfaces `WorkspaceBrowserHandoffBannerView` (`Open Browser & Complete` / `Resume Agent`).
- **`AC-8` (Live `AgentBrowserModalView` & Bilingual Accessibility Parity):** Renders a centered modal browser viewer (`Esc` dismissal, read-only origin bar, active horizon badge `External Web Shield` vs `Local Preview :PORT`, `Take Screenshot to Artifacts`, and `Interactive Takeover` toggle during handoff) with 100% `en`/`ru` `Localizable.xcstrings` and `AppAccessibilityIDs`.

## 3. Key Protocols & Domain Types
- **`BrowserNetworkHorizonMode`, `BrowserActionKind`, `BrowserHostFactsSnapshot` & `BrowserHumanHandoffReason`** — `Sendable` domain models for `Split-Horizon` isolation, deterministic `[ref=N]` actions, host-verified telemetry, and human handoff states.
- **`BrowserSplitHorizonPolicy`, `IsolatedDOMSnapshotBridge`, `QuarantinedWebDownloadHandler` & `HardenedWebViewSessionControlling`** — Hardened `WebKit` sandbox policy, isolated JS bridge, artifact-quarantined download handler, and `@MainActor` session controller.
- **`BrowserNavigateToolExecutor`, `BrowserSnapshotToolExecutor`, `BrowserActToolExecutor` & `BrowserScreenshotToolExecutor`** — ReAct tool executors appending `<browser_host_facts>` and coordinating handoff pauses.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-system-harness]], [[mod-feature-workspace]], [[mod-core-localization]], [[mod-core-navigation-accessibility]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
