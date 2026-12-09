// ABOUTME: FeatureChat/Timeline/ChatSquadPlanRosterBarView.swift
// ROLE: Компактная сворачиваемая полоса прогресса и состава отряда (SquadPlanRoster) в верхней части ленты чата.
// BOUNDARIES: Чистое SwiftUI-представление поверх SquadPlanRoster и DesignSystem; без импортов Engine*.
// CONTEXT: Отображает утверждённый или черновой план команды агентов текущей сессии в ChatTimelineWidget.

package import DesignSystem
package import Domain
package import SwiftUI

/// Компактная сворачиваемая полоса плана состава отряда `SquadPlanRoster`.
package struct ChatSquadPlanRosterBarView: View {
    private enum Tokens {
        static let iconSize: CGFloat = 12
    }

    @Environment(\.theme) private var theme
    @State private var isExpanded = false

    package let roster: SquadPlanRoster
    package let languageManager: LanguageManager

    package init(
        roster: SquadPlanRoster,
        languageManager: LanguageManager = .shared
    ) {
        self.roster = roster
        self.languageManager = languageManager
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Button {
                withAnimation(DSAnimation.micro) {
                    isExpanded.toggle()
                }
            } label: {
                headerRow
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .pointingHandCursor()

            if isExpanded, !roster.members.isEmpty {
                DSDivider()
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(roster.members) { member in
                        memberRow(member)
                    }
                }
            }
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.chatSquadPlanBar)
    }

    private var headerRow: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: isExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                .font(.system(size: Tokens.iconSize, weight: .medium))
                .foregroundStyle(theme.textMuted)

            Image(systemName: AppSymbols.departmentTree)
                .font(.system(size: Tokens.iconSize, weight: .medium))
                .foregroundStyle(theme.accentPrimary)

            Text(AppStrings.SquadHandoffs.chatSquadPlanTitle(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            Text(roster.title)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: .zero)

            DSBadge(
                text: AppStrings.SquadHandoffs.chatSquadPlanStatus(
                    isApproved: roster.isApprovedByUser,
                    manager: languageManager
                ),
                tone: roster.isApprovedByUser ? .success : .warning
            )

            DSBadge(
                text: AppStrings.SquadHandoffs.chatSquadPlanMemberCount(
                    roster.members.count,
                    manager: languageManager
                ),
                tone: .neutral,
                isMonospaced: true
            )
        }
        .contentShape(.rect)
    }

    private func memberRow(_ member: SquadPlanMemberSpec) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(text: member.id.displayLabel, tone: .neutral, isMonospaced: true)
            Text(member.displayName)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            DSBadge(
                text: AppStrings.SquadHandoffs.departmentTitle(member.department, manager: languageManager),
                tone: .neutral
            )
            Text(member.objectiveSummary)
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: .zero)
        }
    }
}
