# DesignSystem / Primitives

Contains the 12-15 foundational atomic UI controls (`DSButton`, `DSIconButton`, `DSChip`, `DSInput`, `DSToggle`, `DSSurfaceCard`, `DSDivider`, `DSTooltipText`). Every interactive atom resets legacy macOS AppKit bezels via `.plain` styles, `.focusEffectDisabled()`, and `.contentShape(.rect)` with unified hover/cursor tracking. Primitives accept only simple value props and must never reference domain business entities.
