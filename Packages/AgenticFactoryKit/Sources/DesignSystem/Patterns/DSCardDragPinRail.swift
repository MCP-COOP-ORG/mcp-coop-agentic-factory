// ABOUTME: DesignSystem/Patterns/DSCardDragPinRail.swift
// ROLE: Узкая левая рельса карточки с кнопкой-иконкой Pin (45°) или Lock, категориальным тоном и зоной Drag & Drop.
// BOUNDARIES: Чистый SwiftUI-паттерн DesignSystem поверх AppSymbols, DSButtonStyle и токенов темы без бизнес-логики.
// CONTEXT: Унифицирует закрепление и перетаскивание строго за рельсу (с курсором ладошки/кулачка) между Pipeline, Harness и Telemetry.

package import SwiftUI
import Foundation

/// Стандартная левая рельса для карточек с кнопкой `Pin` (`45°`), `Lock`, тоном категории и хват-зоной `2×3`.
package struct DSCardDragPinRail: View {
    private enum LayoutTokens {
        static let railWidth: CGFloat = 28
        static let verticalPadding: CGFloat = 10
        static let lockSlotSize: CGFloat = 18
        static let pinRotationDegrees: Double = DSControlMetrics.pinRotationDegrees
        static let gripDotSize: CGFloat = 2.5
        static let gripSpacing: CGFloat = 2
        static let gripColumns: Int = 2
        static let gripRows: Int = 3
    }

    @Environment(\.theme) private var theme

    private let isPinned: Bool
    private let isHovered: Bool
    private let isLocked: Bool
    private let tone: DSTone
    private let dragPayload: String?
    private let pinTooltip: String
    private let lockedTooltip: String
    private let pinAccessibilityID: String?
    private let onTogglePin: () -> Void

    package init(
        isPinned: Bool,
        isHovered: Bool,
        isLocked: Bool = false,
        tone: DSTone = .neutral,
        dragPayload: String? = nil,
        pinTooltip: String = "",
        lockedTooltip: String = "",
        pinAccessibilityID: String? = nil,
        onTogglePin: @escaping () -> Void = {}
    ) {
        self.isPinned = isPinned
        self.isHovered = isHovered
        self.isLocked = isLocked
        self.tone = tone
        self.dragPayload = dragPayload
        self.pinTooltip = pinTooltip
        self.lockedTooltip = lockedTooltip
        self.pinAccessibilityID = pinAccessibilityID
        self.onTogglePin = onTogglePin
    }

    private var railBackground: Color {
        tone == .neutral
            ? theme.surfaceHover.opacity(DSOpacity.disabled)
            : theme.subtleFillColor(for: tone)
    }

    private var gripDotColor: Color {
        if tone != .neutral {
            return isHovered ? theme.toneColor(for: tone) : theme.toneColor(for: tone).opacity(DSOpacity.inactiveIcon)
        }
        return isHovered ? theme.textSecondary : theme.textMuted
    }

    package var body: some View {
        VStack(spacing: .zero) {
            if isLocked {
                Spacer(minLength: .zero)
                lockIcon
                Spacer(minLength: .zero)
            } else {
                standardPinButton
                if let dragPayload {
                    dragHandleZone(payload: dragPayload)
                } else {
                    Spacer(minLength: .zero)
                }
            }
        }
        .padding(.vertical, LayoutTokens.verticalPadding)
        .frame(width: LayoutTokens.railWidth)
        .frame(maxHeight: .infinity)
        .background(railBackground)
    }

    @ViewBuilder
    private var lockIcon: some View {
        let icon = Image(systemName: AppSymbols.lock)
            .font(DSTypography.microBadge)
            .foregroundStyle(tone == .neutral ? theme.textMuted : theme.toneColor(for: tone))
            .frame(width: LayoutTokens.lockSlotSize, height: LayoutTokens.lockSlotSize)
        if lockedTooltip.isEmpty {
            icon
        } else {
            icon.help(lockedTooltip)
        }
    }

    private var standardPinButton: some View {
        Button(action: onTogglePin) {
            DSButtonLabel(leadingSymbol: isPinned ? AppSymbols.pinFilled : AppSymbols.pin)
                .rotationEffect(.degrees(isPinned ? LayoutTokens.pinRotationDegrees : 0))
        }
        .buttonStyle(.ds(.bare(
            tone: isPinned ? (tone == .neutral ? .accent : tone) : .neutral,
            size: .s,
            behavior: DSButtonBehavior(
                isActive: isPinned,
                tooltip: pinTooltip
            )
        )))
        .optionalAccessibilityIdentifier(pinAccessibilityID)
    }

    private func dragHandleZone(payload: String) -> some View {
        VStack(spacing: .zero) {
            Spacer(minLength: .zero)
            sixDotDragGrip
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .dragHandleCursor(enabled: true)
        .draggable(payload)
    }

    private var sixDotDragGrip: some View {
        VStack(spacing: LayoutTokens.gripSpacing) {
            ForEach(0 ..< LayoutTokens.gripRows, id: \.self) { _ in
                HStack(spacing: LayoutTokens.gripSpacing) {
                    ForEach(0 ..< LayoutTokens.gripColumns, id: \.self) { _ in
                        Circle()
                            .fill(gripDotColor)
                            .frame(width: LayoutTokens.gripDotSize, height: LayoutTokens.gripDotSize)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
