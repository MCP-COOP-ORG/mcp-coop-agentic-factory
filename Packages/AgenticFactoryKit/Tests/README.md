# Tests

Houses fast, hostless modular unit test targets built with modern `Swift Testing` (`@Suite`, `@Test`, `#expect`). Because these targets compile directly against `AgenticFactoryKit` modules without a `TEST_HOST` application bundle, suites execute in milliseconds via `swift test` or Xcode. End-to-end UI automation lives separately in root `UITests/`.
