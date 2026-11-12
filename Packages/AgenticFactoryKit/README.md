# AgenticFactoryKit

Single multi-target Swift 6 local package housing the entire domain, headless agent engine, reactive presentation state, design system, and feature widgets. Using one unified `Package.swift` enables the `package` access modifier across internal layers while isolating external SDKs (`MCP`, `SwiftTerm`, `STTextView`) to single targets. Headless targets compile as `nonisolated` by default, whereas UI targets adopt `.defaultIsolation(MainActor.self)`.
