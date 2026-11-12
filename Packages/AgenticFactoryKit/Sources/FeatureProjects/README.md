# FeatureProjects

Self-contained `@MainActor` widget module for browsing project folders, managing standalone `Scratch` and project conversations, promoting `Scratch -> Project`, and filtering/searching sessions. Named semantically rather than `Sidebar`, it can be mounted inside a leading/trailing split column, a compact `52pt` rail, or a header project switcher. Reads state from `ProjectsStore` via `@Environment` and builds its UI strictly from `DesignSystem`.
