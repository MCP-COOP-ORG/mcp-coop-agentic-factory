# App / Composition

Houses `AppBootstrapper`, the single Dependency Injection composition root of the application. It instantiates live `EngineRuntime`, `EngineSandbox`, and `PlatformServices` backends and binds them to `@Observable` stores from `PresentationState` outside the SwiftUI view hierarchy. Centralizing wiring here eliminates prop drilling and keeps feature modules completely decoupled from headless engine targets.
