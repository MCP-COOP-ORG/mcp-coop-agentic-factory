# AppComposition

Hexagonal composition root inside `AgenticFactoryKit` binding live `EngineRuntime` / `EngineSandbox` / `PlatformServices` / `EngineContext` services to `PresentationState` action ports and exposing a narrow `public` boundary (`AppEnvironmentContainer`, `BootstrapSmokeDiagnosticsView`) for the thin `App` target.
