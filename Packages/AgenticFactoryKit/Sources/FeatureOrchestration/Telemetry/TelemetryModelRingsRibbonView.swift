// ABOUTME: FeatureOrchestration/Telemetry/TelemetryModelRingsRibbonView.swift
// ROLE: Средняя зона обсерватории — лента карточек моделей с концентрическими кольцами, Pin и горизонтальным Drag & Drop.
// BOUNDARIES: Чистый SwiftUI View поверх TelemetryModelRingCardProjection, DSConcentricRingsView и DSTelemetryPalette.
// CONTEXT: Зона 2 обсерватории: единая высота карточек, Zero-Jump Pin, перестановка внутри Pinned/Unpinned и фильтр графика.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Горизонтальная лента карточек моделей с концентрическими кольцами в стиле Apple Health.
struct TelemetryModelRingsRibbonView: View {
    private enum Tokens {
        static let cardWidth: CGFloat = DSControlMetrics.ribbonCardWidth
        static let cardOuterHeight: CGFloat = DSControlMetrics.ribbonCardHeight
    }

    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var hoveredModelKey: String?
    @State private var dropTargetModelKey: String?

    let snapshot: TelemetryObservatorySnapshot

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let palette = theme.telemetryPalette
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: AppSymbols.telemetryGauge)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
                Text(AppStrings.Telemetry.ringsSectionTitle(manager: languageManager))
                    .font(DSTypography.sectionTitle)
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: DSSpacing.sm)
            }

            if snapshot.modelRings.isEmpty {
                DSSurfaceCard(padding: DSSpacing.md) {
                    Text(AppStrings.Telemetry.ringsEmptyModels(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DSSpacing.sm) {
                        ForEach(snapshot.modelRings) { card in
                            modelRingCard(card, palette: palette)
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryModelRingsRibbon)
    }

    private func modelRingCard(_ card: TelemetryModelRingCardProjection, palette: DSTelemetryPalette) -> some View {
        let isSelected = snapshot.selectedModelKey == card.modelKey
        let isHovered = hoveredModelKey == card.modelKey
        let isDropTarget = dropTargetModelKey == card.modelKey
        let outerColor = TelemetryChartThemeMapper.ringOuterColor(for: card.outerRingHealth, in: theme)
        let innerColor = palette.ringInnerCache

        return modelRingCardSurface(
            card,
            isHovered: isHovered,
            outerColor: outerColor,
            innerColor: innerColor
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(
                    (isSelected || isDropTarget)
                        ? theme.accentPrimary
                        : (isHovered ? theme.borderHover : Color.clear),
                    lineWidth: (isSelected || isDropTarget) ? DSStroke.focused : DSStroke.subtle
                )
        )
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(
                    isSelected
                        ? theme.accentPrimary.opacity(DSOpacity.tintSubtle)
                        : (isHovered ? theme.surfaceHover : Color.clear)
                )
        )
        .contentShape(.rect(cornerRadius: DSRadius.md))
        .onTapGesture {
            withAnimation(DSAnimation.micro) {
                orchestrationStore.toggleTelemetryModelFilter(card.modelKey)
            }
        }
        .pointingHandCursor()
        .onHover { hovering in
            hoveredModelKey = hovering ? card.modelKey : (hoveredModelKey == card.modelKey ? nil : hoveredModelKey)
        }
        .draggable(card.modelKey)
        .dropDestination(for: String.self) { droppedKeys, _ in
            dropTargetModelKey = nil
            guard let sourceKey = droppedKeys.first else { return false }
            withAnimation(DSAnimation.listReorder) {
                orchestrationStore.moveTelemetryModel(sourceKey, before: card.modelKey)
            }
            return true
        } isTargeted: { isTargeted in
            if isTargeted {
                dropTargetModelKey = card.modelKey
            } else if dropTargetModelKey == card.modelKey {
                dropTargetModelKey = nil
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryModelRingCard(card.modelKey))
    }

    private func modelRingCardSurface(
        _ card: TelemetryModelRingCardProjection,
        isHovered: Bool,
        outerColor: Color,
        innerColor: Color
    ) -> some View {
        DSSurfaceCard(padding: .zero) {
            HStack(spacing: .zero) {
                DSCardDragPinRail(
                    isPinned: card.isPinned,
                    isHovered: isHovered,
                    pinTooltip: AppStrings.Telemetry.ringsPinTooltip(manager: languageManager),
                    pinAccessibilityID: AppAccessibilityIDs.Orchestration.telemetryModelRingPinButton(card.modelKey)
                ) {
                    withAnimation(DSAnimation.listReorder) {
                        orchestrationStore.toggleTelemetryModelPin(card.modelKey)
                    }
                }

                DSDivider(axis: .vertical)

                modelRingCardDetails(card, outerColor: outerColor, innerColor: innerColor)
            }
            .frame(width: Tokens.cardWidth, height: Tokens.cardOuterHeight, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
        }
    }

    private func modelRingCardDetails(
        _ card: TelemetryModelRingCardProjection,
        outerColor: Color,
        innerColor: Color
    ) -> some View {
        HStack(spacing: DSSpacing.sm) {
            DSConcentricRingsView(
                outerProgress: card.outerRingRatio,
                innerProgress: card.cacheHitRatio,
                outerColor: outerColor,
                innerColor: innerColor,
                centerLabel: card.outerRingPrimaryLabel,
                diameter: DSConcentricRingsView.SizeTokens.compact
            )

            modelRingCardMetadata(card, innerColor: innerColor)
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func modelRingCardMetadata(
        _ card: TelemetryModelRingCardProjection,
        innerColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xxs) {
                Text(card.modelDisplayName)
                    .font(DSTypography.bodyMedium)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: DSSpacing.xxs)
                if let cooldown = card.cooldownRemainingSeconds {
                    DSBadge(
                        text: AppStrings.Telemetry.ringsCooldown(
                            seconds: cooldown,
                            manager: languageManager
                        ),
                        systemImage: AppSymbols.telemetryCooldown,
                        tone: .danger,
                        isMonospaced: true
                    )
                }
            }

            Text(card.outerRingDetailLabel)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)

            HStack(spacing: DSSpacing.xs) {
                Text(
                    "\(AppStrings.Telemetry.ringsCacheLabel(manager: languageManager)): \(card.cacheHitPercentage)%"
                )
                .font(DSTypography.microBadge)
                .foregroundStyle(innerColor)
                .lineLimit(1)
                Text(TelemetryChartThemeMapper.quotaSourceLabel(
                    for: card.outerRingSource,
                    manager: languageManager
                ))
                .font(DSTypography.microBadge)
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
            }
        }
    }
}
