# Changelog

All notable user-facing changes to **MCP COOP** are documented in this file.

The format follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/), and releases adhere to [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH[-beta.N]`) paired with monotonically increasing `CFBundleVersion` build numbers.

---

## [Unreleased]

---

## [0.9.1-beta] - 2026-12-14

### Improvements
- Background auto-updates powered by Sparkle 2 with EdDSA verification, silent background downloading, a toolbar update pill with 1-click **Restart & Update**, `MCP COOP → Check for Updates…`, and a Beta/Stable channel selector in Settings.
- Native in-app **Feedback** form (`Feedback` pill in the toolbar and `Help → Send Feedback…`) with category selection, optional screenshot upload or clipboard paste, and opt-in diagnostics.
- Consolidated the macOS top menu bar from 10 items down to 7 Apple HIG menus (`MCP COOP`, `File`, `Edit`, `View`, `Agent`, `Window`, `Help`) so menus never clip behind the MacBook notch while preserving all 40 customizable shortcuts.

### Fixes
- Migrated secret storage to Apple's modern **Data Protection Keychain** (`keychain-access-groups` + provisioning profile), eliminating legacy login-keychain password prompts on launch.
- Added `LSApplicationCategoryType` (`Developer Tools`) and Spotlight keywords (`MDItemKeywords`) so `MCP COOP.app` appears immediately in macOS Spotlight and the Developer Tools category.

---

## [0.9.0-beta] - 2026-12-13

### Improvements
- Initial public beta of **MCP COOP (Agentic Factory)** native macOS 26.0+ Swift 6.4 workbench.
- Multi-agent Thinking⇄Decision→Execution orchestration deck with Context Graph steering and Live Browser.
- Own API Keys LLM catalog + Local SLM support, OAuth 2.1 + Stdio MCP connectors, and Zero-Trust Seatbelt + Linux Micro-VM sandboxes.
- Full English and Russian localization, custom themes (`Classic`, `Parchment`, `Warm Graphite`, `Blueprint`), and 40 customizable keyboard shortcuts.

[Unreleased]: https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/compare/v0.9.1-beta...HEAD
[0.9.1-beta]: https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/releases/tag/v0.9.1-beta
[0.9.0-beta]: https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/releases/tag/v0.9.0-beta
