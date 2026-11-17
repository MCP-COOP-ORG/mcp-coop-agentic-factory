---
id: "sys:engine"
entityType: "System"
title: "Engine System"
summary: "AgentKernel, [THK]⇄[DEC]→[EXC], MCP, AST/Context, Seatbelt & Micro-VM (0% SwiftUI)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
tags: ["engine-contour"]
relations:
  - type: "CONTAINS"
    target: "[[mod-engine-context]]"
  - type: "CONTAINS"
    target: "[[mod-engine-runtime]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox]]"
  - type: "CONTAINS"
    target: "[[mod-platform-services]]"
  - type: "CONTAINS"
    target: "[[mod-system-harness]]"
  - type: "USES"
    target: "[[sys-foundation]]"
---
# Engine System

AgentKernel, [THK]⇄[DEC]→[EXC], MCP, AST/Context, Seatbelt & Micro-VM (0% SwiftUI).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->
