---
id: mod-core-components
type: module
status: active
created: 2026-10-29
updated: 2026-11-06
author: agent
tags: [swiftui, components, design-system, dry, liquid-glass]
depends_on: [mod-core-theme, mod-core-localization, mod-core-accessibility, module:domain]
source_files:
  - "agentic-factory/Core/Components/AgentProcessVisualMap.swift"
  - "agentic-factory/Core/Components/AppAttachmentChipView.swift"
  - "agentic-factory/Core/Components/AppBottomInputCardChromeModifier.swift"
  - "agentic-factory/Core/Components/AppColumnHeaderView.swift"
  - "agentic-factory/Core/Components/AppDivider.swift"
  - "agentic-factory/Core/Components/AppIconButton.swift"
  - "agentic-factory/Core/Components/AppInfoTileListView.swift"
  - "agentic-factory/Core/Components/AppInfoTileView.swift"
  - "agentic-factory/Core/Components/AppInspectorScaffoldPrimitives.swift"
  - "agentic-factory/Core/Components/AppModelCatalogTableView.swift"
  - "agentic-factory/Core/Components/AppPopoverPrimitives.swift"
  - "agentic-factory/Core/Components/AppRelativeTimeFormatter.swift"
  - "agentic-factory/Core/Components/AppScrollEdgeFadeModifier.swift"
  - "agentic-factory/Core/Components/AppSegmentedTabPicker.swift"
  - "agentic-factory/Core/Components/AppSurfaceCardView.swift"
  - "agentic-factory/Core/Components/AppTruncatedTextView.swift"
  - "agentic-factory/Core/Components/SidebarActionRowButton.swift"
---

# Shared UI Components (`Core/Components`)

## Summary
A collection of reusable, stateless (or minimally stateful) SwiftUI components that enforce visual consistency across `Sidebar`, `Workspace`, `Inspector`, and `Settings`.

