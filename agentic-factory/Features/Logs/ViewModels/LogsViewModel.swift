//
//  LogsViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Logs/ViewModels
//  Управление состоянием колонки «Логи» (Logs) на главном экране
//

import Foundation
import Observation

/// ViewModel независимой фичи «Логи» (`Features/Logs`),
/// занимающей 30% (но не менее `logsColumnMinWidth = 200pt`) рабочей области.
@Observable
@MainActor
public final class LogsViewModel {
    public init() {}

    /// Постоянный локализованный заголовок колонки логов («Логи» / «Logs»).
    public var title: String {
        AppStrings.logsTitle
    }
}
