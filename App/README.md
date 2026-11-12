# App

Thin macOS application target (`@MainActor`) serving strictly as the process entry point and dependency injection composition root. It hosts window scene declarations, menu bar command bindings, bundle resources, and entitlements while delegating all domain, runtime, and feature logic to `AgenticFactoryKit`. Keep this target minimal (~150 lines of Swift) with zero business rules or feature views implemented directly here.
