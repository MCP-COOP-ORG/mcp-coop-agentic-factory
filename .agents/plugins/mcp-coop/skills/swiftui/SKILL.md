---
name: swiftui
description: >-
  Provides production guidelines and architectural patterns for the SwiftUI engine, Observation (@Observable) data flow, AttributeGraph view identity, NavigationStack, and iOS 26 / macOS 26 Tahoe Liquid Glass interfaces. Use this skill when the user asks to design, build, style, refactor, or debug SwiftUI views, screens, layouts, animations, or Liquid Glass components on iOS or macOS.
---

# SwiftUI Engine, Observation & Liquid Glass Architecture (`swiftui`)

Use these production invariants to build high-frame-rate, state-safe **SwiftUI** applications that respect the **AttributeGraph** dependency engine, modern **Observation (`@Observable`)** data flow, and the **Liquid Glass (iOS 26 / macOS 26 Tahoe+)** optical design system.

---

## 1. AttributeGraph, View Identity & Diffing Invariants

SwiftUI's runtime maps view hierarchies into a directed acyclic **AttributeGraph**. Every `View` struct is a lightweight value recipe; SwiftUI preserves `@State`, focus, and transitions strictly through **Structural Identity** (type + branch position) and **Explicit Identity** (`Identifiable` / `.id(_:)`).

- **DO** extract distinct subtrees into separate `View` structs rather than splitting a large `body` into `@ViewBuilder` computed properties or helper methods on the same struct. Separate `View` structs create independent nodes in `AttributeGraph`, allowing SwiftUI to short-circuit child `body` evaluation when child inputs are unchanged.
- **DO** keep leaf `View` structs **POD-friendly (Plain Old Data)** where possible (value properties only, no stored closures) so SwiftUI can compare old and new view structs via fast `memcmp` field inspection. If a hot-path row view requires closures or complex inputs, conform the view to `Equatable` (comparing only rendering-relevant data IDs/values) and apply `.equatable()`.
- **DO** preserve **Structural Identity** by keeping view types stable across state changes. Prefer ternary expressions inside modifiers (`.opacity(isVisible ? 1 : 0)`) over top-level `if / else` branches when toggling visual properties of the same component.
- **DO** use stable, domain-backed `Identifiable` IDs in `ForEach(items)` (`Item.ID`).
- **DON'T** use `AnyView` (erases static type trees and forces runtime graph teardown), `ForEach(items.indices, id: \.self)` on mutable collections (breaks insertions/deletions and corrupts row state), or inline `UUID()` generation inside `body` / computed properties.
- **DON'T** attach `.id(UUID())` or changing `.id(value)` to scroll containers or heavy subtrees as a "force refresh" hack—changing `.id(_:)` destroys the entire view subtree, cancels active `.task` lifecycles, and resets scroll/focus state.

```swift
// GOOD: Isolated AttributeGraph node + POD-friendly value inputs
struct MetricRowView: View, Equatable {
    let title: String
    let formattedValue: String
    let isSelected: Bool
    let onSelect: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.title == rhs.title &&
        lhs.formattedValue == rhs.formattedValue &&
        lhs.isSelected == rhs.isSelected
    }

    var body: some View {
        Button(action: onSelect) {
            HStack {
                Text(title)
                Spacer()
                Text(formattedValue)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
        }
    }
}
```

---

## 2. Fine-Grained Observation (`@Observable`) & State Ownership

Modern SwiftUI uses the **Observation framework (`@Observable`)**, which registers per-property read tracking inside `AttributeGraph` only for the specific stored properties accessed during a view's `body` evaluation.

### Property Wrapper Selection Matrix

| Scenario | Required Declaration | Why (Engine Behavior) |
| :--- | :--- | :--- |
| View-local value state (`Bool`, `String`, struct) | `@State private var isExpanded = false` | Allocates persistent view-scoped storage tied to view identity. Always mark `private`. |
| View creates & owns an `@Observable` reference model | `@State private var model = EditorModel()` | Preserves the reference instance across parent `body` re-evaluations (replaces `@StateObject`). |
| View reads an `@Observable` model passed from parent | `let model: EditorModel` | Zero wrapper overhead; `AttributeGraph` tracks only the properties read inside `body`. |
| View needs two-way `$model.prop` bindings to an `@Observable` | `@Bindable var model: EditorModel` | Synthesizes `Binding<Value>` projections from an `@Observable` reference (can also be declared inline inside `body`: `@Bindable var model = model`). |
| Shared dependency injected via Environment | `@Environment(SessionStore.self) private var session` | Reads an `@Observable` object injected via `.environment(sessionStore)`. |
| Custom `EnvironmentValues` / `FocusedValues` / `ContainerValues` | `@Entry var accentTint: Color = .blue` | Macro that generates `EnvironmentKey` and getter/setter boilerplate automatically. |

