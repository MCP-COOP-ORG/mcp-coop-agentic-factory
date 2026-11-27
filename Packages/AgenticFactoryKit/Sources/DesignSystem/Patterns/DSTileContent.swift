// ABOUTME: DesignSystem/Patterns/DSTileContent.swift
// ROLE: Единая адаптивная Lego-начинка для DSTile с жёсткой 3-строчной сеткой, inline-аватарками и брейкпоинтами S/M/L/XL.
// BOUNDARIES: Чистый SwiftUI-примитив DesignSystem без бизнес-логики; переиспользует DSAgentAvatar, DSBadge и DSConcentricRingsView.
// CONTEXT: Рендерит все типы плиток приложения (Orchestrator, Subagents, Stage Models, Agents, Rules, Skills, Hooks, MCP, Telemetry) одной схемой.

package import Domain
package import SwiftUI

/// Метрика 2 или 3 концентрических колец для левого полноразмерного слота `DSTileContent`.
package struct DSTileRingMetric: Equatable, Sendable {
    package let outerProgress: Double
    package let middleProgress: Double?
    package let innerProgress: Double
    package let outerTone: DSTone
    package let middleTone: DSTone
    package let innerTone: DSTone
    package let outerColor: Color?
    package let middleColor: Color?
    package let innerColor: Color?
    package let centerLabel: String

    package init(
        outerProgress: Double,
        middleProgress: Double? = nil,
        innerProgress: Double,
        outerTone: DSTone = .accent,
        middleTone: DSTone = .accent,
        innerTone: DSTone = .violet,
        outerColor: Color? = nil,
        middleColor: Color? = nil,
        innerColor: Color? = nil,
        centerLabel: String
    ) {
        self.outerProgress = outerProgress
        self.middleProgress = middleProgress
        self.innerProgress = innerProgress
        self.outerTone = outerTone
        self.middleTone = middleTone
        self.innerTone = innerTone
        self.outerColor = outerColor
        self.middleColor = middleColor
        self.innerColor = innerColor
        self.centerLabel = centerLabel
    }
}

/// Единый inline-маркер в начале верхней строки (в одну линию с заголовком): круглый аватар или иконка.
package enum DSTileTitleBadge: Equatable, Sendable {
    case actor(AgentActorTag, isActive: Bool = false)
    case monogram(text: String, tone: DSTone, isActive: Bool = false)
    case icon(systemImage: String, tone: DSTone)
}

/// Правый верхний слот главной строки: живой статус или ключевая метрика (взаимоисключающе).
package enum DSTileTrailingStatus: Equatable, Sendable {
    case status(text: String, tone: DSTone)
    case metric(text: String, tone: DSTone = .accent)
}

/// Компактный атрибут-бейдж для нижней левой зоны плитки.
package struct DSTileTag: Identifiable, Equatable, Sendable {
    package let id: String
    package let text: String
    package let systemImage: String?
    package let tone: DSTone
    package let isMonospaced: Bool
    package let accessibilityID: String?

    package init(
        id: String? = nil,
        text: String,
        systemImage: String? = nil,
        tone: DSTone = .neutral,
        isMonospaced: Bool = false,
        accessibilityID: String? = nil
    ) {
        self.id = id ?? text
        self.text = text
        self.systemImage = systemImage
        self.tone = tone
        self.isMonospaced = isMonospaced
        self.accessibilityID = accessibilityID
    }
}

/// Единственный интерактивный контрол плитки (строго взаимоисключающе).
package enum DSTileControl {
    case toggle(isOn: Bool, onToggle: () -> Void)
    case action(title: String, systemImage: String? = nil, tone: DSTone = .neutral, onTap: () -> Void)
    case iconAction(
        systemImage: String,
        tone: DSTone = .neutral,
        isActive: Bool = false,
        tooltip: String = "",
        accessibilityID: String? = nil,
        onTap: () -> Void
    )
    case chevron
}

/// Декларативная модель универсального содержимого плитки `DSTile`.
package struct DSTileModel: Equatable, Sendable {
    package let titleBadge: DSTileTitleBadge?
    package let title: String
    package let subtitle: String?
    package let subtitleIsMonospaced: Bool
    package let leadingRing: DSTileRingMetric?
    package let trailingTop: DSTileTrailingStatus?
    package let tags: [DSTileTag]
    package let footnote: String?
    package let isDimmed: Bool

    package init(
        titleBadge: DSTileTitleBadge? = nil,
        title: String,
        subtitle: String? = nil,
        subtitleIsMonospaced: Bool = true,
        leadingRing: DSTileRingMetric? = nil,
        trailingTop: DSTileTrailingStatus? = nil,
        tags: [DSTileTag] = [],
        footnote: String? = nil,
        isDimmed: Bool = false
    ) {
        self.titleBadge = titleBadge
        self.title = title
        self.subtitle = subtitle
        self.subtitleIsMonospaced = subtitleIsMonospaced
        self.leadingRing = leadingRing
        self.trailingTop = trailingTop
        self.tags = tags
        self.footnote = footnote
        self.isDimmed = isDimmed
    }
}

