//
//  DetailViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Detail/ViewModels
//  Состояние динамического заголовка проекта и расчёт пропорций (70% / 30% с minWidth 200pt) рабочей области
//

import CoreGraphics
import Foundation
import Observation

/// ViewModel центральной рабочей области (`DetailView`), управляющая динамическим заголовком активного проекта
/// и расчётом адаптивных пропорций колонок (70% проект / 30% пайплайн с `minWidth = 200pt`).
@MainActor
@Observable
public final class DetailViewModel {
    /// Пользовательское имя выбранного проекта; если `nil`, используется локализованный дефолт («Проект-1» / «Project-1»).
    private var customProjectTitle: String?

    public init(customProjectTitle: String? = nil) {
        self.customProjectTitle = customProjectTitle
    }

    /// Текущий отображаемый заголовок центральной рабочей области (динамический).
    public var projectTitle: String {
        customProjectTitle ?? AppStrings.detailDefaultProjectTitle
    }

    /// Обновляет динамический заголовок активного проекта.
    public func updateProjectTitle(_ title: String?) {
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        customProjectTitle = (trimmed?.isEmpty == false) ? trimmed : nil
    }

    /// Вычисляет ширину центральной колонки (70%) и колонки «Пайплайн» (30%, но не менее `detailPipelineMinWidth = 200pt`).
    public func columnWidths(
        forTotalWidth totalWidth: CGFloat,
        dimensions: ThemeDimensions
    ) -> (projectWidth: CGFloat, pipelineWidth: CGFloat) {
        let usableWidth = max(0, totalWidth - dimensions.detailColumnSpacing)
        let proportionalPipelineWidth = usableWidth * dimensions.detailPipelineColumnRatio
        let pipelineWidth = min(
            usableWidth,
            max(dimensions.detailPipelineMinWidth, proportionalPipelineWidth)
        )
        let projectWidth = max(0, usableWidth - pipelineWidth)
        return (projectWidth, pipelineWidth)
    }
}
