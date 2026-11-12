# PlatformServices

Thin adapter target wrapping native macOS frameworks (`Security`, `Speech`, `AppKit` workspace utilities) behind pure `Domain` contracts. Isolating OS-specific integrations here keeps `EngineSandbox`, `EngineRuntime`, and UI features decoupled from system APIs and effortlessly testable with mocks. No business orchestration or SwiftUI views belong in this target.
