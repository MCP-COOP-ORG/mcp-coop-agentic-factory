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

/// Горизонтальная лента карточек моделей с адаптивными концентрическими кольцами в стиле Apple Health.
struct TelemetryModelRingsRibbonView: View {
    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var activePopoverModelKey: String?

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
            ),
            trailingHeader: {
                if let selectedModelKey = snapshot.selectedModelKey {
                    Button {
                        withAnimation(DSAnimation.micro) {
                            orchestrationStore.toggleTelemetryModelFilter(selectedModelKey)
                        }
                    } label: {
                        DSButtonLabel(leadingSymbol: AppSymbols.resetOverride)
                    }
                    .buttonStyle(.ds(.bare(
                        size: .s,
                        behavior: DSButtonBehavior(
                            tooltip: AppStrings.Telemetry.clearFilterButton(manager: languageManager)
                        )
                    )))
                    .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryModelFilterResetButton)
                }
            }
        ) { item in
            modelRingTile(item.card, palette: palette)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryModelRingsRibbon)
    }

    private func modelRingTile(
        _ card: TelemetryModelRingCardProjection,
        palette: DSTelemetryPalette
    ) -> some View {
        let isSelected = snapshot.selectedModelKey == card.modelKey
        let isPopoverOpen = activePopoverModelKey == card.modelKey

        return DSTile(size: .l, tone: .violet, isSelected: isSelected) {
            withAnimation(DSAnimation.micro) {
                orchestrationStore.toggleTelemetryModelFilter(card.modelKey)
            }
        } content: {
            DSTileContent(
                model: tileModel(for: card, palette: palette),
                control: .iconAction(
                    systemImage: AppSymbols.telemetryChart,
                    tone: isPopoverOpen ? .accent : .neutral,
                    isActive: isPopoverOpen,
                    tooltip: AppStrings.Telemetry.ringsDetailsTooltip(manager: languageManager),
                    accessibilityID: AppAccessibilityIDs.Orchestration.telemetryModelRingDetailsButton(card.modelKey)
                ) {
                    activePopoverModelKey = isPopoverOpen ? nil : card.modelKey
                }
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryModelRingCard(card.modelKey))
        .popover(
            isPresented: Binding(
                get: { activePopoverModelKey == card.modelKey },
                set: { isPresented in
                    if !isPresented, activePopoverModelKey == card.modelKey {
                        activePopoverModelKey = nil
                    }
                }
            ),
            arrowEdge: .bottom
        ) {
            TelemetryModelQuotaPopoverView(card: card) {
                activePopoverModelKey = nil
            }
        }
    }

    private func tileModel(
        for card: TelemetryModelRingCardProjection,
        palette: DSTelemetryPalette
    ) -> DSTileModel {
        let outerColor = TelemetryChartThemeMapper.ringOuterColor(for: card.outerRingHealth, in: theme)
        let middleColor = card.middleRingHealth.map {
            TelemetryChartThemeMapper.ringMiddleColor(for: $0, in: theme)
        }
        let middleTone = card.middleRingHealth.map(TelemetryChartThemeMapper.ringMiddleTone(for:)) ?? .teal
        let trailingTop: DSTileTrailingStatus? = card.cooldownRemainingSeconds.map { cooldown in
            .status(
                text: AppStrings.Telemetry.ringsCooldown(seconds: cooldown, manager: languageManager),
                tone: .danger
            )
        }

        return DSTileModel(
            title: card.modelDisplayName,
            subtitle: card.outerRingDetailLabel,
            leadingRing: DSTileRingMetric(
                outerProgress: card.outerRingRatio,
                middleProgress: card.middleRingRatio,
                innerProgress: card.cacheHitRatio,
                middleTone: middleTone,
                outerColor: outerColor,
                middleColor: middleColor,
                innerColor: palette.ringInnerCache,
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
    }
}
