# DesignSystem / Tokens

Single source of truth for semantic color palettes (`ThemePalette`, `Light`, `WarmGraphite`), typography scales, spacing/radius dimensions, spring animations, and icon registries (`AppSymbols`). Resolves macOS system appearance via `NSApp.effectiveAppearance` KVO to prevent SwiftUI color-scheme feedback loops. Raw hex literals, magic numbers, and hardcoded SF Symbol names are prohibited outside this folder.
