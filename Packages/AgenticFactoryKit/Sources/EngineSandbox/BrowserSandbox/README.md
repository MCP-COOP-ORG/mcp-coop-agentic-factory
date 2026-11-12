# EngineSandbox / BrowserSandbox

Houses the hardened ephemeral `WKWebView` controller, `Split-Horizon` network policy (`External Web` vs single-port `Local Dev Preview`), isolated `WKContentWorld` DOM snapshot bridge, and `0o600` download quarantine. Because WebKit mandates main-thread affinity, `WKWebView` controllers here carry explicit `@MainActor` annotations while keeping the rest of `EngineSandbox` `nonisolated`. Visual takeover modals live separately in `FeatureDiagnostics`.
