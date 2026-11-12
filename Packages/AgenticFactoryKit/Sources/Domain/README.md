# Domain

Innermost Clean Architecture target defining pure business entities, immutable value objects, typed domain errors, and cross-layer service contracts. It compiles in strict Swift 6 `nonisolated` mode depending solely on `Foundation` and `CommonFoundation`, with zero `SwiftUI` or `AppKit` imports. Both headless engine targets and `@MainActor` UI modules depend on `Domain` as their shared contract vocabulary.