/// Универсальная адаптивная начинка `DSTile` с жёсткой 3-строчной сеткой и брейкпоинтами `S/M/L/XL`.
package struct DSTileContent: View {
    private enum Tokens {
        static let iconSize: CGFloat = 15
        static let compactIconSize: CGFloat = 13
        static let topRowMinHeight: CGFloat = 22
        static let compactTopRowMinHeight: CGFloat = 18
        static let chevronSize: CGFloat = 10
        static let compactRingDiameter: CGFloat = 30
        static let mediumRingDiameter: CGFloat = 38
        static let fullRingDiameter: CGFloat = DSConcentricRingsView.SizeTokens.compact
        static let toggleTrackWidth: CGFloat = 28
        static let toggleTrackHeight: CGFloat = 15
        static let toggleThumbSize: CGFloat = 11
        static let toggleThumbInset: CGFloat = 2
    }

    @Environment(\.theme) private var theme
    @Environment(\.dsTileSize) private var tileSize

    private let model: DSTileModel
    private let control: DSTileControl?
    private let onTapTag: ((String) -> Void)?

    package init(
        model: DSTileModel,
        control: DSTileControl? = nil,
        onTapTag: ((String) -> Void)? = nil
    ) {
        self.model = model
        self.control = control
        self.onTapTag = onTapTag
    }

    private var density: TileDensityProfile {
        TileDensityProfile(size: tileSize, hasControl: control != nil)
    }

    private var visibleTags: [DSTileTag] {
        Array(model.tags.prefix(density.maxVisibleTags))
    }

    private var showsMiddleRow: Bool {
        guard let subtitle = model.subtitle else { return false }
        return !subtitle.isEmpty
    }

    private var showsFootnote: Bool {
        guard density.showsFootnote, let footnote = model.footnote else { return false }
        return !footnote.isEmpty
    }

    var showsBottomControl: Bool {
        showsBottomControl(for: tileSize)
    }

    func showsBottomControl(for size: DSTileSize) -> Bool {
        guard let control else { return false }
        switch control {
        case .action:
            return TileDensityProfile(size: size, hasControl: true).showsActionButton
        case .iconAction, .toggle, .chevron:
            return true
        }
    }

    private var showsBottomRow: Bool {
        !visibleTags.isEmpty || showsFootnote || showsBottomControl
    }

    private var avatarSize: DSAgentAvatarSize {
        tileSize == .s ? .micro : .compact
    }

    package var body: some View {
        HStack(alignment: .center, spacing: DSSpacing.sm) {
            if let leadingRing = model.leadingRing {
                ringView(for: leadingRing)
                    .opacity(model.isDimmed ? DSOpacity.disabled : 1)
            }

            VStack(alignment: .leading, spacing: .zero) {
                topRow
                    .opacity(model.isDimmed ? DSOpacity.disabled : 1)

                Spacer(minLength: .zero)

                if showsMiddleRow, let subtitle = model.subtitle {
                    Text(subtitle)
                        .font(model.subtitleIsMonospaced ? DSTypography.monoCaption : DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .opacity(model.isDimmed ? DSOpacity.disabled : 1)

                    Spacer(minLength: .zero)
                }

                if showsBottomRow {
                    bottomRow
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Левое полноразмерное кольцо (Telemetry)

    private func ringView(for metric: DSTileRingMetric) -> some View {
        let targetDiameter = ringDiameter
        let scale = targetDiameter / Tokens.fullRingDiameter
        return DSConcentricRingsView(
            outerProgress: metric.outerProgress,
            middleProgress: metric.middleProgress,
            innerProgress: metric.innerProgress,
            outerTone: metric.outerTone,
            middleTone: metric.middleTone,
            innerTone: metric.innerTone,
            outerColor: metric.outerColor,
            middleColor: metric.middleColor,
            innerColor: metric.innerColor,
            centerLabel: metric.centerLabel,
            diameter: Tokens.fullRingDiameter
        )
        .scaleEffect(scale)
        .frame(width: targetDiameter, height: targetDiameter)
    }

    private var ringDiameter: CGFloat {
        switch tileSize {
        case .s: Tokens.compactRingDiameter
        case .m: Tokens.mediumRingDiameter
        case .l, .xl: Tokens.fullRingDiameter
        }
    }

    // MARK: - Строка 1: Аватарка/иконка + Заголовок + Сигнал

    private var topRow: some View {
        HStack(alignment: .center, spacing: DSSpacing.xs) {
            if let titleBadge = model.titleBadge {
                titleBadgeView(for: titleBadge)
            }

            Text(model.title)
                .font(DSTypography.body.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: DSSpacing.xs)

            if density.showsTrailingTop, let trailingTop = model.trailingTop {
                trailingTopView(trailingTop)
            }
        }
        .frame(
            minHeight: tileSize == .s ? Tokens.compactTopRowMinHeight : Tokens.topRowMinHeight,
            alignment: .center
        )
    }

    @ViewBuilder
    private func titleBadgeView(for badge: DSTileTitleBadge) -> some View {
        switch badge {
        case let .actor(actorTag, isActive):
            DSAgentAvatar(actorTag: actorTag, size: avatarSize, isActive: isActive)
        case let .monogram(text, tone, isActive):
            DSAgentAvatar(label: text, tone: tone, size: avatarSize, isActive: isActive)
        case let .icon(systemImage, tone):
            Image(systemName: systemImage)
                .font(.system(
                    size: tileSize == .s ? Tokens.compactIconSize : Tokens.iconSize,
                    weight: .medium
                ))
                .foregroundStyle(tone == .neutral ? theme.textSecondary : theme.toneColor(for: tone))
        }
    }

    @ViewBuilder
    private func trailingTopView(_ trailing: DSTileTrailingStatus) -> some View {
        switch trailing {
        case let .status(text, tone):
            Text(text)
                .font(DSTypography.captionMedium)
                .foregroundStyle(tone == .neutral ? theme.textMuted : theme.toneColor(for: tone))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        case let .metric(text, tone):
            Text(text)
                .font(DSTypography.monoCaption)
                .foregroundStyle(tone == .neutral ? theme.textSecondary : theme.toneColor(for: tone))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Строка 3: Атрибуты слева + Контрол справа

    private var bottomRow: some View {
        HStack(alignment: .center, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(visibleTags) { tag in
                    tagView(for: tag)
                }

                if showsFootnote, let footnote = model.footnote {
                    Text(footnote)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .opacity(model.isDimmed ? DSOpacity.disabled : 1)

            Spacer(minLength: DSSpacing.xs)

            if showsBottomControl, let control {
                controlView(control)
            }
        }
    }

    @ViewBuilder
    private func tagView(for tag: DSTileTag) -> some View {
        let badge = DSBadge(
            text: tag.text,
            systemImage: tag.systemImage,
            tone: tag.tone,
            isMonospaced: tag.isMonospaced
        )
        if let onTapTag {
            Button {
                onTapTag(tag.id)
            } label: {
                badge
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .pointingHandCursor()
            .optionalAccessibilityIdentifier(tag.accessibilityID)
        } else {
            badge
                .optionalAccessibilityIdentifier(tag.accessibilityID)
        }
    }

    @ViewBuilder
    private func controlView(_ control: DSTileControl) -> some View {
        switch control {
        case let .toggle(isOn, onToggle):
            compactToggle(isOn: isOn, onToggle: onToggle)
        case let .action(title, systemImage, tone, onTap):
            Button(action: onTap) {
                DSButtonLabel(title, leadingSymbol: systemImage)
            }
            .buttonStyle(.ds(.pill(tone: tone, size: .s)))
        case let .iconAction(systemImage, tone, isActive, tooltip, accessibilityID, onTap):
            Button(action: onTap) {
                DSButtonLabel(leadingSymbol: systemImage)
            }
            .buttonStyle(.ds(.bare(
                tone: tone,
                size: .s,
                behavior: DSButtonBehavior(isActive: isActive, tooltip: tooltip)
            )))
            .optionalAccessibilityIdentifier(accessibilityID)
        case .chevron:
            Image(systemName: AppSymbols.chevronDown)
                .font(.system(size: Tokens.chevronSize, weight: .semibold))
                .foregroundStyle(theme.textMuted)
        }
    }

    private func compactToggle(isOn: Bool, onToggle: @escaping () -> Void) -> some View {
        Button {
            withAnimation(DSAnimation.micro) {
                onToggle()
            }
        } label: {
            Capsule(style: .continuous)
                .fill(isOn ? theme.accentPrimary : theme.surfaceInput)
                .frame(width: Tokens.toggleTrackWidth, height: Tokens.toggleTrackHeight)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isOn ? theme.accentPrimary : theme.borderSubtle,
                            lineWidth: DSStroke.subtle
                        )
                )
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(isOn ? theme.textOnAccent : theme.textSecondary)
                        .frame(width: Tokens.toggleThumbSize, height: Tokens.toggleThumbSize)
                        .padding(Tokens.toggleThumbInset)
                }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
    }
}

/// Профиль адаптивной плотности слотов `DSTileContent` для каждого брейкпоинта `DSTileSize`.
private struct TileDensityProfile {
    private enum TagLimits {
        static let sLimit: Int = 1
        static let mLimit: Int = 1
        static let lLimit: Int = 2
        static let xlLimit: Int = 4
    }

    let showsTrailingTop: Bool
    let maxVisibleTags: Int
    let showsFootnote: Bool
    let showsActionButton: Bool

    init(size: DSTileSize, hasControl: Bool) {
        switch size {
        case .s:
            self.showsTrailingTop = !hasControl
            self.maxVisibleTags = TagLimits.sLimit
            self.showsFootnote = false
            self.showsActionButton = false
        case .m:
            self.showsTrailingTop = true
            self.maxVisibleTags = TagLimits.mLimit
            self.showsFootnote = false
            self.showsActionButton = false
        case .l:
            self.showsTrailingTop = true
            self.maxVisibleTags = TagLimits.lLimit
            self.showsFootnote = true
            self.showsActionButton = true
        case .xl:
            self.showsTrailingTop = true
            self.maxVisibleTags = TagLimits.xlLimit
            self.showsFootnote = true
            self.showsActionButton = true
        }
    }
}
