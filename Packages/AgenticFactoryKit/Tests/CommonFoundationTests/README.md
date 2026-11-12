# CommonFoundationTests

Unit test suite verifying `Synchronization.Mutex` concurrency helpers, `SHA-256` canonical digests, rate limiters, and pure byte/duration/token formatters. Runs completely `nonisolated` in milliseconds with zero filesystem side effects. Every utility in `CommonFoundation` must maintain deterministic edge-case coverage here.
