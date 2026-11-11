//
//  InfoTileTopAccessoryView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Правый верхний слот плитки: кольцо активности (зелёная орбита при работе), статус (warning/error с иконкой уровня лога) или кнопка добавления `+` (SRP)
//

import SwiftUI

struct InfoTileTopAccessoryView: View {
    let accessory: InfoTileTopAccessory
    let accent: Color
    let tileID: String
    var onTap: (() -> Void)? = nil

    @Environment(\.theme) private var theme
    @State private var orbitRotationDegrees: Double = 0

    private var accessibilityID: String {
        AppAccessibilityIDs.infoTileTopAccessory(id: tileID)
    }

    var body: some View {
        switch accessory {
        case .none:
            EmptyView()

        case let .activityRing(activeCount, isSpinning):
            activityRing(activeCount: activeCount, isSpinning: isSpinning)

        case let .status(status):
            statusRing(status)

        case let .icon(systemName):
            addButton(systemName: systemName)

        case let .subagentLifecycle(state):
            subagentLifecycleAccessory(state)
        }
    }

    @ViewBuilder
    private func subagentLifecycleAccessory(_ state: SubagentLifecycleState) -> some View {
        let metrics = theme.dimensions.tile
        Group {
            switch state {
            case .sleeping:
                Image(systemName: AppSymbols.subagentSleeping)
                    .font(theme.typography.tileStatusGlyph)
                    .foregroundStyle(theme.textMuted)
                    .frame(width: metrics.activityRingSize, height: metrics.activityRingSize)
                    .accessibilityIdentifier(accessibilityID)

            case .working:
                activityRing(activeCount: nil, isSpinning: true)

            case .standby:
                ZStack {
                    Circle()
                        .stroke(
                            theme.accentTeal.opacity(AppAnimations.tileActivityIdleRingOpacity),
                            lineWidth: metrics.activityRingStrokeWidth
                        )
                    Circle()
                        .fill(theme.accentTeal)
                        .frame(width: metrics.activityIdleDotSize, height: metrics.activityIdleDotSize)
                }
                .frame(width: metrics.activityRingSize, height: metrics.activityRingSize)
                .accessibilityIdentifier(accessibilityID)

            case .stopped:
                Image(systemName: AppSymbols.subagentStopped)
                    .font(theme.typography.tileStatusGlyph)
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: metrics.activityRingSize, height: metrics.activityRingSize)
                    .accessibilityIdentifier(accessibilityID)
            }
        }
        .help(AppStrings.subagentLifecycleStateTitle(state))
    }

    private func activityRing(activeCount: Int?, isSpinning: Bool) -> some View {
        let metrics = theme.dimensions.tile
        return ZStack {
            Circle()
                .stroke(
                    isSpinning
                        ? theme.statusSuccess.opacity(AppAnimations.tileActivityTrackOpacity)
                        : theme.textMuted.opacity(AppAnimations.tileActivityIdleRingOpacity),
                    lineWidth: metrics.activityRingStrokeWidth
                )

            if isSpinning {
                Circle()
                    .trim(
                        from: AppAnimations.tileActivityOrbitStartTrim,
                        to: AppAnimations.tileActivityOrbitEndTrim
                    )
                    .stroke(
                        theme.statusSuccess,
                        style: StrokeStyle(lineWidth: metrics.activityRingStrokeWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(orbitRotationDegrees))
                    .onAppear {
                        startOrbitIfNeeded(isSpinning: true)
                    }
            }

            if let activeCount {
                Text(verbatim: String(max(0, activeCount)))
                    .font(theme.typography.tileActivityCounter)
                    .foregroundStyle(isSpinning ? theme.statusSuccess : theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(AppAnimations.tileActivityCounterMinScaleFactor)
            } else {
                Circle()
                    .fill(
                        isSpinning
                            ? theme.statusSuccess
                            : theme.textMuted.opacity(AppAnimations.tileActivityIdleRingOpacity)
                    )
                    .frame(width: metrics.activityIdleDotSize, height: metrics.activityIdleDotSize)
            }
        }
        .frame(width: metrics.activityRingSize, height: metrics.activityRingSize)
        .onChange(of: isSpinning) { _, newValue in
            startOrbitIfNeeded(isSpinning: newValue)
        }
        .accessibilityIdentifier(accessibilityID)
    }

    private func statusRing(_ status: InfoTileStatus) -> some View {
        let metrics = theme.dimensions.tile
        let color = status.statusColor(in: theme)
        return ZStack {
            Circle()
                .stroke(color, lineWidth: metrics.activityRingStrokeWidth)

            Image(systemName: status.systemImage)
                .font(theme.typography.tileStatusGlyph)
                .foregroundStyle(color)
        }
        .frame(width: metrics.activityRingSize, height: metrics.activityRingSize)
        .accessibilityIdentifier(accessibilityID)
    }

    /// Круглая кнопка действия (`+` / `checkmark`): в покое приглушённое контурное кольцо, при наведении — заливка и обводка цветом типа, лёгкое увеличение.
    private func addButton(systemName: String) -> some View {
        let metrics = theme.dimensions.tile
        let tooltip = systemName == AppSymbols.checkmark ? AppStrings.tileRemoveTooltip : AppStrings.tileAddTooltip
        return InfoTileSlotButton(
            tooltip: tooltip,
            accessibilityID: accessibilityID,
            action: onTap
        ) { hovered in
            ZStack {
                Circle()
                    .fill(hovered ? accent.opacity(AppAnimations.tileChipHoverFillOpacity) : Color.clear)
                Circle()
                    .stroke(
                        hovered ? accent : theme.textMuted.opacity(AppAnimations.tileActivityIdleRingOpacity),
                        lineWidth: metrics.activityRingStrokeWidth
                    )
                Image(systemName: systemName)
                    .font(theme.typography.tileStatusGlyph)
                    .foregroundStyle(hovered ? accent : theme.textSecondary)
            }
            .frame(width: metrics.activityRingSize, height: metrics.activityRingSize)
            .scaleEffect(hovered ? AppAnimations.tileAddHoverScale : AppAnimations.tileIdleScale)
            .contentShape(Circle())
        }
    }

    private func startOrbitIfNeeded(isSpinning: Bool) {
        if isSpinning {
            orbitRotationDegrees = 0
            withAnimation(AppAnimations.tileActivityOrbitAnimation) {
                orbitRotationDegrees = AppAnimations.tileActivityFullRotationDegrees
            }
        } else {
            withAnimation(AppAnimations.instantReset) {
                orbitRotationDegrees = 0
            }
        }
    }
}
