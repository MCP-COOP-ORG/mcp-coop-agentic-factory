# PresentationStateTests

Verifies `@MainActor` state transitions, undo/streaming projections, search/filter reductions, and `ModalRouter` navigation inside `PresentationState` stores. Tests run instantaneously in memory without booting `EngineRuntime` or mounting SwiftUI views. Ensures UI state machines remain rock-solid across layout redesigns.
