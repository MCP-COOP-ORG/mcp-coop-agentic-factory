# UITests

Hosts end-to-end `XCUITest` automation suites targeting the compiled `MCP Coop Agentic Factory.app` bundle. Tests interact exclusively through stable selectors from `DesignSystem/Accessibility` (`AppAccessibilityIDs`) and deterministic launch flags so suites stay 100% locale-independent. Keep unit-testable domain and store logic in `Packages/AgenticFactoryKit/Tests/` so `UITests` remain focused on critical user flows.