- **DO** annotate UI-bound `@Observable` classes with `@MainActor` (unless the target uses Swift 6.2+ default `@MainActor` module isolation) so mutations never hop threads mid-transaction.
- **DO** mark non-UI caches, tasks, or formatters inside an `@Observable` class with `@ObservationIgnored` so internal bookkeeping does not register false `AttributeGraph` dependencies.
- **DON'T** use legacy `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`, or `@EnvironmentObject` in modern SwiftUI code.
- **DON'T** instantiate an `@Observable` object directly in a view's property declaration without `@State` (`var model = MyModel()`), or inside `init` by assigning directly to `@State`—doing so re-allocates a fresh object or gets ignored on every parent redraw.
- **DON'T** pipe high-frequency continuous events (60–120Hz scroll offsets, drag translations, audio meters) into broad `@Observable` model properties read by root views; scope continuous state to leaf views with `@GestureState` / local `@State` or render-thread `.visualEffect`.

```swift
import Observation
import SwiftUI

extension EnvironmentValues {
    @Entry var densityScale: Double = 1.0
}

@MainActor
@Observable
final class DocumentStore {
    var title: String = "Untitled"
    var wordCount: Int = 0
    @ObservationIgnored private var autosaveTask: Task<Void, Never>?
}

struct DocumentHeaderView: View {
    @Bindable var store: DocumentStore
    @Environment(\.densityScale) private var densityScale

    var body: some View {
        VStack(alignment: .leading, spacing: 8 * densityScale) {
            TextField("Document Title", text: $store.title)
                .font(.title2.bold())
            Text("\(store.wordCount) words")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
```

---

## 3. Modern Layout & Geometry Engine (Zero `GeometryReader` Abuse)

`GeometryReader` proposes all remaining space to its children, breaking intrinsic content sizing, and causes layout-state feedback loops when piped through `PreferenceKey` into `@State`.

- **DO** use `.containerRelativeFrame(_:count:span:spacing:alignment:)` to size views proportionally to the nearest scroll view, sheet, or window container.
- **DO** use `.onGeometryChange(for:of:action:)` when you must react to a view's `CGSize` or `CGRect` in state. It transforms the `GeometryProxy` into an `Equatable` value on the layout pass and fires `action` **only** when the extracted value actually changes.
- **DO** use `.visualEffect { content, proxy in ... }` for scroll-driven scale, opacity, blur, or parallax transforms. It executes on the render thread without invalidating `body` or altering layout frames.
- **DO** use `ViewThatFits(in:)` to automatically pick the first child layout that fits available space without wrapping text or clipping, and custom `Layout` protocol types (with `Cache`) for bespoke multi-child arrangements.
- **DON'T** use `UIScreen.main.bounds` (deprecated, broken in multi-window iPadOS/macOS/visionOS) or wrap views in `GeometryReader` merely to read width/height.

```swift
struct AdaptiveCarouselCard: View {
    @State private var cardHeight: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 16) {
                ForEach(0..<10, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 20)
                        .fill(.blue.gradient)
                        .containerRelativeFrame(.horizontal, count: 5, span: 4, spacing: 16)
                        .visualEffect { content, proxy in
                            let minX = proxy.frame(in: .scrollView).minX
                            return content.scaleEffect(max(0.92, 1.0 - abs(minX) / 1200))
                        }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            cardHeight = newHeight
        }
    }
}
```

---

## 4. State-Driven Navigation, Tabs & Cooperative Concurrency

- **DO** drive hierarchical navigation with `NavigationStack(path:)` (or `NavigationSplitView` for multi-column layouts) and value-based `NavigationLink(value:)` paired with `.navigationDestination(for:)`.
- **DO** drive modals with item-bound `.sheet(item:)` / `.fullScreenCover(item:)` / `.popover(item:)` rather than pairing `.sheet(isPresented:)` with a separate optional property.
- **DO** use the type-safe `Tab` API (`Tab("Title", systemImage: "icon", value: .tab)`) inside `TabView(selection:)` with `.tabViewStyle(.sidebarAdaptable)` for automatic iPad/macOS sidebar promotion and `Tab(value: .search, role: .search)` for integrated search tabs.
- **DO** connect card-to-detail transitions using `@Namespace` + `.matchedTransitionSource(id:in:)` on the source view and `.navigationTransition(.zoom(sourceID:in:))` on the destination view.
- **DO** bind async work to view lifecycles via `.task(id:)`, which automatically cancels the previous `Task` when the view disappears or `id` changes.
- **DON'T** use `NavigationView` or eager `NavigationLink(destination:)` (which instantiates destination views for every row upfront before the user taps).
- **DON'T** spawn unstructured `Task { ... }` inside `.onAppear` without storing and cancelling the handle, and **DON'T** run heavy filtering/sorting inside `body`.

