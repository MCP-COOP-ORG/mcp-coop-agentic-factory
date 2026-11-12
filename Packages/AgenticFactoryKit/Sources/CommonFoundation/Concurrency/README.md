# CommonFoundation / Concurrency

Provides safe Swift 6 concurrency utilities built around `Synchronization.Mutex`, token buckets, coalescing task gates, and bounded async execution helpers. All types here are strictly `Sendable` and `nonisolated` without relying on legacy `NSLock` or `@unchecked Sendable` workarounds. Keep domain-specific actor state machines out of this folder.
