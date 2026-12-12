// ABOUTME: FeatureOrchestration/Context/ContextGraphWidget.swift
// ROLE: Корневой хост-композитор интерактивной карты контекста «Context Graph Mission Map».
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore, SettingsStore и PromptComposerStore; без прямого файлового I/O.
// CONTEXT: Объединяет канвас графа, верхний левый статус-оверлей, тултип наведения, поповер паспорта узла и правый нижний контроллер.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Отображает интерактивную карту `.context/` v3.0 в стиле Obsidian с прогрессивным раскрытием деталей.
package struct ContextGraphWidget: View {
    private enum Tokens {
        static let untrackedPopoverMaxHeight: CGFloat = 220
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(AppWorkspaceContext.self) private var workspaceContext: AppWorkspaceContext?
    @Environment(DiagnosticsStore.self) private var diagnosticsStore: DiagnosticsStore?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var selectedNodeID: String?
    @State private var overlayState = ContextGraphInteractionOverlayState()
    @State private var pinnedNodeIDs: Set<String> = []
    @State private var cameraCommand: ContextGraphCameraCommand?
    @State private var isUntrackedPopoverPresented = false

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        Group {
            if let graph = orchestrationStore.contextGraph, !graph.isEmpty {
                graphContent(graph: graph)
            } else {
                emptyGraphView
            }
        }
        .onChange(of: orchestrationStore.activeSessionID) { _, _ in
            selectedNodeID = nil
            overlayState.selectedNodeScreenPoint = nil
            overlayState.hoveredTarget = nil
            pinnedNodeIDs.removeAll()
            isUntrackedPopoverPresented = false
        }
        .onChange(of: orchestrationStore.contextGraphViewportResetToken) { _, _ in
            selectedNodeID = nil
            overlayState.selectedNodeScreenPoint = nil
            overlayState.hoveredTarget = nil
            pinnedNodeIDs.removeAll()
            isUntrackedPopoverPresented = false
            cameraCommand = ContextGraphCameraCommand(action: .fitToScreen)
        }
        .onChange(of: orchestrationStore.contextGraphState.cameraShortcutCommand) { _, command in
            guard let command else { return }
            switch command.kind {
            case .zoomIn:
                cameraCommand = ContextGraphCameraCommand(action: .zoomIn)
            case .zoomOut:
                cameraCommand = ContextGraphCameraCommand(action: .zoomOut)
            case .fitToScreen:
                cameraCommand = ContextGraphCameraCommand(action: .fitToScreen)
            }
        }
    }

    private func graphContent(graph: ContextGraphSnapshot) -> some View {
        let scene = orchestrationStore.projectedContextGraph
        let steeringScope = workspaceContext?.steeringScope(for: workspaceContext?.selectedSessionID) ?? .empty
        let nodeOverlaysByID = ContextGraphProjectionEngine.projectOverlays(
            for: scene,
            in: graph,
            steeringScope: steeringScope,
            activeAgentsByNodeID: buildActiveAgentsByNodeID(),
            handoffTouchCountByNodeID: buildHandoffTouchCountByNodeID(graph: graph)
        )
        return ZStack {
            canvasView(scene: scene, nodeOverlaysByID: nodeOverlaysByID)

            if scene.visibleNodes.isEmpty {
                filteredEmptyState
            }

            topLeftOverlay(scene: scene, graph: graph)

            ContextGraphHoverOverlayView(
                scene: scene,
                selectedNodeID: selectedNodeID,
                overlayState: overlayState
            )

            ContextGraphSelectionPopoverHostView(
                scene: scene,
                graph: graph,
                nodeOverlaysByID: nodeOverlaysByID,
                selectedNodeID: $selectedNodeID,
                overlayState: overlayState,
                pinnedNodeIDs: pinnedNodeIDs,
                onTogglePin: { nodeID in
                    cameraCommand = ContextGraphCameraCommand(action: .togglePin(nodeID))
                },
                onFlyToNode: { targetID in
                    cameraCommand = ContextGraphCameraCommand(action: .flyToNode(targetID))
                }
            )

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    ContextGraphCanvasMiniBarView { action in
                        cameraCommand = ContextGraphCameraCommand(action: action)
                    }
                }
            }
            .padding(DSSpacing.lg)
        }
        .onChange(of: scene.visibleNodes.map(\.id)) { _, visibleIDs in
            if let selectedNodeID, !visibleIDs.contains(selectedNodeID) {
                self.selectedNodeID = nil
                overlayState.selectedNodeScreenPoint = nil
            }
        }
    }

    private var emptyGraphView: some View {
        DSEmptyState(
            systemImage: AppSymbols.contextGraph,
            title: AppStrings.Orchestration.contextEmptyTitle(manager: languageManager),
            subtitle: AppStrings.Orchestration.contextEmptySubtitle(manager: languageManager),
            actionTitle: AppStrings.Orchestration.contextRefreshButton(manager: languageManager),
            onAction: {
                Task {
                    await orchestrationStore.refreshContextGraph()
                }
            }
        )
    }

    // MARK: - Верхний левый статус-оверлей

    private func canvasView(
        scene: ContextGraphProjectedScene,
        nodeOverlaysByID: [String: ContextGraphNodeSteeringOverlay]
    ) -> some View {
        ContextGraphCanvasView(
            scene: scene,
            lens: orchestrationStore.contextGraphLens,
            selectedNodeID: $selectedNodeID,
            overlayState: overlayState,
            pinnedNodeIDs: $pinnedNodeIDs,
            nodeOverlaysByID: nodeOverlaysByID,
            cameraCommand: cameraCommand
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func buildActiveAgentsByNodeID() -> [String: [AgentActorTag]] {
        var result: [String: [AgentActorTag]] = [:]
        for (actorTag, lifecycle) in orchestrationStore.subagentLifecycleStates where lifecycle == .working {
            let workingContext = orchestrationStore.subagentWorkingContexts[actorTag] ?? .empty
            let nodeIDs = workingContext.queriedNodeIDs.isEmpty
                ? workingContext.recommendedNodeIDs
                : workingContext.queriedNodeIDs
            for nodeID in nodeIDs {
                result[nodeID, default: []].append(actorTag)
            }
        }
        let liveActivity = orchestrationStore.contextGraphLiveActivity
        for nodeID in liveActivity.activeNodeIDs {
            if let actorTag = liveActivity.lastAccessedByActor[nodeID] {
                result[nodeID, default: []].append(actorTag)
            }
        }
        return result
    }

    private func buildHandoffTouchCountByNodeID(graph: ContextGraphSnapshot) -> [String: Int] {
        var nodeIDsByPath: [String: [String]] = [:]
        for node in graph.orderedNodes {
            for rawPath in node.sourceFiles + node.testFiles {
                let canonical = ContextSteeringScope.canonicalRelativePath(rawPath)
                if !canonical.isEmpty {
                    nodeIDsByPath[canonical, default: []].append(node.id)
                }
            }
        }
        guard !nodeIDsByPath.isEmpty else { return [:] }
        var counts: [String: Int] = [:]
        for workingContext in orchestrationStore.subagentWorkingContexts.values {
            let paths = workingContext.touchedFiles.map(\.relativePath)
            accumulateTouchCounts(paths: paths, nodeIDsByPath: nodeIDsByPath, into: &counts)
        }
        if let envelopes = diagnosticsStore?.loadedHandoffEnvelopesByID.values {
            for envelope in envelopes {
                let paths = Set(
                    envelope.modifiedRelativePaths
                        + envelope.exactAnchors.map(\.relativePath)
                )
                accumulateTouchCounts(paths: paths, nodeIDsByPath: nodeIDsByPath, into: &counts)
            }
        }
        return counts
    }

    private func accumulateTouchCounts(
        paths: some Sequence<String>,
        nodeIDsByPath: [String: [String]],
        into counts: inout [String: Int]
    ) {
        for rawPath in paths {
            let canonical = ContextSteeringScope.canonicalRelativePath(rawPath)
            for nodeID in nodeIDsByPath[canonical, default: []] {
                counts[nodeID, default: 0] += 1
            }
        }
    }

    private var filteredEmptyState: some View {
        DSEmptyState(
            systemImage: AppSymbols.filter,
            title: AppStrings.ContextGraph.filteredEmptyTitle(manager: languageManager),
            subtitle: AppStrings.ContextGraph.filteredEmptySubtitle(manager: languageManager),
            actionTitle: AppStrings.ContextGraph.filterReset(manager: languageManager),
            onAction: {
                orchestrationStore.resetContextGraphFilters()
                orchestrationStore.exitContextGraphLocalFocus()
            }
        )
    }

    private func topLeftOverlay(
        scene: ContextGraphProjectedScene,
        graph: ContextGraphSnapshot
    ) -> some View {
        VStack {
            HStack(spacing: DSSpacing.xs) {
                if scene.untrackedFileCount > 0 {
                    untrackedFilesChip(scene: scene, graph: graph)
                }

                if orchestrationStore.contextGraphLens == .tokens {
                    DSBadge(
                        text: AppStrings.ContextGraph.tokenBudget(
                            turnZero: scene.turnZeroTokenBudget,
                            total: scene.totalTokenBudget,
                            manager: languageManager
                        ),
                        tone: .info,
                        isMonospaced: true
                    )
                }

                Spacer()
            }
            Spacer()
        }
        .padding(DSSpacing.lg)
    }

    private func untrackedFilesChip(
        scene: ContextGraphProjectedScene,
        graph: ContextGraphSnapshot
    ) -> some View {
        DSChip(
            text: AppStrings.Orchestration.contextUntracked(
                scene.untrackedFileCount,
                manager: languageManager
            ),
            systemImage: AppSymbols.statusWarning,
            tone: .warning,
            onTap: {
                isUntrackedPopoverPresented.toggle()
            }
        )
        .popover(isPresented: $isUntrackedPopoverPresented, arrowEdge: .bottom) {
            untrackedFilesPopover(paths: graph.untrackedSwiftRelativePaths)
        }
    }

    private func untrackedFilesPopover(paths: [String]) -> some View {
        DSPopoverContainer(width: DSControlMetrics.popoverInspectorWidth, surface: .nativeGlass) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(AppStrings.ContextGraph.untrackedPopoverTitle(paths.count, manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                        ForEach(paths, id: \.self) { path in
                            Text(path)
                                .font(DSTypography.monoCaption)
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(path)
                        }
                    }
                }
                .frame(maxHeight: Tokens.untrackedPopoverMaxHeight)
            }
        }
    }
}

