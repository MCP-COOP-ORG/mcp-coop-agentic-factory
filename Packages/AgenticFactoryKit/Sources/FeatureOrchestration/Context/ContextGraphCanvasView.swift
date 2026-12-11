// ABOUTME: FeatureOrchestration/Context/ContextGraphCanvasView.swift
// ROLE: Интерактивный канвас карты контекста с жестами pan/zoom/drag, плавным Fly-to-Node, дебаунсом наведения и связкой с ContextGraphLayoutEngine.
// BOUNDARIES: Чистый SwiftUI View поверх ContextGraphLayoutEngine и ContextGraphCanvasRenderer без импортов Engine*.
// CONTEXT: Основной интерактивный слой ContextGraphWidget, управляющий камерой, hit-testing и постоянным Pin узлов.

internal import AppKit
import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Команда программного управления камерой и закреплением узлов канваса.
enum ContextGraphCameraAction: Equatable {
    case zoomIn
    case zoomOut
    case fitToScreen
    case flyToNode(String)
    case togglePin(String)
}

/// Запрос команды камеры с уникальным токеном для реакции через `.onChange`.
struct ContextGraphCameraCommand: Equatable {
    let id: UUID
    let action: ContextGraphCameraAction

    init(action: ContextGraphCameraAction) {
        self.id = UUID()
        self.action = action
    }
}

/// Данные наведения на узел с экранными координатами для тултипа.
struct ContextGraphHoverTarget: Equatable {
    let nodeID: String
    let screenPoint: CGPoint
    let nodeRadius: CGFloat
}

/// Изолированный наблюдаемый контейнер высокочастотных координат hover/popover для исключения ререндера оверлеев.
@MainActor
@Observable
final class ContextGraphInteractionOverlayState {
    var hoveredTarget: ContextGraphHoverTarget?
    var selectedNodeScreenPoint: CGPoint?
    var viewportSize: CGSize = .zero
}

// MARK: - SwiftUI Канвас карты контекста

struct ContextGraphCanvasView: View {
    private enum Tokens {
        static let minZoom: CGFloat = 0.22
        static let maxZoom: CGFloat = 3.2
        static let zoomStepMultiplier: CGFloat = 1.28
        static let flyToMinZoom: CGFloat = 1.05
        static let fitPadding: CGFloat = 56
        static let hitTestPadding: CGFloat = 7.0
        static let dragActivationThreshold: CGFloat = 6.0
        static let dragMinimumDistance: CGFloat = 3.0
        static let hoverDebounceMilliseconds = 200
        static let hoverDebounceDuration: Duration = .milliseconds(hoverDebounceMilliseconds)
        static let centerFraction: CGFloat = DSControlMetrics.unitCenterFraction
        static let scrollZoomSensitivity: CGFloat = 0.015
    }

    @Environment(\.theme) private var theme

    let scene: ContextGraphProjectedScene
    let lens: ContextGraphLensMode
    @Binding var selectedNodeID: String?
    let overlayState: ContextGraphInteractionOverlayState
    @Binding var pinnedNodeIDs: Set<String>
    let nodeOverlaysByID: [String: ContextGraphNodeSteeringOverlay]
    let cameraCommand: ContextGraphCameraCommand?

    @State private var layout = ContextGraphLayoutEngine()
    @State private var zoom: CGFloat = 1.0
    @State private var gestureBaseZoom: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var gestureBasePan: CGSize = .zero
    @State private var draggedNodeID: String?
    @State private var viewportSize: CGSize = .zero
    @State private var hoverDebounceTask: Task<Void, Never>?
    @State private var pendingHoverNodeID: String?
    @State private var isShowingPointerCursor = false