```swift
struct CatalogSplitView: View {
    @Namespace private var zoomNamespace
    @State private var selectedTab: AppTab = .explore
    @State private var searchText = ""

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Explore", systemImage: "sparkles", value: .explore) {
                NavigationStack {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 16)]) {
                            ForEach(sampleItems) { item in
                                NavigationLink(value: item) {
                                    ItemTileView(item: item)
                                }
                                .matchedTransitionSource(id: item.id, in: zoomNamespace)
                            }
                        }
                        .padding()
                    }
                    .navigationDestination(for: CatalogItem.self) { item in
                        ItemDetailView(item: item)
                            .navigationTransition(.zoom(sourceID: item.id, in: zoomNamespace))
                    }
                }
            }
            Tab(value: .search, role: .search) {
                NavigationStack {
                    SearchResultsView(query: searchText)
                        .searchable(text: $searchText)
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
```

---

## 5. Liquid Glass Optical Engine & Adaptive Chrome (iOS 26 / macOS 26 Tahoe+)

In **iOS 26 and macOS 26 Tahoe+**, **Liquid Glass** introduces a dynamic optical material that refracts underlying content, reflects environmental highlights, and fluidly morphs between control states.

### 5.1 Architectural Layer Invariant: Control Chrome vs. Content
- **DO** restrict Liquid Glass strictly to the **floating navigation and control layer** (toolbars, tab bars, floating action buttons, segmented pickers, media bottom accessories, transient overlays) that floats **above** content.
- **DO** let standard system containers (`NavigationStack`, `NavigationSplitView`, `TabView`, `.toolbar`, `.searchable`) adopt Liquid Glass automatically before reaching for custom `.glassEffect()` modifiers.
- **DON'T** apply `.glassEffect()` to scrolling content cards, `List` rows, `LazyVStack` cells, tables, or full-screen backgrounds. Stacking glass-on-glass degrades legibility and causes severe GPU backdrop-sampling overdraw.
- **DON'T** apply Liquid Glass unprompted when a project targets older OS baselines without `#available(iOS 26, macOS 26, *)` gating and a material fallback.

### 5.2 `GlassEffectContainer`, Modifier Order & `.interactive()`
- **DO** wrap any group of adjacent or morphing glass views inside `GlassEffectContainer(spacing:)`. The container shares a single GPU backdrop-sampling pass across children and smoothly blends/merges neighboring glass shapes whose edges come within `spacing` points.
- **DO** apply `.glassEffect(_:in:)` **after** layout, sizing, and `.padding()` modifiers so the glass capsule/shape encompasses the padded hit target.
- **DO** prefer system button styles `.buttonStyle(.glass)` and `.buttonStyle(.glassProminent)` (paired with `.tint(_:)`) for standard buttons before hand-rolling `.glassEffect()`.
- **DO** chain `.interactive()` onto `Glass` (`.glassEffect(.regular.interactive(), in: .capsule)`) **only** on controls that accept user taps, gestures, or pointer focus (enables fluid press expansion, bounce, and pointer specular tracking).
- **DO** choose the right `Glass` variant:
  - `.regular`: Default adaptive refractive glass with automatic legibility contrast.
  - `.clear`: High-translucency glass for floating controls over rich media/photos where background visibility is paramount.
  - `.identity`: Conditionally disables the glass effect cleanly without changing view structure (`.glassEffect(isEnabled ? .regular : .identity)`).

### 5.3 Fluid Morphing (`glassEffectID`, `glassEffectUnion`, `glassEffectTransition`)
- **DO** pair `GlassEffectContainer` with `@Namespace` and `.glassEffectID(_:in:)` when controls expand, collapse, or swap across states. Wrapping state changes in `withAnimation(.bouncy)` or `.smooth` morphs the physical glass geometry seamlessly.
- **DO** use `.glassEffectUnion(id:namespace:)` when separate sibling views (e.g., an action button and a dropdown chevron in an `HStack`) should fuse into a single continuous Liquid Glass pill at rest while remaining distinct interactive views.

```swift
struct FloatingCaptureCluster: View {
    @Namespace private var glassNamespace
    @State private var isExpanded = false

    var body: some View {
        GlassEffectContainer(spacing: 16) {
            HStack(spacing: 12) {
                Button {
                    withAnimation(.bouncy(duration: 0.35)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: isExpanded ? "xmark" : "plus")
                        .font(.title3.weight(.semibold))
                        .frame(width: 48, height: 48)
                }
                .glassEffect(.regular.tint(.blue).interactive(), in: .circle)
                .glassEffectID("toggle", in: glassNamespace)

                if isExpanded {
                    ForEach(CaptureAction.allCases) { action in
                        Button(action.title, systemImage: action.icon) {
                            action.perform()
                        }
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .glassEffectID(action.id, in: glassNamespace)
                        .glassEffectTransition(.matchedGeometry)
                    }
                }
            }
        }
    }
}
```

