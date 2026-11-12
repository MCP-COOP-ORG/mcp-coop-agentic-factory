# DesignSystem / AppKitBridges

Encapsulates reusable `NSViewRepresentable` AppKit capsules where native macOS controls outperform pure SwiftUI, such as reliable `NSCursor`/hover tracking, rich `NSTextView` prompt editors with inline `@mention` chips, and `NSWindow` titlebar traffic-light positioning. Each bridge strips recursive `NSHostingView` intrinsic-size loops and exposes a clean SwiftUI modifier or view API. Heavy third-party views (`SwiftTerm`, `STTextView`) stay isolated in their dedicated feature targets.
