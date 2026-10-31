//
//  LogsInspectorView.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Views
//  Изолированное представление вкладки «Logs» в панели инспектора: фильтрация по уровням логов сверху и поток событий снизу (SRP / SOLID)
//

import SwiftUI

/// Фича-представление вкладки `Logs` внутри панели инспектора (`InspectorView`).
/// Сверху отображает капсульную сортировку (`All / Success / Info / Warnings / Errors`),
/// снизу — контентную область потока логов агента.
public struct LogsInspectorView: View {
    @Bindable var viewModel: LogsInspectorViewModel

    public init(viewModel: LogsInspectorViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        InspectorTabScaffoldView(viewModel: viewModel)
    }
}