#Preview("Context Graph Mission Map") {
    let orchestrationStore = OrchestrationStore.previewMock()
    let settingsStore = SettingsStore.previewMock()
    let composerStore = PromptComposerStore.previewMock()

    ContextGraphWidget()
        .frame(width: 820, height: 560)
        .environment(orchestrationStore)
        .environment(settingsStore)
        .environment(composerStore)
        .environment(LanguageManager.shared)
        .appAppearanceEnvironment(palette: .light, locale: .current)
}

private struct ContextGraphHoverOverlayView: View {
    let scene: ContextGraphProjectedScene
    let selectedNodeID: String?
    let overlayState: ContextGraphInteractionOverlayState

    var body: some View {
        if selectedNodeID == nil,
           let hoveredTarget = overlayState.hoveredTarget,
           let hoveredNode = scene.visibleNodes.first(where: { $0.id == hoveredTarget.nodeID }) {
            ContextGraphHoverTooltipView(
                node: hoveredNode.node,
                targetScreenPoint: hoveredTarget.screenPoint,
                nodeRadius: hoveredTarget.nodeRadius,
                viewportSize: overlayState.viewportSize
            )
        }
    }
}

private struct ContextGraphSelectionPopoverHostView: View {
    private enum Tokens {
        static let centerFraction: CGFloat = DSControlMetrics.unitCenterFraction
        static let diameterMultiplier: CGFloat = 2
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore

