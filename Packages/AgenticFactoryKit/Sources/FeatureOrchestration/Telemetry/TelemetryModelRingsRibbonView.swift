// ABOUTME: FeatureOrchestration/Telemetry/TelemetryModelRingsRibbonView.swift
// ROLE: Средняя зона обсерватории — лента карточек моделей на DSTileDeck + DSTile(size: .l, tone: .violet) с кольцами, Pin и D&D.
// BOUNDARIES: Чистый SwiftUI View поверх TelemetryModelRingCardProjection, DSTileDeck и DSTelemetryPalette.
// CONTEXT: Зона 2 обсерватории: единая высота плиток, Pin, Rail-D&D, цвета здоровья из TelemetryChartThemeMapper и фильтр графика.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private struct TelemetryRingDeckItem: Identifiable {
    let id: String
    let card: TelemetryModelRingCardProjection
}

/// Горизонтальная лента карточек моделей с концентрическими кольцами в стиле Apple Health.
struct TelemetryModelRingsRibbonView: View {
    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let snapshot: TelemetryObservatorySnapshot

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var ringItems: [TelemetryRingDeckItem] {
        snapshot.modelRings.map { TelemetryRingDeckItem(id: $0.modelKey, card: $0) }
    }

    var body: some View {
        let palette = theme.telemetryPalette
        let items = ringItems

        DSTileDeck(
            header: DSTileDeckHeader(
                title: AppStrings.Telemetry.ringsSectionTitle(manager: languageManager),
                systemImage: AppSymbols.telemetryGauge,
                countText: "\(items.count)",
                description: AppStrings.Orchestration.telemetryModelsDescription(manager: languageManager),
                addButtonTitle: nil
            ),
            items: items,
            emptyState: DSTileDeckEmptyState(
                systemImage: AppSymbols.telemetryGauge,
                title: AppStrings.Telemetry.ringsEmptyModels(manager: languageManager)
            ),
            behavior: DSTileDeckBehavior(
                showsPinDragRail: true,
                allowsReorder: true,
                pinTooltip: AppStrings.Telemetry.ringsPinTooltip(manager: languageManager),
                isPinned: { $0.card.isPinned },
                onTogglePin: { modelKey in
                    orchestrationStore.toggleTelemetryModelPin(modelKey)
                },
                onReorder: { sourceKey, targetKey in
                    orchestrationStore.moveTelemetryModel(sourceKey, before: targetKey)
                }
            )
        ) { item in
            modelRingTile(item.card, palette: palette)
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryModelRingsRibbon)
    }

    private func modelRingTile(
        _ card: TelemetryModelRingCardProjection,
        palette: DSTelemetryPalette
    ) -> some View {
        let isSelected = snapshot.selectedModelKey == card.modelKey
        let outerColor = TelemetryChartThemeMapper.ringOuterColor(for: card.outerRingHealth, in: theme)
        let innerColor = palette.ringInnerCache

        let trailingTop: DSTileTrailingStatus? = card.cooldownRemainingSeconds.map { cooldown in
            .status(
                text: AppStrings.Telemetry.ringsCooldown(seconds: cooldown, manager: languageManager),
                tone: .danger
            )
        }

        return DSTile(size: .l, tone: .violet, isSelected: isSelected) {
            withAnimation(DSAnimation.micro) {
                orchestrationStore.toggleTelemetryModelFilter(card.modelKey)
            }
        } content: {
            DSTileContent(
                model: DSTileModel(
                    title: card.modelDisplayName,
                    subtitle: card.outerRingDetailLabel,
                    leadingRing: DSTileRingMetric(
                        outerProgress: card.outerRingRatio,
                        innerProgress: card.cacheHitRatio,
                        outerColor: outerColor,
                        innerColor: innerColor,
                        centerLabel: card.outerRingPrimaryLabel
                    ),
                    trailingTop: trailingTop,
                    tags: [
                        DSTileTag(
                            text: AppStrings.Orchestration.telemetryCacheTag(
                                card.cacheHitPercentage,
                                manager: languageManager
                            ),
                            tone: .violet,
                            isMonospaced: true
                        )
                    ],
                    footnote: TelemetryChartThemeMapper.quotaSourceLabel(
                        for: card.outerRingSource,
                        manager: languageManager
                    )
                )
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryModelRingCard(card.modelKey))
    }
}
