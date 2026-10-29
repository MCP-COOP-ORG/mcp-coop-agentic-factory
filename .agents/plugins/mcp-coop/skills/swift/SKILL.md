---
name: swift
description: >-
  Provides modern Swift 6.0–6.4+ engineering guidelines, strict concurrency patterns, actor isolation rules, value semantics, and systems idioms. Use this skill when the user asks to write, refactor, debug, or test Swift code, configure SwiftPM Package.swift targets, work with @MainActor, Sendable, Synchronization.Mutex, Span/InlineArray, or write unit tests with Swift Testing (@Test, #expect).
---

# Modern Swift 6+ Concurrency, Value Semantics & Systems Idioms (`swift`)

Use these production patterns to author data-race-free, zero-allocation-aware Swift code targeting **Swift 6.0–6.4+**. Every module must compile cleanly under strict concurrency checking without falling back on legacy Objective-C/GCD idioms or unsafe suppression hacks.

---

## 1. Reference `Package.swift` Baseline (Swift 6.2+ Approachable Concurrency)

Configure targets explicitly for Swift 6 strict data-race safety, module encapsulation (`InternalImportsByDefault`), explicit existentials (`ExistentialAny`), and caller-affinity async execution (`NonisolatedNonsendingByDefault`):

```swift
// swift-tools-version: 6.2
import PackageDescription

let sharedSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .strictMemorySafety()
]

let package = Package(
    name: "CoreEngine",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "CoreEngine", targets: ["CoreEngine"])
    ],
    targets: [
        .target(name: "CoreEngine", swiftSettings: sharedSwiftSettings),
        // For UI-bound targets, default unannotated declarations to @MainActor (SE-0466):
        // .target(name: "AppFeature", swiftSettings: sharedSwiftSettings + [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "CoreEngineTests", dependencies: ["CoreEngine"], swiftSettings: sharedSwiftSettings)
    ]
)
```

- **DO** use access-level imports (`public import`, `package import`, `internal import`) so implementation-detail dependencies never leak into your public module interface.
- **DON'T** omit `ExistentialAny` or sprinkle `@preconcurrency import` across first-party modules.

---

## 2. Actor Isolation, Reentrancy & Execution Affinity

### 2.1 No Stateless Actors & Explicit `@concurrent` Offloading
- **WHY**: Actors protect **mutable state** via serial mailbox execution. Wrapping a stateless network client or JSON parser in an `actor` creates a serial bottleneck and unnecessary executor hops.
- **DO** keep stateless services as `Sendable` value types (`struct`). Under `NonisolatedNonsendingByDefault` (SE-0461), `nonisolated async` methods inherit the caller's actor without hopping threads. Mark heavy CPU-bound functions with `@concurrent` to explicitly hop to the global concurrent pool:

```swift
public struct PayloadProcessor: Sendable {
    public init() {}

    // Stays on caller's executor (e.g. @MainActor) — no thread hop, no spurious Sendable copy
    public nonisolated(nonsending) func orchestrate(_ buffer: [UInt8]) async throws -> Digest {
        let digest = try await computeHeavyHash(buffer)
        return digest
    }

    // Explicitly hops off the caller's actor onto the global cooperative thread pool
    @concurrent
    public func computeHeavyHash(_ bytes: [UInt8]) async throws -> Digest {
        try Task.checkCancellation()
        return Digest.sha256(bytes)
    }
}
```

### 2.2 Guarding Against Actor Reentrancy (Invariants Across `await`)
- **WHY**: Actors are **reentrant**—not mutexes. Every `await` suspends the current function and allows other tasks in the actor's mailbox to execute and mutate state before the `await` resumes.
- **DO** mutate state synchronously *before* or *after* suspension points, re-verify preconditions after every `await`, and coalesce in-flight work using an explicit state enum to prevent duplicate network calls ("cache stampede"):

```swift
public actor TokenVault {
    private enum State {
        case idle
        case refreshing(Task<AuthToken, any Error>)
        case valid(AuthToken)
    }

    private var state: State = .idle
    private let refreshClient: @Sendable () async throws -> AuthToken

    public init(refreshClient: @escaping @Sendable () async throws -> AuthToken) {
        self.refreshClient = refreshClient
    }

    public func validToken() async throws -> AuthToken {
        switch state {
        case .valid(let token) where !token.isExpired:
            return token
        case .refreshing(let inFlightTask):
            return try await inFlightTask.value
        case .idle, .valid:
            let task = Task { try await refreshClient() }
            state = .refreshing(task) // Commit state BEFORE suspending at 'await'
            do {
                let token = try await task.value
                state = .valid(token) // Re-verify / update state after suspension
                return token
            } catch {
                state = .idle
                throw error
            }
        }
    }
}
```

### 2.3 Synchronous Lock-Based State (`Synchronization.Mutex` Over Actors)
- **WHY**: When state access is purely synchronous (counters, in-memory caches, metrics, synchronous protocol requirements), an `actor` forces every caller to become `async`. `NSLock` + `@unchecked Sendable` bypasses compiler verification.
- **DO** use `Mutex<Value>` from the standard `Synchronization` module. It is `~Copyable`, zero-allocation, compiler-checked, and supports `sending` transfers and `typed throws`:

```swift
import Synchronization

public final class RateLimiter: Sendable {
    private struct Bucket: ~Copyable {
        var tokens: Int
        var lastRefill: ContinuousClock.Instant
    }

    private let state: Mutex<Bucket>

    public init(maxTokens: Int) {
        self.state = Mutex(Bucket(tokens: maxTokens, lastRefill: .now))
    }

    public func tryAcquire(cost: Int = 1) throws(RateLimitError) {
        try state.withLock { bucket throws(RateLimitError) in
            guard bucket.tokens >= cost else {
                throw .exhausted(available: bucket.tokens)
            }
            bucket.tokens -= cost
        }
    }
}
```

- **DON'T** use `@unchecked Sendable` or `nonisolated(unsafe)` to silence compiler diagnostics unless wrapping a proven thread-safe C/OS primitive with an inline safety proof comment.
- **DON'T** scatter `await MainActor.run { ... }` inside business logic. Annotate UI-bound types (`@MainActor @Observable final class ViewModel`) at the declaration site so isolation is enforced statically.

---

## 3. Structured Concurrency, Streams & Cancellation Hygiene

### 3.1 Bounded Parallelism (`ThrowingDiscardingTaskGroup` & `async let`)
- **WHY**: Unstructured `Task { ... }` detaches error propagation and automatic cancellation from the parent scope. Spawning thousands of child tasks in an unbounded `withTaskGroup` causes cooperative thread-pool starvation and memory spikes.
- **DO** use `async let` for fixed tuple concurrency, `withThrowingDiscardingTaskGroup` for long-running service loops (automatically reaps completed child task memory), and bound concurrency with a sliding window for batch jobs:

```swift
public func processBatch<Item: Sendable, Output: Sendable>(
    _ items: [Item],
    maxConcurrency: Int = 8,
    work: @escaping @Sendable (Item) async throws -> Output
) async throws -> [Output] {
    try await withThrowingTaskGroup(of: (Int, Output).self) { group in
        var iterator = items.enumerated().makeIterator()
        var results = Array<Output?>(repeating: nil, count: items.count)

        for _ in 0..<min(maxConcurrency, items.count) {
            if let (index, item) = iterator.next() {
                group.addTask { (index, try await work(item)) }
            }
        }

        while let (index, output) = try await group.next() {
            results[index] = output
            if let (nextIndex, nextItem) = iterator.next() {
                group.addTask { (nextIndex, try await work(nextItem)) }
            }
        }

        return results.compactMap { $0 }
    }
}
```

### 3.2 Leak-Free `AsyncStream` & Shielded Teardown (`withTaskCancellationShield`)
- **WHY**: Capturing `self` strongly inside an `AsyncStream` builder or forgetting `continuation.onTermination` leaks background tasks and observers permanently when a consumer breaks out of `for await`. Conversely, when a task is cancelled, critical async cleanup inside `defer` or `onTermination` will immediately fail if it checks `Task.isCancelled`.
- **DO** wire `continuation.onTermination` as `@Sendable`, specify an explicit `bufferingPolicy`, and wrap critical async teardown in `withTaskCancellationShield` (Swift 6.4+):

```swift
public func observeEvents(
    from source: some EventSource
) -> AsyncStream<DomainEvent> {
    AsyncStream(bufferingPolicy: .bufferingNewest(64)) { continuation in
        let token = source.subscribe { event in
            continuation.yield(event)
        }

        continuation.onTermination = { @Sendable _ in
            Task {
                await withTaskCancellationShield {
                    await source.unsubscribe(token)
                }
            }
        }
    }
}
```

---

## 4. Value Semantics, Zero-Overhead DI & Memory Performance

### 4.1 Static Polymorphism (`some` Over `any`) & Struct Witnesses
- **WHY**: `any Protocol` wraps values in a 24-byte existential container (heap-allocating larger structs), inhibits inlining, and dispatches through a Protocol Witness Table (PWT). Single-implementation protocols also create rigid mocking boilerplate under strict `Sendable` rules.
- **DO** use `some Protocol` for function parameters and return types so the compiler specializes generics and dispatches statically.
- **DO** model volatile I/O dependencies as `Sendable` **Struct Witnesses** (structs of `@Sendable` closures) instead of bloated protocol hierarchies:

```swift
public struct UserRepository: Sendable {
    public var fetchById: @Sendable (UserID) async throws(RepoError) -> User
    public var save: @Sendable (User) async throws(RepoError) -> Void

    public init(
        fetchById: @escaping @Sendable (UserID) async throws(RepoError) -> User,
        save: @escaping @Sendable (User) async throws(RepoError) -> Void
    ) {
        self.fetchById = fetchById
        self.save = save
    }
}

extension UserRepository {
    public static func stub(user: User) -> Self {
        Self(fetchById: { _ in user }, save: { _ in })
    }
}
```

### 4.2 Typed Throws (`throws(Failure)`) & Exhaustive Domain Errors
- **WHY**: Untyped `throws` erases errors to `any Error`, forcing callers to write catch-all fallback branches and heap-box error values in existential containers.
- **DO** use `throws(SpecificError)` on domain policies, parsers, and bounded adapters where the error set is closed and part of the contract:

```swift
public enum ParseError: Error, Sendable, Equatable {
    case emptyInput
    case invalidHeader(byte: UInt8)
}

public func parseHeader(_ bytes: Span<UInt8>) throws(ParseError) -> UInt8 {
    guard !bytes.isEmpty else { throw .emptyInput }
    let magic = bytes[0]
    guard magic == 0x7F else { throw .invalidHeader(byte: magic) }
    return magic
}
```

### 4.3 Safe Zero-Copy Memory (`Span`, `InlineArray`, `~Copyable`)
- **WHY**: Passing `Array<UInt8>` slices or using `withUnsafeBytes` risks heap allocations or escaping dangling pointers.
- **DO** accept `Span<Element>` (Swift 6.2+) as the universal, lifetime-checked (`~Escapable`), zero-allocation read view over contiguous memory (`Array`, `InlineArray`, `UnsafeBufferPointer`).
- **DO** use `InlineArray<N, Element>` (`[4 of UInt8]`) for fixed-size stack/inline buffers instead of heap-allocated `[Element]`.
- **DO** mark unique resource handles (file descriptors, sockets, transactions) as `~Copyable` with `consuming` finalizers and a `deinit` fallback to make double-close bugs unrepresentable at compile time:

```swift
public struct ScopedFileDescriptor: ~Copyable, Sendable {
    private var rawFD: Int32

    public init(rawFD: Int32) {
        self.rawFD = rawFD
    }

    public borrowing func readHeader(into buffer: inout MutableSpan<UInt8>) throws {
        _ = buffer.withUnsafeMutableBytes { ptr in
            Darwin.read(rawFD, ptr.baseAddress, ptr.count)
        }
    }

    public consuming func close() throws {
        let fd = self.rawFD
        discard self
        if Darwin.close(fd) != 0 { throw POSIXError(.EIO) }
    }

    deinit {
        if rawFD >= 0 { _ = Darwin.close(rawFD) }
    }
}
```

---

## 5. Modern Verification with `Swift Testing` (`import Testing`)

- **WHY**: Legacy `XCTest` relies on reference-type `XCTestCase` subclasses (which share mutable properties across tests if not reset), verbose `XCTAssertEqual` macros, and fragile `XCTestExpectation` timers.
- **DO** write all new unit and integration tests using `import Testing` with value-type `@Suite struct` (providing fresh instance isolation per test), `#expect(...)`, `try #require(...)`, parameterized `@Test(arguments:)`, and `await confirmation(...)`:

```swift
import Testing
@testable import CoreEngine

@Suite("RateLimiter Token Bucket Policy")
struct RateLimiterTests {
    @Test("Allows bursts up to capacity and rejects excess", arguments: [1, 3, 5])
    func burstCapacity(capacity: Int) throws {
        let limiter = RateLimiter(maxTokens: capacity)

        for _ in 0..<capacity {
            #expect(throws: Never.self) {
                try limiter.tryAcquire(cost: 1)
            }
        }

        #expect(throws: RateLimitError.exhausted(available: 0)) {\n            try limiter.tryAcquire(cost: 1)
        }
    }

    @Test("Unwraps required state and confirms async event emission")
    func eventStreamDelivery() async throws {
        let rawConfig: [String: String] = ["endpoint": "https://api.example.com"]
        let endpoint = try #require(rawConfig["endpoint"])
        #expect(endpoint.hasPrefix("https://"))

        await confirmation("Receives exactly 1 heartbeat", expectedCount: 1) { confirm in
            confirm()
        }
    }
}
```

---

## 6. Quick Idiom Lookup Table (Legacy Banned -> Modern Swift 6+ Idiom)

| Legacy Pattern (Banned) | Modern Swift 6+ Idiom |
| :--- | :--- |
| `DispatchQueue.main.async { ... }` / `MainActor.run { ... }` | `@MainActor` type/function isolation or `.defaultIsolation(MainActor.self)` |
| `DispatchQueue.global().async` / stateless `actor` | `@concurrent func work() async` + structured `TaskGroup` / `async let` |
| `NSLock` / `os_unfair_lock` + `@unchecked Sendable` | `Synchronization.Mutex<Value>` / `Atomic<Value>` (safe `Sendable`) |
| `nonisolated(unsafe)` / `@unchecked Sendable` hacks | Region-based isolation (`sending` parameters), `actor`, or `Mutex<T>` |
| `ObservableObject` + `@Published` + `@StateObject` | `@Observable` macro + `@State` / `@Bindable` (`Observation` framework) |
| `func fetch(completion: @escaping (Result<T, Error>) -> Void)` | `func fetch() async throws(DomainError) -> T` (or `withCheckedThrowingContinuation` wrapper) |
| `Task.sleep(nanoseconds: 500_000_000)` | `try await Task.sleep(for: .milliseconds(500))` (`Duration` + `ContinuousClock`) |
| `Date()` elapsed time math (`timeIntervalSinceNow`) | `ContinuousClock.now` / `SuspendingClock` monotonic `Duration` measurement |
| `withUnsafeBytes` / `UnsafeBufferPointer` for slicing | `Span<Element>` / `RawSpan` / `MutableSpan<Element>` (lifetime-bound, safe) |
| Heap-allocated fixed buffers (`Array(repeating: 0, count: 16)`) | `InlineArray<16, UInt8>` (`[16 of UInt8]`) inline stack/struct storage |
| `any Protocol` in parameters / single-impl mock protocols | `some Protocol` (static specialization) or `Sendable` Struct Witnesses |
| `XCTestCase` subclass, `XCTAssertEqual`, `XCTUnwrap`, `XCTestExpectation` | `import Testing`: `@Suite struct`, `@Test(arguments:)`, `#expect`, `try #require`, `confirmation` |
