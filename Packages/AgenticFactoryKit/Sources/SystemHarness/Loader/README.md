# SystemHarness / Loader

Implements `Sendable` loaders and schema decoders that read and validate bundled prompt templates and JSON manifests from `Bundle.module`. Loaders fail fast with typed `Domain` errors if a bundled resource is missing or malformed. No filesystem scanning of external user directories should occur here.
