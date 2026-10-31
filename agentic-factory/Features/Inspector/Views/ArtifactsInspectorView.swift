//
//  ArtifactsInspectorView.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Views
//  Изолированное представление вкладки «Artifacts» в панели инспектора: фильтрация по типам артефактов сверху и коллекция снизу (SRP / SOLID)
//

import SwiftUI

/// Фича-представление вкладки `Artifacts` внутри панели инспектора (`InspectorView`).
/// Сверху отображает капсульную сортировку (`All / Plans / Walkthroughs / Images / Attached Files`),
/// снизу — контентную область артефактов агента.
public struct ArtifactsInspectorView: View {
    @Bindable var viewModel: ArtifactsInspectorViewModel

    public init(viewModel: ArtifactsInspectorViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        InspectorTabScaffoldView(viewModel: viewModel)
    }
}
