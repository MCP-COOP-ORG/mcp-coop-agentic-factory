# Sources

Contains all production Swift targets of `AgenticFactoryKit`, organized into four strict architectural tiers: Foundation & Domain, Headless Engine, Shared UI & State, and Feature Widgets. Dependencies flow strictly upward so lower layers never import higher-level presentation or feature modules. Every subdirectory directly under `Sources/` corresponds to an explicit target declared in `Package.swift`.
