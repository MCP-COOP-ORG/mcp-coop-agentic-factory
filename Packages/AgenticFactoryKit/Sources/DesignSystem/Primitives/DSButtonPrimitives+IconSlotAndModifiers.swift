// ABOUTME: DesignSystem/Primitives/DSButtonPrimitives+IconSlotAndModifiers.swift
// ROLE: Внутренний слот иконки DSIconControlSlot и вспомогательные View-модификаторы доступности и курсора.
// BOUNDARIES: Использует только токены ThemePalette, DSRadius, DSOpacity и DSStroke; без доменной логики.
// CONTEXT: Вынесенное расширение примитивов кнопок DesignSystem (Primitives) для соблюдения модульного лимита строк.

package import SwiftUI

struct DSIconControlSlot: View {
    @Environment(\.theme) private var theme

    let systemImage: String
    let size: DSControlSize
    let customIconSize: CGFloat?
    let variant: DSIconButtonVariant
    var tone: DSTone?
    let isHovered: Bool
    let isActive: Bool
    let rotationDegrees: Double

    var body: some View {
        DSIconView(source: .symbol(systemImage), size: customIconSize ?? size.iconPointSize)
            .rotationEffect(.degrees(rotationDegrees))
            .foregroundStyle(foregroundColor)
            .frame(width: size.iconSlotSize, height: size.iconSlotSize)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(borderOverlay)
    }

    private var foregroundColor: Color {
        if let tone {
            let baseColor = theme.toneColor(for: tone)
            return (isActive || isHovered) ? baseColor : baseColor.opacity(DSOpacity.inactiveIcon)
        }
        if variant == .chromeless {
            if isHovered {
                return theme.textPrimary
            }
            return isActive ? theme.tabActiveIcon : theme.textSecondary
        }
        if isActive {
            return theme.accentPrimary
        }
        return isHovered ? theme.textPrimary : theme.textSecondary
    }

    private var backgroundColor: Color {
        if variant == .chromeless {
            return .clear
        }
        if isActive {
            return theme.surfaceSelected
        }
        if isHovered {
            return theme.surfaceHover
        }
        return variant == .outlined ? theme.surfaceElevated : .clear
    }

    @ViewBuilder
    private var borderOverlay: some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
        if variant != .chromeless, variant == .outlined || isActive {
            shape.strokeBorder(
                isActive ? theme.accentPrimary
                    .opacity(DSOpacity.borderTint) : (isHovered ? theme.borderHover : theme.borderSubtle),
                lineWidth: DSStroke.subtle
            )
        }
    }
}

package extension View {
    /// Применяет `.accessibilityIdentifier`, только если передан непустой идентификатор.
    @ViewBuilder
    func optionalAccessibilityIdentifier(_ id: String?) -> some View {
        if let id, !id.isEmpty {
            accessibilityIdentifier(id)
        } else {
            self
        }
    }

    /// Применяет `.help(...)`, только если передана непустая подсказка.
    @ViewBuilder
    func optionalHelp(_ tooltip: String) -> some View {
        if tooltip.isEmpty {
            self
        } else {
            help(tooltip)
        }
    }

    /// Включает курсор руки при наведении, когда контрол интерактивен.
    @ViewBuilder
    func pointingHandCursor(enabled: Bool) -> some View {
        if enabled {
            pointingHandCursor()
        } else {
            self
        }
    }
}
