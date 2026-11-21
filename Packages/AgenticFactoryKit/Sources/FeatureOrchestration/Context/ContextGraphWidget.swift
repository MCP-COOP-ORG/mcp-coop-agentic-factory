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
        static let untrackedPopoverWidth: CGFloat = 320
        static let untrackedPopoverMaxHeight: CGFloat = 220
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var selectedNodeID: String?
    @State private var hoveredTarget: ContextGraphHoverTarget?
    @State private var selectedNodeScreenPoint: CGPoint?
    @State private var pinnedNodeIDs: Set<String> = []
    @State private var cameraCommand: ContextGraphCameraCommand?
    @State private var viewportSize: CGSize = .zero
    @State private var isUntrackedPopoverPresented = false

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        let graph = orchestrationStore.contextGraph
        if let graph, !graph.isEmpty {
            let scene = orchestrationStore.projectedContextGraph
            ZStack {
                ContextGraphCanvasView(
                    scene: scene,
                    lens: orchestrationStore.contextGraphLens,
                    selectedNodeID: $selectedNodeID,
                    hoveredTarget: $hoveredTarget,
                    selectedNodeScreenPoint: $selectedNodeScreenPoint,
                    pinnedNodeIDs: $pinnedNodeIDs,
                    cameraCommand: cameraCommand,
                    onViewportSizeChange: { newSize in
                        viewportSize = newSize
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if scene.visibleNodes.isEmpty {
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

                topLeftOverlay(scene: scene, graph: graph)

                if selectedNodeID == nil,
                   let hoveredTarget,
                   let hoveredNode = scene.visibleNodes.first(where: { $0.id == hoveredTarget.nodeID }) {
                    ContextGraphHoverTooltipView(
                        node: hoveredNode.node,
                        targetScreenPoint: hoveredTarget.screenPoint,
                        nodeRadius: hoveredTarget.nodeRadius,
                        viewportSize: viewportSize
                    )
                }

                if let selectedNodeID,
                   let projectedSelected = scene.visibleNodes.first(where: { $0.id == selectedNodeID }) {
                    let anchor = selectedNodeScreenPoint ?? CGPoint(
                        x: viewportSize.width * 0.5,
                        y: viewportSize.height * 0.5
                    )
                    let nodeRadius = ContextGraphCanvasRenderer.nodeRadius(for: projectedSelected)
                    let anchorRect = CGRect(
                        x: anchor.x - nodeRadius,
                        y: anchor.y - nodeRadius,
                        width: nodeRadius * 2,
                        height: nodeRadius * 2
                    )
                    let isPopoverPresented = Binding<Bool>(
                        get: { self.selectedNodeID != nil },
                        set: { isPresented in
                            if !isPresented {
                                self.selectedNodeID = nil
                                self.selectedNodeScreenPoint = nil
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
                                techStack: graph.techStack,
                                hitCount: orchestrationStore.contextGraphLiveActivity.visitedNodeHitCounts[
                                    selectedNodeID,
                                    default: 0
                                ],
                                isPinned: pinnedNodeIDs.contains(selectedNodeID),
                                onTogglePin: {
                                    self.cameraCommand = ContextGraphCameraCommand(action: .togglePin(selectedNodeID))
                                },
                                onSelectRelationTarget: { targetID in
                                    self.selectedNodeID = targetID
                                    self.cameraCommand = ContextGraphCameraCommand(action: .flyToNode(targetID))
                                },
                                onDismiss: {
                                    self.selectedNodeID = nil
                                    self.selectedNodeScreenPoint = nil
                                }
                            )
                        }
                }

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        ContextGraphBottomControlBarView { action in
                            cameraCommand = ContextGraphCameraCommand(action: action)
                        }
                    }
                }
                .padding(DSSpacing.lg)
            }
            .onChange(of: scene.visibleNodes.map(\.id)) { _, visibleIDs in
                if let selectedNodeID, !visibleIDs.contains(selectedNodeID) {
                    self.selectedNodeID = nil
                    self.selectedNodeScreenPoint = nil
                }
            }
        } else {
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
    }

    // MARK: - Верхний левый статус-оверлей

    private func topLeftOverlay(
        scene: ContextGraphProjectedScene,
        graph: ContextGraphSnapshot
    ) -> some View {
        VStack {
            HStack(spacing: DSSpacing.xs) {
                if let focus = orchestrationStore.contextGraphLocalFocus {
                    let centerTitle = graph.nodesByID[focus.centerNodeID]?.title ?? focus.centerNodeID
                    DSChip(
                        text: AppStrings.ContextGraph.exitFocus(
                            centerTitle,
                            hops: focus.hops,
                            manager: languageManager
                        ),
                        systemImage: AppSymbols.exitFocus,
                        tone: .accent,
                        accessibilityID: AppAccessibilityIDs.Orchestration.contextGraphExitFocusButton,
                        onTap: {
                            orchestrationStore.exitContextGraphLocalFocus()
                        }
                    )
                }

                if scene.untrackedFileCount > 0 {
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

    private func untrackedFilesPopover(paths: [String]) -> some View {
        DSPopoverContainer(width: Tokens.untrackedPopoverWidth, surface: .nativeGlass) {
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
