---
id: "mod:domain"
entityType: "Module"
title: "Domain Hub"
summary: "Clean Architecture hub target grouping pure Sendable entities, immutable value objects, typed domain errors, and cross-layer service contracts."
layer: "Domain"
status: "active"
updated_at: "2026-11-17"
unit: "Domain"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["domain-hub", "hexagonal-vocabulary"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-domain-contracts]]"
  - type: "CONTAINS"
    target: "[[mod-domain-entities]]"
  - type: "CONTAINS"
    target: "[[mod-domain-errors]]"
  - type: "CONTAINS"
    target: "[[mod-domain-value-objects]]"
---
# Domain Hub

Clean Architecture hub target grouping pure Sendable entities, immutable value objects, typed domain errors, and cross-layer service contracts.

## 1. Architectural Role
- Aggregates the four cohesive Domain slices (Contracts, Entities, Errors, ValueObjects) into a single fast-compiling target.
- Acts as the sole contract boundary shared between nonisolated Engine backends and main-actor Presentation/Feature layers.

## 2. Hard Invariants & Boundaries
- Depends exclusively on Foundation and CommonFoundation with zero UI framework, WebKit, Security, or third-party SDK imports.
- Contains zero stateful service implementations, disk I/O, or network transports.

## 3. State & Data Rules
- All exported symbols use package visibility and enforce strict Sendable value semantics.
