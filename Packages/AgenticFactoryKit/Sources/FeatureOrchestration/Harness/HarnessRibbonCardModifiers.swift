// ABOUTME: FeatureOrchestration/Harness/HarnessRibbonCardModifiers.swift
// ROLE: Переиспользуемые модификаторы hover-трекинга и drag-and-drop для карточек лент оркестрации.
// BOUNDARIES: Чистые SwiftUI ViewModifier без состояния хранилищ и сетевых вызовов.
// CONTEXT: Выделяет модификаторы интерактивных карточек лент субагентов, харнесса и MCP из HarnessAgentsRibbonView.

import DesignSystem
import SwiftUI

private struct HarnessHoverTrackingModifier: ViewModifier {
    let coordinateSpaceName: String
    let onHoverChanged: (Bool, CGRect) -> Void

    @State private var frameInDeck: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(coordinateSpaceName))
            } action: { newFrame in
                frameInDeck = newFrame
            }
            .onHover { hovering in
                onHoverChanged(hovering, frameInDeck)
            }
    }
}

extension View {
    func harnessHoverTracking(
        coordinateSpaceName: String,
        onHoverChanged: @escaping (Bool, CGRect) -> Void
    ) -> some View {
        modifier(HarnessHoverTrackingModifier(coordinateSpaceName: coordinateSpaceName, onHoverChanged: onHoverChanged))
    }

    func harnessInteractiveRibbonCard(
        itemID: String,
        isHovered: Bool,
        isDropTarget: Bool,
        allowsDragDrop: Bool = true,
        interaction: HarnessRibbonCardInteraction
    ) -> some View {
        self
            .modifier(
                HarnessCardChromeModifier(
                    isHighlighted: isDropTarget,
                    isTinted: false,
                    isHovered: isHovered
                )
            )
            .onTapGesture(perform: interaction.onTap)
            .pointingHandCursor()
            .harnessHoverTracking(
                coordinateSpaceName: interaction.coordinateSpaceName,
                onHoverChanged: interaction.onHoverChanged
            )
            .modifier(
                OptionalRibbonDragDropModifier(
                    itemID: itemID,
                    isEnabled: allowsDragDrop,
                    onDropTargetChanged: interaction.onDropTargetChanged,
                    onDropItem: interaction.onDropItem
                )
            )
    }
}

struct HarnessRibbonCardInteraction {
    let coordinateSpaceName: String
    let onTap: () -> Void
    let onHoverChanged: (Bool, CGRect) -> Void
    let onDropTargetChanged: (Bool) -> Void
    let onDropItem: (String) -> Void
}

private struct OptionalRibbonDragDropModifier: ViewModifier {
    let itemID: String
    let isEnabled: Bool
    let onDropTargetChanged: (Bool) -> Void
    let onDropItem: (String) -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .draggable(itemID)
                .dropDestination(for: String.self) { droppedIDs, _ in
                    onDropTargetChanged(false)
                    guard let sourceID = droppedIDs.first else { return false }
                    onDropItem(sourceID)
                    return true
                } isTargeted: { targeted in
                    onDropTargetChanged(targeted)
                }
        } else {
            content
        }
    }
}
