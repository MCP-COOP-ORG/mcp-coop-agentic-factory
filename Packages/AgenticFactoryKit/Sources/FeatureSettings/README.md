# FeatureSettings

Preferences `@MainActor` feature module providing General, Appearance (theme, live language, external IDE), LLM Model Catalog, MCP Connectors, and per-project trust/sandbox settings views. Reads and mutates `SettingsStore` via `@Environment`, eliminating the 25-argument prop drilling previously required by `SettingsModalView`. Can be presented either as a centered modal sheet or inside a native macOS `Settings` scene (`⌘,`).
