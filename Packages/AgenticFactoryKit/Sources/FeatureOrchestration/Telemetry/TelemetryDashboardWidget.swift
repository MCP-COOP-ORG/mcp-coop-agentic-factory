// ABOUTME: FeatureOrchestration/Telemetry/TelemetryDashboardWidget.swift
// ROLE: Корневой 3-зонный вертикальный хост обсерватории телеметрии текущей сессии.
// BOUNDARIES: Чистая SwiftUI-вьюха поверх OrchestrationStore, SettingsStore и DesignSystem; 0% импортов Engine* и Charts.
// CONTEXT: Вкладка Telemetry в OrchestrationDeckWidget: объединяет график ходов, ленту колец моделей, аналитику и трассировку шагов.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// 3-зонная оперативная обсерватория телеметрии текущей сессии на базе `Swift Charts` и `DesignSystem`.
package struct TelemetryDashboardWidget: View {
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(\.theme) private var theme

    package init() {}

    package var body: some View {
        let snapshot = orchestrationStore.telemetryObservatory(models: settingsStore.models)
        let selectedTurn = snapshot.selectedTurnID.flatMap { id in
            snapshot.turns.first(where: { $0.turnID == id })
        }

        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                TelemetryTurnsSplitChartView(snapshot: snapshot)

                TelemetryModelRingsRibbonView(snapshot: snapshot)

                TelemetrySessionAnalyticsDeckView(snapshot: snapshot)

                if let selectedTurn, !snapshot.selectedTurnSteps.isEmpty {
                    TelemetryTurnStepsTraceView(
                        selectedTurn: selectedTurn,
                        steps: snapshot.selectedTurnSteps
                    )
                }
            }
            .padding(DSSpacing.md)
        }
        .background(theme.surfaceContent)
    }
}
