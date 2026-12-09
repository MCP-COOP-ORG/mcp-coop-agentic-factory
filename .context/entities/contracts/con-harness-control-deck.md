---
id: "con:presentation.harness-control-deck"
entityType: "Contract"
title: "Harness Control Deck 5-Ribbon Agent Configuration, Role Defaults & MCP Contract"
summary: "Governs the 5-ribbon Harness Control Deck: per-agent inheritance (Coordinator default-on, child specialist default-off, Role Defaults + Session Overrides), 3-row horizontal cards with DSCardDragPinRail, chronological Hooks, 3-group MCP ordering, and coordinate-anchored Progressive Disclosure."
layer: "Presentation"
status: "active"
updated_at: "2026-12-09"
tags: ["harness-control-deck", "agent-configuration", "role-defaults", "mcp-connectors"]
relations: []
---
# Harness Control Deck 5-Ribbon Agent Configuration, Role Defaults & MCP Contract

Governs the 5-ribbon AAIF agent configuration deck shared across `mod-domain-value-objects`, `mod-domain-entities`, `mod-engine-sandbox-persistence`, `mod-engine-runtime-kernel`, `mod-presentation-state`, `mod-design-system-patterns`, `mod-feature-orchestration-harness`, `mod-feature-settings`, and `mod-app-composition`.

## 1. Scope & Boundary
- Defines the per-agent configuration deck for the `.harness` tab of `OrchestrationDeckWidget` and deep-linked preset-driven MCP configuration in `SettingsModalWidget` (`.settings(.connectors(...))`, `ConnectorsSectionView` + `MCPConnectorFormView`).
- Keeps UI targets strictly decoupled from `Engine*` and `PlatformServices`; all `agents.json`, `manifest.json`, Keychain, and `MCPSessionPool` operations execute off `@MainActor` inside `@concurrent` helpers in `mod-app-composition`.

## 2. Contract Guarantees
- **C1 (5-Ribbon Typographic Layout & Zero Dividers):** Renders 5 horizontal scrollable ribbons (`Agents`, `Rules`, `Skills`, `Hooks`, `MCP Servers`) separated purely by typography and uniform vertical rhythm (`0` `DSDivider` lines) with dynamic card heights (`Agents` `72...86pt`, `Rules/Skills/Hooks` `64...76pt`, `MCP` + dual `+ Add` `68...80pt`) fitting `1200x760` windows without vertical scrolling or bottom overflow.
- **C2 (Per-Agent Inheritance & Two-Tier Persistence):** `HarnessEffectiveStateResolver` resolves active harness bindings per `AgentActorTag` in strict precedence order: `Session Override` (`manifest.json -> disabledHarnessIDsByAgent`) -> `Role Default` (`agents.json -> hasCustomHarnessDefaults`) -> baseline (`Coordinator` default-on, child specialist roles default-off). Active `Coordinator`/child specialist cards expand from `216pt` to `300pt` showing token budgets, `Eager <= 20` vs `Lazy` MCP mode, and `Save Default` / `Reset` controls with zero runtime activity spinners.
- **C3 (3-Row Full-Readability Cards & Unified `DSCardDragPinRail`):** `Rules`, `Skills`, and `Hooks` size to 5 visible cards across the viewport (`1/5` width, horizontal scroll beyond 5) with a 3-row layout (full title, token/command metrics, `Local`/`Global` badge + bottom-right `DSToggle`) and full `1.0` opacity regardless of toggle state. Draggable cards across `Harness`, `Pipeline`, and `Telemetry` share the `20pt` `DSCardDragPinRail` (`45deg` `Pin` / centered `Lock` + `2x3` 6-dot vertical grip).
- **C4 (Deterministic Ordering Policies):** `Rules` and `Skills` remain stationary on toggle (`Pinned -> Unpinned` + intra-group horizontal Drag & Drop); `Hooks` render strictly in chronological `HarnessHookLifecycleEvent.lifecycleSortOrder` without Pin/DnD; `MCP Servers` follow 3-group `HarnessMCPOrderEngine` ordering (`Pinned -> Active -> Inactive` + intra-group DnD) with leading and trailing `+ Add` cards (or a single aligned empty-state row at `0` servers).
- **C5 (Coordinate-Anchored Progressive Disclosure & MCP Passports):** Hovering any card (`200ms` debounce) anchors a `DSPopoverContainer` directly below (`Agents`) or above (`Rules`/`Skills`/`Hooks`/`MCP`) the card's `CGRect` with metrics only (tokens, sections, scripts/refs, timeouts, tool counts — zero raw file paths). Clicking opens a native `.popover` (`DSPopoverContainer(surface: .nativeGlass)`) exposing full entity details, `Open File` / `@Mention`, and for MCP: `Tools` (`RO`/`Destructive`), `Resources`, `Health Check`, 1-click Keychain/OAuth 2.1 auth, `Edit`, and `Delete`.
- **C6 (Preset-Driven Multi-Secret MCP Editor & Clean Agents Ribbon):** `ConnectorsSectionView` and inline `MCPConnectorFormView` inside `SettingsModalWidget` (`.settings(.connectors(editingServerKey:))`) surface curated `MCPConnectorPresetCatalog` presets and dynamic multi-key `envKeyNames` Keychain management with zero plaintext secrets persisted to JSON; `HarnessAgentsRibbonView` renders clean agent tiles only (`sessionPreset` / `Role Blueprint Catalog` removed from the ribbon, with `maxDelegationDepth` configured in Project Settings).