## Key Components
- **`AppColumnHeaderView`**: Unified top column header displaying an optional SF Symbol and localized title.
- **`AppDivider`**: 1pt horizontal or vertical divider styled with `theme.divider` and optional centered badge text.
- **`AppIconButton`, `AppIconMenu` & `AppSidebarIconSlotView`**: Minimalist icon-only button and menu sharing a centered `24×24pt` (`iconSlotSize`) icon slot with hover-only background pill (`surfaceHover`) and localized tooltip (`.help(...)`).
- **`SidebarActionRowButton` & `.sidebarInteractiveRowChrome(isHighlighted:)`**: Unified interactive row and shared row-chrome modifier (`rowContentHeight = 24pt`, `surfaceHover`) used across the main sidebar (`Projects`, `Conversations`, `Archived (N)`) and settings navigation.
- **`AppInfoTileView<Item: InfoTilePresentable>`** (composed of `InfoTileControlRailView`, `InfoTileTopAccessoryView`, `InfoTileTagChipView`, `InfoTileSlotButton`; shared `trackHover` modifier; `AppFlowLayout` in its own file): Universal flat tile used across `Agents`, `Hooks`, `MCP`, `Models`, `Rules / Skills`, and `Context`. Features a solid `surfaceContent` fill, 1pt `borderSubtle` border (dashed kind color on drag), per-kind tinted left control rail with pin/grip (`InfoTileKind` → `InfoTileKindStyle` accent: agent=info, hook=violet, mcp=warning, model=teal, skill=success, context=neutral), kind-tinted `[CODE]` chip and tag chips (icon + highlighted value, title/list in tooltip), kind-colored border states (active/selected/hover/dashed drag), no shadows, canonical pin control (`45°` gray filled `pin.fill` when pinned, `0°` vertical outline `pin` when unpinned), native `2×3` grip dots matrix, single-line truncated title with auto-tooltip via `AppTruncatedTextView`, always-visible top-right status slot (running = green spinning ring, idle ring, `.status(InfoTileStatus)` = warning/error ring with the shared log icon, colors/icons from `AgentLogLevelStyle`), bottom-right `i` info button, and wrapping chip tags with native tooltips via `AppFlowLayout`.
- **`AppInfoTileListView<Item: InfoTilePresentable>`**: Vertically draggable tile list bound to `InfoTileListState<Item>` with spring reorder physics (`AppAnimations.tileReorderSpring`), locked top zone protection (`.pinnedLocked`), and drag-freeze protection against background activity jumps.
- **`AppScrollEdgeFadeModifier`**: Reusable view modifier (`.appScrollEdgeFade(...)` and `.appScrollEdgeFadeTracking(...)`) that tracks vertical `ScrollView` geometry and renders subtle top/bottom linear gradient masks when scrollable content overflows vertically.
- **`AppInspectorScaffoldPrimitives`**: Shared Inspector stream/group contracts (`InspectorSortCriterion`, `InspectorTabViewModelDelegating`, `InspectorStreamTabViewModelDelegating` with `replaceWithRuntimeItems(_:selectedItemID:)`, `InspectorCollapsibleGroupTabViewModelDelegating`, `InspectorGroupExpansionState`, `InspectorTabFeatureViewModel`) and UI primitives (`InspectorTabScaffoldView`, `InspectorItemStreamListView`, `InspectorCollapsibleGroupView`, `InspectorFileNameTextView`, `.inspectorInteractiveFileRowChrome(isHovered:isSelected:)`, `.inspectorFileRowContextMenu(filePath:onRevealInFinder:onCopyPath:)`) promoted to `Core/Components` so `AgentLogs`, `AgentChanges`, and `AgentArtifacts` remain decoupled from `Features/Inspector`.
- **`AppPopoverPrimitives`**: Shared popover header (`AppPopoverHeaderView`), interactive option row (`AppPopoverOptionRowView`), and container modifier (`.appActionPopover(...)`) reused across `WorkspaceCheckoutSelectorView` and `PromptAddContextMenuButton` (`100% DRY`).
- **`AppSegmentedTabPicker`, `AppPaletteSymbolView`, `SegmentedTabState` & `AppSortState`**:
  - `AppPaletteSymbolView`: Unified SF Symbol renderer supporting both monochrome and `.palette` cutout rendering (`primaryCutoutColor`, `symbolColor`, `font`) across `AppSegmentedTabButton` and `AgentChangeKind.styledStatusIcon`.
  - `AppSegmentedTabItem`: Protocol for enum-driven tab items (`title`, `systemImage`, `tooltip`, `accessibilityID`, `symbolColor(in:)`, `symbolPrimaryCutoutColor(in:)`, `customSymbolFont(in:)`).
  - `AppSegmentedPickerConfig`: Value-type configuration (`labelStyle: .iconAndTitle | .iconOnly | .titleOnly`, `distribution: .compact | .equalWidth`, `showsTooltips: Bool`) with presets `.standard`, `.sortBarIconOnly`, and `.sortBarIconAndTitle`.
  - `AppSortCriterion`, `AppSortOption<Criterion>`, & `AppSortState<Criterion>`: Generic capsule sort/filter state machine built on `SegmentedTabState` that guarantees the leading item is always `.reset` (`All / Reset Sort` with `AppSymbols.sortResetAll`), followed by domain criteria.
  - `SegmentedTabState<Tab>`: Generic state machine handling available tabs, active selection, fallback on reconfiguration, and selection callbacks.
  - `AppSegmentedTabPicker<Item>`: Capsule-shaped segmented control with smooth `matchedGeometryEffect` thumb transitions, equal-width or compact distribution, and optional tooltips.
- **`AppSurfaceCardView`**: Rounded container card (`settingsCardCornerRadius`) with a 1pt subtle border (`borderSubtle`).
- **`AppBottomInputCardChromeModifier` (`.appBottomInputCardChrome(isFocused:)`)**: Unified rounded card chrome (`surfaceSidebar`, `workspacePromptCornerRadius = 14pt`, focus-reactive `strokeBorder`) shared between `PromptComposerView` and `WorkspaceTerminalView` (`100% DRY`).
- **`AppTruncatedTextView`**: Universal single-line truncated text component (`.tail` or `.middle`) that measures `intrinsicWidth` vs `availableWidth` via `onGeometryChange` and attaches a native macOS `.help(...)` tooltip **only when the text is actually truncated**.
- **`SidebarActionRowButton`**: Unified interactive row used across the main sidebar and settings navigation, using `AppTruncatedTextView` so tooltips appear only when labels are truncated.
