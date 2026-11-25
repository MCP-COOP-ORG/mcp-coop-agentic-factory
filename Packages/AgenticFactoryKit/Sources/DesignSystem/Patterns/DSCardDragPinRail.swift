// ABOUTME: DesignSystem/Patterns/DSCardDragPinRail.swift
// ROLE: Узкая левая рельса 20pt карточки с кнопкой Pin (45°) или Lock и 6-точечным грипом Drag & Drop (2×3).
// BOUNDARIES: Чистый SwiftUI-паттерн DesignSystem поверх AppSymbols и токенов темы без бизнес-логики.
// CONTEXT: Унифицирует дизайн закрепления и перетаскивания карточек между Pipeline, Harness и Telemetry.

package import SwiftUI
import Foundation

/// Стандартная узкая левая рельса `20pt` для карточек с `Pin` (`45°`), `Lock` и 6-точечным грипом `2×3`.
package struct DSCardDragPinRail: View {
    private enum LayoutTokens {
        static let railWidth: CGFloat = DSSpacing.xxl
        static let pinTapTargetSize: CGFloat = 18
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
    private let pinTooltip: String
    private let lockedTooltip: String
    private let pinAccessibilityID: String?
    private let onTogglePin: () -> Void

    @State private var isPinHovered = false

    package init(
        isPinned: Bool,
        isHovered: Bool,
        isLocked: Bool = false,
        pinTooltip: String = "",
        lockedTooltip: String = "",
        pinAccessibilityID: String? = nil,
        onTogglePin: @escaping () -> Void = {}
    ) {
        self.isPinned = isPinned
        self.isHovered = isHovered
        self.isLocked = isLocked
        self.pinTooltip = pinTooltip
        self.lockedTooltip = lockedTooltip
        self.pinAccessibilityID = pinAccessibilityID
        self.onTogglePin = onTogglePin
    }

    package var body: some View {
        VStack(spacing: .zero) {
            if isLocked {
                Spacer(minLength: .zero)
                Image(systemName: AppSymbols.lock)
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textMuted)
                    .frame(width: LayoutTokens.pinTapTargetSize, height: LayoutTokens.pinTapTargetSize)
                    .help(lockedTooltip)
                Spacer(minLength: .zero)
            } else {
                compactPinButton
                Spacer(minLength: .zero)
                sixDotDragGrip
            }
        }
        .frame(width: LayoutTokens.railWidth)
        .frame(maxHeight: .infinity)
        .padding(.vertical, DSSpacing.xs)
        .background(theme.surfaceHover.opacity(DSOpacity.disabled))
    }

    private var compactPinButton: some View {
        Button(action: onTogglePin) {
            Image(systemName: isPinned ? AppSymbols.pinFilled : AppSymbols.pin)
                .font(DSTypography.microBadge)
                .foregroundStyle(
                    isPinned
                        ? theme.accentPrimary
                        : (isPinHovered ? theme.textPrimary : theme.textMuted)
                )
                .rotationEffect(.degrees(isPinned ? LayoutTokens.pinRotationDegrees : 0))
                .frame(width: LayoutTokens.pinTapTargetSize, height: LayoutTokens.pinTapTargetSize)
                .background(
                    RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                        .fill(isPinHovered ? theme.surfaceHover : Color.clear)
                )
                .contentShape(.rect(cornerRadius: DSRadius.xs))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isPinHovered = hovering
            }
        }
        .optionalHelp(pinTooltip)
        .optionalAccessibilityIdentifier(pinAccessibilityID)
    }

    private var sixDotDragGrip: some View {
        VStack(spacing: LayoutTokens.gripSpacing) {
            ForEach(0 ..< LayoutTokens.gripRows, id: \.self) { _ in
                HStack(spacing: LayoutTokens.gripSpacing) {
                    ForEach(0 ..< LayoutTokens.gripColumns, id: \.self) { _ in
                        Circle()
                            .fill(isHovered ? theme.textSecondary : theme.textMuted)
                            .frame(width: LayoutTokens.gripDotSize, height: LayoutTokens.gripDotSize)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
