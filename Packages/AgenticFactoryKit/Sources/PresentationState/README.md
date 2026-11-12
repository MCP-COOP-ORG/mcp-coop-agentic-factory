# PresentationState

Lightweight `@MainActor` reactive state bridge containing `@Observable` stores (`ProjectsStore`, `ChatSessionStore`, `OrchestrationStore`, `SourceControlStore`, `DiagnosticsStore`, `SettingsStore`, and `ModalRouter`). Depending only on `Domain`, it decouples all `Feature*` modules from `EngineRuntime` so UI and backend targets compile in parallel and SwiftUI `#Preview`s boot instantly using `.previewMock` stores. Live engine wiring is injected once by `AppBootstrapper` in the `App` target.
