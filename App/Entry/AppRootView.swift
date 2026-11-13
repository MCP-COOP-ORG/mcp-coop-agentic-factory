internal import DesignSystem
internal import Domain
internal import SwiftUI

/// Корневое окно параллельного модульного контура `App` (Фаза 0).
/// На Фазе 3–4 сюда встанет слотовый каркас `WorkbenchShell` из `DesignSystem`.
struct AppRootView: View {
    private enum Layout {
        static let spacing: CGFloat = 12
        static let padding: CGFloat = 32
        static let minWidth: CGFloat = 640
        static let minHeight: CGFloat = 420
    }

    let bootstrapper: AppBootstrapper

    var body: some View {
        VStack(spacing: Layout.spacing) {
            Text("AgenticFactoryKit — Phase 0 Ready")
                .font(.title2.weight(.semibold))

            Text(
                "\(DomainModule.moduleName) • \(bootstrapper.runtimeModuleName) • \(bootstrapper.stateModuleName) • \(DesignSystemModule.moduleName)"
            )
            .font(.callout.monospaced())
            .foregroundStyle(.secondary)
        }
        .padding(Layout.padding)
        .frame(minWidth: Layout.minWidth, minHeight: Layout.minHeight)
    }
}
