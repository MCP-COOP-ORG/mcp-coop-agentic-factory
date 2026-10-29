//
//  PipelineViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Pipeline/ViewModels
//  Состояние независимой колонки «Пайплайн» (30% рабочей области, minWidth 200pt)
//

import Observation

/// ViewModel независимого модуля `Features/Pipeline`, отвечающая за постоянный заголовок
/// и будущее состояние шагов/этапов пайплайна агентов.
@MainActor
@Observable
public final class PipelineViewModel {
    public init() {}

    /// Постоянный локализованный заголовок колонки пайплайна («Пайплайн» / «Pipeline»).
    public var title: String {
        AppStrings.detailPipelineTitle
    }
}