    var body: some View {
        let activeFocusID = selectedNodeID ?? overlayState.hoveredTarget?.nodeID
        let activeNeighbors = activeFocusID.map { scene.highlightedNeighborIDs(for: $0) } ?? []

        AnimatedContextGraphCanvas(
            scene: scene,
            lens: lens,
            theme: theme,
            positions: layout.positions,
            pinnedNodeIDs: layout.pinnedNodeIDs,
            nodeOverlaysByID: nodeOverlaysByID,
            activeFocusID: activeFocusID,
            activeNeighbors: activeNeighbors,
            zoom: zoom,
            panWidth: panOffset.width,
            panHeight: panOffset.height
        )
        .background {
            ContextGraphScrollWheelMonitor { event in
                handleTrackpadEvent(event)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphCanvas)
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { newSize in
            viewportSize = newSize
            overlayState.viewportSize = newSize
            updateSelectedScreenPoint()
        }
        .onAppear {
            layout.sync(scene: scene)
            pinnedNodeIDs = layout.pinnedNodeIDs
        }
        .onDisappear {
            layout.stop()
            hoverDebounceTask?.cancel()
            pendingHoverNodeID = nil
            updatePointerCursor(isHoveringNode: false)
        }
        .onChange(of: scene) { _, newScene in
            layout.sync(scene: newScene)
            pinnedNodeIDs = layout.pinnedNodeIDs
            updateSelectedScreenPoint()
        }
        .onChange(of: selectedNodeID) { _, _ in
            if selectedNodeID != nil {
                hoverDebounceTask?.cancel()
                pendingHoverNodeID = nil
                overlayState.hoveredTarget = nil
            }
            updateSelectedScreenPoint()
        }
        .onChange(of: cameraCommand) { _, command in
            guard let command else { return }
            applyCameraCommand(command.action)
        }
        .onContinuousHover { phase in
            handleHover(phase)
        }
        .gesture(dragOrPanGesture)
        .onTapGesture { location in
            hoverDebounceTask?.cancel()
            pendingHoverNodeID = nil
            updatePointerCursor(isHoveringNode: false)
            if let hit = hitTestNode(at: location) {
                selectedNodeID = hit.node.id
                overlayState.hoveredTarget = nil
                updateSelectedScreenPoint()
            } else {
                selectedNodeID = nil
                overlayState.selectedNodeScreenPoint = nil
            }
        }
    }

    // MARK: - Жесты и камера

    private var dragOrPanGesture: some Gesture {
        DragGesture(minimumDistance: Tokens.dragMinimumDistance)
            .onChanged { value in
                if let draggingID = draggedNodeID {
                    layout.updateDrag(nodeID: draggingID, to: screenToWorld(value.location, in: viewportSize))
                    updateSelectedScreenPoint()
                    return
                }
                if value.translation.width == 0, value.translation.height == 0 {
                    return
                }
                if abs(value.translation.width) < Tokens.dragActivationThreshold,
                   abs(value.translation.height) < Tokens.dragActivationThreshold,
                   let hit = hitTestNode(at: value.startLocation) {
                    draggedNodeID = hit.node.id
                    hoverDebounceTask?.cancel()
                    pendingHoverNodeID = nil
                    overlayState.hoveredTarget = nil
                    updatePointerCursor(isHoveringNode: false)
                    layout.beginDrag(nodeID: hit.node.id, to: screenToWorld(value.location, in: viewportSize))
                    return
                }
                panOffset = CGSize(
                    width: gestureBasePan.width + value.translation.width,
                    height: gestureBasePan.height + value.translation.height
                )
                updateSelectedScreenPoint()
            }
            .onEnded { _ in
                if draggedNodeID != nil {
                    draggedNodeID = nil
                    layout.endDrag()
                } else {
                    gestureBasePan = panOffset
                }
                updateSelectedScreenPoint()
            }
    }

    private func handleHover(_ phase: HoverPhase) {
        switch phase {
        case .ended:
            hoverDebounceTask?.cancel()
            pendingHoverNodeID = nil
            overlayState.hoveredTarget = nil
            updatePointerCursor(isHoveringNode: false)
        case let .active(location):
            let hit = hitTestNode(at: location)
            updatePointerCursor(isHoveringNode: hit != nil && draggedNodeID == nil)

            guard selectedNodeID == nil,
                  draggedNodeID == nil,
                  let hit,
                  let worldPos = layout.positions[hit.node.id] else {
                hoverDebounceTask?.cancel()
                pendingHoverNodeID = nil
                overlayState.hoveredTarget = nil
                return
            }

            if overlayState.hoveredTarget?.nodeID == hit.node.id || pendingHoverNodeID == hit.node.id {
                return
            }

            hoverDebounceTask?.cancel()
            pendingHoverNodeID = hit.node.id
            let screenPos = worldToScreen(worldPos, in: viewportSize)
            let radius = ContextGraphCanvasRenderer.nodeRadius(for: hit)
            hoverDebounceTask = Task {
                try? await Task.sleep(for: Tokens.hoverDebounceDuration)
                guard !Task.isCancelled else { return }
                overlayState.hoveredTarget = ContextGraphHoverTarget(
                    nodeID: hit.node.id,
                    screenPoint: screenPos,
                    nodeRadius: radius
                )
            }
        }
    }

    private func updatePointerCursor(isHoveringNode: Bool) {
        guard isHoveringNode != isShowingPointerCursor else { return }
        isShowingPointerCursor = isHoveringNode
        if isHoveringNode {
            NSCursor.pointingHand.push()
        } else {
            NSCursor.pop()
        }
    }

    private func applyCameraCommand(_ action: ContextGraphCameraAction) {
        switch action {
        case let .togglePin(nodeID):
            layout.togglePin(nodeID: nodeID)
            pinnedNodeIDs = layout.pinnedNodeIDs
            return
        case .zoomIn, .zoomOut, .fitToScreen, .flyToNode:
            break
        }

        withAnimation(DSAnimation.panelSpring) {
            switch action {
            case .zoomIn:
                zoom = clampedZoom(zoom * Tokens.zoomStepMultiplier)
                gestureBaseZoom = zoom
            case .zoomOut:
                zoom = clampedZoom(zoom / Tokens.zoomStepMultiplier)
                gestureBaseZoom = zoom
            case .fitToScreen:
                fitGraphToViewport()
            case let .flyToNode(nodeID):
                flyCamera(to: nodeID)
            case .togglePin:
                break
            }
        }
        updateSelectedScreenPoint()
    }

    private func fitGraphToViewport() {
        guard viewportSize.width > 0,
              viewportSize.height > 0,
              let bounds = layout.boundingRect(padding: Tokens.fitPadding) else {
            zoom = 1.0
            panOffset = .zero
            gestureBaseZoom = 1.0
            gestureBasePan = .zero
            return
        }
        let scaleX = viewportSize.width / bounds.width
        let scaleY = viewportSize.height / bounds.height
        let fittedZoom = clampedZoom(min(scaleX, scaleY))
        zoom = fittedZoom
        gestureBaseZoom = fittedZoom
        panOffset = CGSize(
            width: -bounds.midX * fittedZoom,
            height: -bounds.midY * fittedZoom
        )
        gestureBasePan = panOffset
    }

    private func flyCamera(to nodeID: String) {
        guard let worldPos = layout.positions[nodeID] else { return }
        let targetZoom = clampedZoom(max(zoom, Tokens.flyToMinZoom))
        zoom = targetZoom
        gestureBaseZoom = targetZoom
        panOffset = CGSize(
            width: -worldPos.x * targetZoom,
            height: -worldPos.y * targetZoom
        )
        gestureBasePan = panOffset
    }

    // MARK: - Координаты и hit-testing

    private func worldToScreen(_ world: CGPoint, in size: CGSize) -> CGPoint {
        ContextGraphCanvasRenderer.worldToScreen(world, in: size, zoom: zoom, panOffset: panOffset)
    }

    private func screenToWorld(_ screen: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: (screen.x - size.width * Tokens.centerFraction - panOffset.width) / zoom,
            y: (screen.y - size.height * Tokens.centerFraction - panOffset.height) / zoom
        )
    }