### 5.4 Concentric Geometry, Adaptive Toolbars & Scroll Chrome
- **DO** align nested card and control corners with container bezels using `ConcentricRectangle` / `.rect(corners: .concentric(minimum: 12))` (or `.containerConcentric`) instead of guessing nested fixed corner radii.
- **DO** separate logical groups in iOS 26+ Liquid Glass toolbars using `ToolbarSpacer(.fixed)` or `ToolbarSpacer(.flexible)` inside `.toolbar` so SwiftUI splits the floating glass pill into distinct optical islands.
- **DO** configure content-first scrolling chrome using:
  - `.tabBarMinimizeBehavior(.onScrollDown)` on `TabView` to collapse the floating tab bar during downward scrolling.
  - `.tabViewBottomAccessory { ... }` on `TabView` for persistent mini-players or status bars that automatically dock inline when the tab bar minimizes.
  - `.backgroundExtensionEffect()` on hero imagery/banners so content colors extend seamlessly under translucent sidebars and safe areas.
  - `.scrollEdgeEffectStyle(.soft | .hard, for: .top)` on `ScrollView` / `List` to control feathered vs sharp edge transitions beneath glass toolbars.
- **DO** respect accessibility and backward compatibility: check `@Environment(\.accessibilityReduceTransparency)` when building custom glass chrome, and gate iOS 26 / macOS 26 APIs with `#available(iOS 26, macOS 26, *)` (falling back to `.ultraThinMaterial`) when supporting earlier OS versions.

```swift
struct AdaptiveGlassModifier: ViewModifier {
    var isInteractive: Bool = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            content.glassEffect(
                isInteractive ? .regular.interactive() : .regular,
                in: .rect(corners: .concentric(minimum: 14))
            )
        } else {
            content.background(
                reduceTransparency ? AnyShapeStyle(.background) : AnyShapeStyle(.ultraThinMaterial),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
        }
    }
}
```

---

## 6. Quick Idiom Lookup Table (Legacy -> Modern SwiftUI & Liquid Glass)

| Legacy Pattern (Banned) | Modern SwiftUI & Liquid Glass Idiom |
| :--- | :--- |
| `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject` | `@Observable` class + `@State private var` (owner), `let` (reader), or `@Bindable` (two-way `$`) |
| `@EnvironmentObject var store: Store` | `@Environment(Store.self) private var store` + `.environment(store)` |
| Custom `EnvironmentKey` struct + `extension EnvironmentValues` | `@Entry var myCustomValue: Value = defaultValue` inside `extension EnvironmentValues` |
| `NavigationView` / `NavigationLink(destination:)` | `NavigationStack(path:)` / `NavigationSplitView` + `NavigationLink(value:)` + `.navigationDestination(for:)` |
| `.tabItem { Label("Home", systemImage: "house") }` | `Tab("Home", systemImage: "house", value: .home) { ... }` + `Tab(value: .search, role: .search)` |
| `GeometryReader` + `UIScreen.main.bounds` for sizing | `.containerRelativeFrame(...)` or `ViewThatFits(in:)` |
| `GeometryReader` + `PreferenceKey` for size/scroll tracking | `.onGeometryChange(for:of:action:)` (state) or `.visualEffect { content, proxy in ... }` (render) |
| `.foregroundColor(.secondary)` / `.cornerRadius(12)` | `.foregroundStyle(.secondary)` / `.clipShape(.rect(cornerRadius: 12))` or `.rect(corners: .concentric)` |
| `.onChange(of: value) { newValue in ... }` (1-parameter) | `.onChange(of: value) { oldValue, newValue in ... }` or `.onChange(of: value, initial: true) { ... }` |
| `onAppear { Task { await load() } }` | `.task(id: dependency) { await load() }` (cooperative auto-cancellation) |
| `AnyView` or parent `@ViewBuilder var subview: some View` | Dedicated child `struct Subview: View` (or `@ViewBuilder` generics / `Group` when branching) |
| Custom `.background(.ultraThinMaterial)` blur hacks on iOS 26+ chrome | `GlassEffectContainer` + `.glassEffect(.regular.interactive(), in: ...)` or `.buttonStyle(.glass)` |
| Empty `ToolbarItem` with `Spacer()` to split toolbar pills | `ToolbarSpacer(.fixed)` or `ToolbarSpacer(.flexible)` |
| `struct MyView_Previews: PreviewProvider` | `#Preview { MyView() }` (with `@Previewable @State` when interactive state is needed) |
