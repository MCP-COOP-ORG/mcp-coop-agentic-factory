# Domain / Contracts

Defines `Sendable` protocols and lightweight struct witnesses decoupling consumers from concrete sandbox, runtime, harness, speech, and OS integration implementations. Keeping interfaces here enables parallel compilation of `Engine*` and `Feature*` modules as well as deterministic mocking in unit tests. Concrete implementations must live in their respective `Engine*` or `PlatformServices` targets.
