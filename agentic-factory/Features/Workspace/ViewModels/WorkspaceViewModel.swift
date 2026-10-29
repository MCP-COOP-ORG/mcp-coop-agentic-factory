//
//  WorkspaceViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Управление состоянием рабочей области (Workspace): постоянный заголовок и сплит-пропорции (70%/30% по горизонтали, 30%/70% по вертикали)
//

import CoreGraphics
import Foundation
import Observation

/// ViewModel центральной рабочей области (`WorkspaceView`), отвечающая за:
/// 1. Постоянный локализованный заголовок `Workspace` / `Рабочая область` (`AppStrings.workspaceTitle`).
/// 2. Горизонтальное разбиение экрана `70% Workspace / 30% Logs (min 200pt)`.
/// 3. Вертикальное разбиение внутри `Workspace` под заголовком:
///    верхняя область `30% (min 220pt)` и нижняя область `70% (min 300pt)`.
@Observable
@MainActor
public final class WorkspaceViewModel {
    public init() {}

    /// Постоянный локализованный заголовок центральной рабочей области («Workspace» / «Рабочая область»).
    public var title: String {
        AppStrings.workspaceTitle
    }

    /// Вычисляет ширину центральной колонки `Workspace` (70%) и колонки `Logs` (30%, но не менее `logsColumnMinWidth = 200pt`).
    public func columnWidths(
        forTotalWidth totalWidth: CGFloat,
        dimensions: ThemeDimensions
    ) -> (workspaceWidth: CGFloat, auxiliaryWidth: CGFloat) {
        let usableWidth = max(0, totalWidth - dimensions.workspaceColumnSpacing)
        let rawAuxiliaryWidth = (usableWidth * dimensions.logsColumnRatio).rounded(.down)
        let auxiliaryWidth = min(
            usableWidth,
            max(dimensions.logsColumnMinWidth, rawAuxiliaryWidth)
        )
        let workspaceWidth = max(0, usableWidth - auxiliaryWidth)
        return (workspaceWidth, auxiliaryWidth)
    }

    /// Вычисляет высоты верхней (максимум 30%, минимум `220pt`) и нижней (70%, минимум `300pt`) областей внутри `WorkspaceView`.
    public func sectionHeights(
        forAvailableHeight availableHeight: CGFloat,
        dimensions: ThemeDimensions
    ) -> (topHeight: CGFloat, bottomHeight: CGFloat) {
        let usableHeight = max(0, availableHeight - dimensions.dividerThickness)
        let unclampedTop = (usableHeight * dimensions.workspaceTopHeightRatio).rounded(.down)
        let maxTopAllowingBottomMin = max(
            dimensions.workspaceTopMinHeight,
            usableHeight - dimensions.workspaceBottomMinHeight
        )
        let topHeight = max(
            dimensions.workspaceTopMinHeight,
            min(unclampedTop, maxTopAllowingBottomMin)
        )
        let bottomHeight = max(
            dimensions.workspaceBottomMinHeight,
            usableHeight - topHeight
        )
        return (topHeight, bottomHeight)
    }
}
