//
//  WorkspaceViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Управление состоянием рабочей области (Workspace): заголовок проекта, горизонтальный сплит 70%/30% и вертикальный 30%/70%
//

import CoreGraphics
import Foundation
import Observation

/// ViewModel центральной рабочей области (`WorkspaceView`), отвечающая за:
/// 1. Динамический заголовок активного проекта (по умолчанию «Проект-1» / «Project-1»).
/// 2. Горизонтальное разбиение экрана `70% Workspace / 30% Pipeline (min 200pt)`.
/// 3. Вертикальное разбиение внутри `Workspace` под заголовком:
///    верхняя область `30% (min 200pt)` и нижняя область `70% (min 300pt)`.
@Observable
@MainActor
public final class WorkspaceViewModel {
    /// Переопределённое имя активного проекта (`nil` — используется локализованный дефолт «Проект-1»).
    private var customProjectTitle: String?

    public init(customProjectTitle: String? = nil) {
        self.customProjectTitle = customProjectTitle
    }

    /// Заголовок центральной рабочей области (динамический проект или дефолтный «Проект-1» / «Project-1»).
    public var projectTitle: String {
        if let customProjectTitle, !customProjectTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return customProjectTitle
        }
        return AppStrings.detailDefaultProjectTitle
    }

    /// Устанавливает новое имя активного проекта для центральной части экрана.
    public func updateProjectTitle(_ newTitle: String?) {
        customProjectTitle = newTitle
    }

    /// Вычисляет ширину центральной колонки `Workspace` (70%) и колонки `Pipeline` (30%, но не менее `detailPipelineMinWidth = 200pt`).
    public func columnWidths(
        forTotalWidth totalWidth: CGFloat,
        dimensions: ThemeDimensions
    ) -> (workspaceWidth: CGFloat, pipelineWidth: CGFloat) {
        let usableWidth = max(0, totalWidth - dimensions.detailColumnSpacing)
        let rawPipelineWidth = (usableWidth * dimensions.detailPipelineColumnRatio).rounded(.down)
        let pipelineWidth = min(
            usableWidth,
            max(dimensions.detailPipelineMinWidth, rawPipelineWidth)
        )
        let workspaceWidth = max(0, usableWidth - pipelineWidth)
        return (workspaceWidth, pipelineWidth)
    }

    /// Вычисляет высоты верхней (максимум 30%, минимум `200pt`) и нижней (70%, минимум `300pt`) областей внутри `WorkspaceView`.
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
