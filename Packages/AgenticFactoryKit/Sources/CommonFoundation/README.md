# CommonFoundation

Lowest-level `nonisolated` Swift 6 utility target providing domain-agnostic helpers, concurrency primitives, cryptographic digests, and pure formatters. It imports only `Foundation`, `Synchronization`, and `CryptoKit` with zero UI framework or business model coupling. Place reusable low-level building blocks here only when they are shared across multiple engine or domain targets.
