---
id: "con:engine-sandbox.hardened-browser"
entityType: "Contract"
title: "Hardened Ephemeral WKWebView & Split-Horizon [SA-4] Browser Contract"
summary: "Lethal-Trifecta isolation via write-disabled [SA-4] Browser, non-persistent WebKit, Split-Horizon routing, isolated DOM sanitization, and human handoff."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-20"
tags: ["browser-sandbox", "split-horizon", "dom-sanitization", "human-handoff"]
relations: []
---

# Hardened Ephemeral WKWebView & Split-Horizon [SA-4] Browser Contract

Lethal-Trifecta isolation via write-disabled [SA-4] Browser, non-persistent WebKit, Split-Horizon routing, isolated DOM sanitization, and human handoff.

## 1. Scope & Boundary
- Severs the OWASP Agentic Lethal Trifecta (`ASI01`/`ASI02`) by confining untrusted web navigation to declarative subagent `[SA-4] Browser` with zero filesystem write, shell, or MCP capabilities.

## 2. Contract Guarantees
- **C1 (Ephemeral State & URL Scheme Lockdown):** Sessions use `WKWebsiteDataStore.nonPersistent()`, disable Web Inspector and auto-popups, and block `file://`, `javascript:`, `data:`, and custom app schemes (`ssh://`, `vscode://`, `mailto:`), allowing only `https`, `http`, and `about:blank`.
- **C2 (Mutually Exclusive Split-Horizon Network Policy & Egress Domain Authorization):** `.externalWeb` routes through `SandboxEgressProxyService` (pre-authorizing external domains against project `allowedNetworkDomains`, session rules, and interactive `.networkDomainConfirmation` escalation modals, throwing `blockedHorizonOrigin` with `<browser_host_facts>` tracking on denial) and blocks all loopback/private IPs via `WKContentRuleList` + navigation guards; `.localDevPreview(port:)` blocks all external hosts and permits strictly `127.0.0.1:<port>` / `localhost:<port>`.
- **C3 (Isolated `WKContentWorld` & Prompt-Injection Sanitizer):** Accessibility `[ref=N]` snapshots and `click/fill/select/scroll` actions execute inside a dedicated `WKContentWorld` invisible to page JS, stripping hidden/zero-opacity/`aria-hidden` nodes and wrapping output in `<untrusted_web_content>`.
- **C4 (Quarantined Downloads, Screenshots & Staged Uploads):** Downloads (`<= 10 MB`) and PNG screenshots stream directly into `SessionArtifactStore` (`0o600`, never `~/Downloads`); file-chooser panels resolve strictly from session-staged upload files without opening Finder.
- **C5 (Host-Verified `<browser_host_facts>` Ledger):** Every `browser_*` tool result appends host-verified `visitedOrigins`, `blockedOrigins`, `currentURL`, `horizonMode`, `quarantinedDownloadPaths`, `latestScreenshotArtifactPath`, and `detectedInjectionSignals`.
- **C6 (Non-Bypass Human Takeover Gate):** Detecting SSO/2FA login, payment checkout, or CAPTCHA/anti-bot challenges immediately pauses `[SA-4]` without automated bypass attempts and surfaces interactive takeover in `BrowserTakeoverModalWidget`.