    let scene: ContextGraphProjectedScene
    let graph: ContextGraphSnapshot
    let nodeOverlaysByID: [String: ContextGraphNodeSteeringOverlay]
    @Binding var selectedNodeID: String?
    let overlayState: ContextGraphInteractionOverlayState
    let pinnedNodeIDs: Set<String>
    let onTogglePin: (String) -> Void
    let onFlyToNode: (String) -> Void

    var body: some View {
        if let selectedNodeID,
           let projectedSelected = scene.visibleNodes.first(where: { $0.id == selectedNodeID }) {
            let anchor = overlayState.selectedNodeScreenPoint ?? CGPoint(
                x: overlayState.viewportSize.width * Tokens.centerFraction,
                y: overlayState.viewportSize.height * Tokens.centerFraction
            )
            let nodeRadius = ContextGraphCanvasRenderer.nodeRadius(for: projectedSelected)
            let anchorRect = CGRect(
                x: anchor.x - nodeRadius,
                y: anchor.y - nodeRadius,
                width: nodeRadius * Tokens.diameterMultiplier,
                height: nodeRadius * Tokens.diameterMultiplier
            )
            let isPopoverPresented = Binding<Bool>(
                get: { self.selectedNodeID != nil },
                set: { isPresented in
                    if !isPresented {
                        self.selectedNodeID = nil
                        overlayState.selectedNodeScreenPoint = nil
                    }
                }
            )
            Color.clear
                .allowsHitTesting(false)
                .popover(
                    isPresented: isPopoverPresented,
                    attachmentAnchor: .rect(.rect(anchorRect)),
                    arrowEdge: .top
                ) {
                    ContextGraphNodePopoverView(
                        projectedNode: projectedSelected,
                        overlay: nodeOverlaysByID[projectedSelected.id],
                        techStack: graph.techStack,
                        hitCount: orchestrationStore.contextGraphLiveActivity.visitedNodeHitCounts[
                            projectedSelected.id,
                            default: 0
                        ],
                        isPinned: pinnedNodeIDs.contains(projectedSelected.id),
                        onTogglePin: { onTogglePin(projectedSelected.id) },
                        onSelectRelationTarget: { targetID in
                            self.selectedNodeID = targetID
                            onFlyToNode(targetID)
                        },
                        onDismiss: {
                            self.selectedNodeID = nil
                            overlayState.selectedNodeScreenPoint = nil
                        }
                    )
                }
        }
    }
}
