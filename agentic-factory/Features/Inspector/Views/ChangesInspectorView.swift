//
//  ChangesInspectorView.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Views
//  Изолированное представление вкладки «Changes» в панели инспектора: фильтрация по статусу файлов сверху и список изменений снизу (SRP / SOLID)
//

import SwiftUI

/// Фича-представление вкладки `Changes` внутри панели инспектора (`InspectorView`).
/// Сверху отображает капсульную сортировку (`All / New Files / Modified Files`),
/// снизу — контентную область изменённых файлов рабочей области.
public struct ChangesInspectorView: View {
    @Bindable var viewModel: ChangesInspectorViewModel

    public init(viewModel: ChangesInspectorViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        InspectorTabScaffoldView(viewModel: viewModel)
    }
}