    private func hitTestNode(at screenPoint: CGPoint) -> ContextGraphProjectedNode? {
        for projected in scene.visibleNodes.reversed() {
            guard !projected.isDimmed, let worldPos = layout.positions[projected.id] else { continue }
            let nodeScreen = worldToScreen(worldPos, in: viewportSize)
            let radius = ContextGraphCanvasRenderer.nodeRadius(for: projected) + Tokens.hitTestPadding
            if hypot(screenPoint.x - nodeScreen.x, screenPoint.y - nodeScreen.y) <= radius {
                return projected
            }
        }
        return nil
    }

    private func handleTrackpadEvent(_ event: NSEvent) -> Bool {
        if event.type == .magnify {
            zoom = clampedZoom(zoom * (1.0 + event.magnification))
            gestureBaseZoom = zoom
            updateSelectedScreenPoint()
            return true
        }

        guard event.type == .scrollWheel else { return false }

        if event.hasPreciseScrollingDeltas, !event.modifierFlags.contains(.command) {
            guard event.scrollingDeltaX != 0 || event.scrollingDeltaY != 0 else {
                return false
            }
            panOffset = CGSize(
                width: panOffset.width + event.scrollingDeltaX,
                height: panOffset.height + event.scrollingDeltaY
            )
            gestureBasePan = panOffset
            updateSelectedScreenPoint()
            return true
        }

        let delta = event.scrollingDeltaY
        guard delta != 0 else { return false }
        let factor = exp(delta * Tokens.scrollZoomSensitivity)
        zoom = clampedZoom(zoom * factor)
        gestureBaseZoom = zoom
        updateSelectedScreenPoint()
        return true
    }

    private func updateSelectedScreenPoint() {
        guard let selectedNodeID, let worldPos = layout.positions[selectedNodeID] else {
            overlayState.selectedNodeScreenPoint = nil
            return
        }
        overlayState.selectedNodeScreenPoint = worldToScreen(worldPos, in: viewportSize)
    }

    private func clampedZoom(_ value: CGFloat) -> CGFloat {
        min(Tokens.maxZoom, max(Tokens.minZoom, value))
    }
}

private struct AnimatedContextGraphCanvas: View, Animatable {
    let scene: ContextGraphProjectedScene
    let lens: ContextGraphLensMode
    let theme: ThemePalette
    let positions: [String: CGPoint]
    let pinnedNodeIDs: Set<String>
    let nodeOverlaysByID: [String: ContextGraphNodeSteeringOverlay]
    let activeFocusID: String?
    let activeNeighbors: Set<String>

    var zoom: CGFloat
    var panWidth: CGFloat
    var panHeight: CGFloat

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get {
            AnimatablePair(zoom, AnimatablePair(panWidth, panHeight))
        }
        set {
            zoom = newValue.first
            panWidth = newValue.second.first
            panHeight = newValue.second.second
        }
    }

    var body: some View {
        let renderer = ContextGraphCanvasRenderer(
            scene: scene,
            lens: lens,
            theme: theme,
            positions: positions,
            pinnedNodeIDs: pinnedNodeIDs,
            nodeOverlaysByID: nodeOverlaysByID,
            zoom: zoom,
            panOffset: CGSize(width: panWidth, height: panHeight)
        )
        Canvas { context, size in
            renderer.render(
                in: &context,
                size: size,
                activeFocusID: activeFocusID,
                activeNeighbors: activeNeighbors
            )
        }
    }
}
