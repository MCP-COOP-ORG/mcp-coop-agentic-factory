// ABOUTME: DesignSystem/Patterns/DSInfoTile.swift
// ROLE: Составная интерактивная плитка оркестрации DSInfoTile с пином, кодом, индикатором активности и тегами.
// BOUNDARIES: Принимает только чистые value-модели DSInfoTileModel / DSInfoTileTag без доменных зависимостей.
// CONTEXT: Составной паттерн плитки в DesignSystem/Patterns для списков агентов, хуков, MCP-серверов и моделей.

package import SwiftUI

/// Компактный тег нижней рейки плитки `DSInfoTile`.
package struct DSInfoTileTag: Identifiable, Sendable, Equatable {
    package let id: String
    package let label: String
    package let systemImage: String?
    package let tone: DSTone

    package init(
        id: String,
        label: String,
        systemImage: String? = nil,
        tone: DSTone = .neutral
    ) {
        self.id = id
        self.label = label
        self.systemImage = systemImage
        self.tone = tone
    }
}

/// Презентационная value-модель плитки `DSInfoTile`.
package struct DSInfoTileModel: Identifiable, Sendable, Equatable {
    package let id: String
    package let codeBadge: String?
    package let title: String
    package let tone: DSTone
    package let isPinned: Bool
    package let isActive: Bool
    package let activeCount: Int?
    package let tags: [DSInfoTileTag]
    package let trailingSymbol: String?

    package init(
        id: String,
        codeBadge: String? = nil,
        title: String,
        tone: DSTone = .neutral,
        isPinned: Bool = false,
        isActive: Bool = false,
        activeCount: Int? = nil,
        tags: [DSInfoTileTag] = [],
        trailingSymbol: String? = nil
    ) {
        self.id = id
        self.codeBadge = codeBadge
        self.title = title
        self.tone = tone
        self.isPinned = isPinned
        self.isActive = isActive
        self.activeCount = activeCount
        self.tags = tags
        self.trailingSymbol = trailingSymbol
    }
}

/// Двухрядная плитка оркестрации с левой рейкой закрепления, кодовым бейджем, спиннером и тегами.
package struct DSInfoTile: View {
    private enum Tokens {
        static let railWidth: CGFloat = 24
        static let pinRotationDegrees: Double = 45
        static let gripIconSize: CGFloat = 10
        static let activityRingSize: CGFloat = 12
        static let activityStrokeWidth: CGFloat = 1.75
        static let activityTrimEnd: CGFloat = 0.72
    }

    @Environment(\.theme) private var theme
    @State private var isHovered = false
    @State private var isSpinning = false

    private let model: DSInfoTileModel
    private let isSelected: Bool
    private let accessibilityID: String?
    private let onSelect: () -> Void
    private let onTogglePin: (() -> Void)?
    private let onAccessoryTap: (() -> Void)?

    package init(
        model: DSInfoTileModel,
        isSelected: Bool = false,
        accessibilityID: String? = nil,
        onSelect: @escaping () -> Void,
        onTogglePin: (() -> Void)? = nil,
        onAccessoryTap: (() -> Void)? = nil
    ) {
        self.model = model
        self.isSelected = isSelected
        self.accessibilityID = accessibilityID
        self.onSelect = onSelect
        self.onTogglePin = onTogglePin
        self.onAccessoryTap = onAccessoryTap
    }

    private var accentColor: Color {
        model.tone == .neutral ? theme.accentPrimary : theme.foregroundColor(for: model.tone)
    }

    private var borderColor: Color {
        if isSelected { return accentColor }
        return isHovered ? theme.borderHover : theme.borderSubtle
    }

    package var body: some View {
        HStack(spacing: .zero) {
            leftRail
            DSDivider(axis: .vertical)

            VStack(spacing: .zero) {
                topRow
                    .padding(.horizontal, DSSpacing.md)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                DSDivider()

                bottomRow
                    .padding(.horizontal, DSSpacing.md)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(height: DSControlMetrics.tileHeight)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.lg, style: .continuous)
                .fill(isSelected ? theme.surfaceSelected : theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.lg, style: .continuous)
                .strokeBorder(borderColor, lineWidth: isSelected ? DSStroke.focused : DSStroke.subtle)
        )
        .contentShape(.rect(cornerRadius: DSRadius.lg))
        .onTapGesture(perform: onSelect)
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .onAppear {
            if model.isActive {
                isSpinning = true
            }
        }
        .onChange(of: model.isActive) { _, active in
            isSpinning = active
        }
        .optionalAccessibilityIdentifier(accessibilityID)
    }

    private var leftRail: some View {
        VStack(spacing: DSSpacing.xs) {
            if let onTogglePin {
                DSIconButton(
                    systemImage: model.isPinned ? AppSymbols.pinFilled : AppSymbols.pin,
                    variant: .ghost,
                    size: .compact,
                    isActive: model.isPinned,
                    rotationDegrees: model.isPinned ? Tokens.pinRotationDegrees : 0,
                    action: onTogglePin
                )
            } else {
                Image(systemName: model.isPinned ? AppSymbols.pinFilled : AppSymbols.pin)
                    .font(.system(size: Tokens.gripIconSize, weight: .medium))
                    .rotationEffect(.degrees(model.isPinned ? Tokens.pinRotationDegrees : 0))
                    .foregroundStyle(model.isPinned ? theme.accentPrimary : theme.textMuted)
                    .frame(width: Tokens.railWidth, height: DSControlMetrics.compactHeight)
            }

            Image(systemName: AppSymbols.gripDots)
                .font(.system(size: Tokens.gripIconSize, weight: .medium))
                .foregroundStyle(theme.textMuted)
        }
        .frame(width: Tokens.railWidth)
        .padding(.vertical, DSSpacing.xs)
    }

    private var topRow: some View {
        HStack(spacing: DSSpacing.sm) {
            if let codeBadge = model.codeBadge, !codeBadge.isEmpty {
                DSBadge(text: codeBadge, tone: model.tone, isMonospaced: true)
            }

            Text(model.title)
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: DSSpacing.xs)

            if let activeCount = model.activeCount {
                DSBadge(text: "\(activeCount)", tone: model.tone, isMonospaced: true)
            }

            if model.isActive {
                Circle()
                    .trim(from: 0, to: Tokens.activityTrimEnd)
                    .stroke(
                        accentColor,
                        style: StrokeStyle(lineWidth: Tokens.activityStrokeWidth, lineCap: .round)
                    )
                    .frame(width: Tokens.activityRingSize, height: Tokens.activityRingSize)
                    .rotationEffect(.degrees(isSpinning ? 360 : 0))
                    .animation(isSpinning ? DSAnimation.orbitSpin : .default, value: isSpinning)
            }
        }
    }

    private var bottomRow: some View {
        HStack(spacing: DSSpacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.xs) {
                    ForEach(model.tags) { tag in
                        DSChip(
                            text: tag.label,
                            systemImage: tag.systemImage,
                            tone: tag.tone
                        )
                    }
                }
            }

            Spacer(minLength: DSSpacing.xs)

            if let onAccessoryTap {
                DSIconButton(
                    systemImage: model.trailingSymbol ?? AppSymbols.infoOutline,
                    variant: .ghost,
                    size: .compact,
                    action: onAccessoryTap
                )
            } else if let trailingSymbol = model.trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.system(size: Tokens.gripIconSize, weight: .medium))
                    .foregroundStyle(theme.textMuted)
            }
        }
    }
}
