//
//  AgentOutputPromptAnchorRailView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentOutput/Views
//  Вертикальный навигационный dot-рейл якорей пользовательских промптов слева от потока вывода (AC-9 / SRP / Zero Magic)
//

import Foundation
import SwiftUI

/// Вертикальный навигационный dot-рейл пользовательских промптов (`AC-9`).
/// Располагается вдоль левого края ленты диалога, отображая по одной точке на каждый запрос пользователя,
/// подсвечивая активное видимое сообщение и выполняя плавный скролл при нажатии.
public struct AgentOutputPromptAnchorRailView: View {
    public let anchors: [ConversationMessage]
    public let activeMessageID: UUID?
    public let onSelectAnchor: (UUID) -> Void

    @Environment(\.theme) private var theme
    @State private var hoveredAnchorID: UUID?

    public init(
        anchors: [ConversationMessage],
        activeMessageID: UUID?,
        onSelectAnchor: @escaping (UUID) -> Void
    ) {
        self.anchors = anchors
        self.activeMessageID = activeMessageID
        self.onSelectAnchor = onSelectAnchor
    }

    public var body: some View {
        if anchors.isEmpty {
            EmptyView()
        } else {
            let workspace = theme.dimensions.workspace
            VStack(spacing: workspace.outputAnchorDotSpacing) {
                ForEach(anchors) { anchor in
                    anchorDotButton(anchor: anchor, workspace: workspace)
                }
            }
            .frame(width: workspace.outputAnchorRailWidth)
            .padding(.vertical, workspace.outputAnchorDotSpacing)
            .background(
                Capsule()
                    .fill(theme.surfaceSidebar.opacity(AppAnimations.tileGripIdleOpacity))
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputAnchorRail)
        }
    }

    // MARK: - Dot Button

    @ViewBuilder
    private func anchorDotButton(
        anchor: ConversationMessage,
        workspace: ThemeDimensions.Workspace
    ) -> some View {
        let isActive = anchor.id == activeMessageID
        let isHovered = hoveredAnchorID == anchor.id
        let dotSize = isActive ? workspace.outputAnchorActiveDotSize : workspace.outputAnchorDotSize

        Button {
            onSelectAnchor(anchor.id)
        } label: {
            Circle()
                .fill(dotFillColor(isActive: isActive, isHovered: isHovered))
                .frame(width: dotSize, height: dotSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(anchor.firstLinePreview)
        .accessibilityLabel(anchor.firstLinePreview)
        .onHover { isHovering in
            if isHovering {
                hoveredAnchorID = anchor.id
            } else if hoveredAnchorID == anchor.id {
                hoveredAnchorID = nil
            }
        }
        .animation(AppAnimations.hoverTransition, value: hoveredAnchorID)
        .animation(AppAnimations.sidebarTransition, value: activeMessageID)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceOutputAnchorDot(id: anchor.id.uuidString))
    }

    // MARK: - Color Resolution

    private func dotFillColor(isActive: Bool, isHovered: Bool) -> Color {
        if isActive {
            return theme.textPrimary
        }
        if isHovered {
            return theme.textSecondary
        }
        return theme.textMuted.opacity(AppAnimations.tileGripIdleOpacity)
    }
}
