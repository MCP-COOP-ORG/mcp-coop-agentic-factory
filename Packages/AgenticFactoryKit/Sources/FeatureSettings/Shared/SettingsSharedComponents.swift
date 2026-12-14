// ABOUTME: FeatureSettings/Shared/SettingsSharedComponents.swift
// ROLE: Общие переиспользуемые компоненты единого окна настроек: заголовок раздела, компактная строка и боковая навигация.
// BOUNDARIES: Pure SwiftUI поверх DesignSystem, Domain и PresentationState; без импортов AppKit или Engine*.
// CONTEXT: Обеспечивает единообразную геометрию, защиту от клиппинга и 3-групповую навигацию в SettingsModalWidget.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Единый заголовок правой панели настроек с опциональным подзаголовком.
struct SettingsSectionHeader: View {
    @Environment(\.theme) private var theme

    let title: String
    let subtitle: String?

    init(title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(title)
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Компактная горизонтальная строка настроек: подпись слева и фиксированный контрол справа без клиппинга.
struct SettingsCompactRow<Trailing: View>: View {
    @Environment(\.theme) private var theme

    let title: String
    let subtitle: String?
    @ViewBuilder let trailing: () -> Trailing

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                Text(title)
                    .font(DSTypography.callout.weight(.medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            trailing()
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.vertical, DSSpacing.xs)
    }
}

/// Левая боковая панель навигации единого окна настроек (Settings / Projects / Not in Project).
struct SettingsSidebarView: View {
    private enum LayoutTokens {
        static let sidebarWidth: CGFloat = 204
        static let itemVerticalPadding: CGFloat = 6
    }

    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @Binding var selection: SettingsSection
    let projects: [ProjectResourceConfig]

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: DSSpacing.lg) {
                settingsGroup
                projectsGroup
                notInProjectGroup
            }
            .padding(DSSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: LayoutTokens.sidebarWidth)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.sidebar)
    }

    private struct SidebarNavItem: Identifiable {
        let section: SettingsSection
        let title: String
        let symbol: String
        let id: String
    }

    private var settingsGroupItems: [SidebarNavItem] {
        [
            SidebarNavItem(
                section: .general,
                title: AppStrings.Settings.generalTitle(manager: languageManager),
                symbol: AppSymbols.sliders,
                id: AppAccessibilityIDs.Settings.generalTab
            ),
            SidebarNavItem(
                section: .appearance,
                title: AppStrings.Settings.appearanceTitle(manager: languageManager),
                symbol: AppSymbols.themeSystem,
                id: AppAccessibilityIDs.Settings.appearanceTab
            ),
            SidebarNavItem(
                section: .shortcuts,
                title: AppStrings.Settings.shortcutsTabTitle(manager: languageManager),
                symbol: AppSymbols.keyboard,
                id: AppAccessibilityIDs.Settings.shortcutsTab
            ),
            SidebarNavItem(
                section: .models(),
                title: AppStrings.Settings.modelsTabTitle(manager: languageManager),
                symbol: AppSymbols.cpu,
                id: AppAccessibilityIDs.Settings.modelsTab
            ),
            SidebarNavItem(
                section: .connectors(),
                title: AppStrings.Settings.connectorsTabTitle(manager: languageManager),
                symbol: AppSymbols.link,
                id: AppAccessibilityIDs.Settings.connectorsTab
            ),
            SidebarNavItem(
                section: .evalCases,
                title: AppStrings.Settings.evalCasesTabTitle(manager: languageManager),
                symbol: AppSymbols.artifactWalkthrough,
                id: AppAccessibilityIDs.Settings.evalCasesTab
            )
        ]
    }

    private var settingsGroup: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            groupHeader(AppStrings.Settings.sidebarSettingsGroup(manager: languageManager))

            ForEach(settingsGroupItems, id: \.id) { item in
                SidebarNavRow(
                    title: item.title,
                    systemImage: item.symbol,
                    isSelected: isSelected(item.section),
                    accessibilityID: item.id
                ) {
                    selection = item.section
                }
            }
        }
    }

    private var projectsGroup: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            groupHeader(AppStrings.Settings.sidebarProjectsGroup(manager: languageManager))

            if projects.isEmpty {
                Text(AppStrings.Settings.sidebarEmptyProjectsPlaceholder(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, DSSpacing.sm)
                    .padding(.vertical, LayoutTokens.itemVerticalPadding)
            } else {
                ForEach(projects) { project in
                    SidebarNavRow(
                        title: project.name,
                        systemImage: AppSymbols.folder,
                        isSelected: isSelected(.project(id: project.id)),
                        accessibilityID: AppAccessibilityIDs.Settings.projectTab(project.id)
                    ) {
                        selection = .project(id: project.id)
                    }
                }
            }
        }
    }

    private var notInProjectGroup: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            groupHeader(AppStrings.Settings.sidebarNotInProjectGroup(manager: languageManager))

            SidebarNavRow(
                title: AppStrings.Settings.conversationsTabTitle(manager: languageManager),
                systemImage: AppSymbols.chatBubble,
                isSelected: isSelected(.conversations),
                accessibilityID: AppAccessibilityIDs.Settings.conversationsTab
            ) {
                selection = .conversations
            }
        }
    }

    private func groupHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(DSTypography.microBadge)
            .foregroundStyle(theme.textMuted)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, DSSpacing.sm)
            .padding(.bottom, DSSpacing.xxs)
    }

    private func isSelected(_ target: SettingsSection) -> Bool {
        switch (selection, target) {
        case (.general, .general),
             (.appearance, .appearance),
             (.shortcuts, .shortcuts),
             (.models, .models),
             (.connectors, .connectors),
             (.evalCases, .evalCases),
             (.conversations, .conversations):
            true
        case let (.project(lhsID, _), .project(rhsID, _)):
            lhsID == rhsID
        default:
            false
        }
    }
}

private struct SidebarNavRow: View {
    private enum Tokens {
        static let iconSize: CGFloat = 13
        static let iconSlotWidth: CGFloat = 16
        static let verticalPadding: CGFloat = 6
    }

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let title: String
    let systemImage: String
    let isSelected: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: systemImage)
                    .font(.system(size: Tokens.iconSize, weight: .medium))
                    .foregroundStyle(isSelected ? theme.accentPrimary : theme.textSecondary)
                    .frame(width: Tokens.iconSlotWidth, alignment: .center)

                Text(title)
                    .font(isSelected ? DSTypography.callout.weight(.medium) : DSTypography.callout)
                    .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, DSSpacing.sm)
            .padding(.vertical, Tokens.verticalPadding)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .fill(rowBackgroundColor)
            )
            .contentShape(.rect(cornerRadius: DSRadius.sm))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .accessibilityIdentifier(accessibilityID)
    }

    private var rowBackgroundColor: Color {
        if isSelected {
            return theme.surfaceSelected
        }
        return isHovered ? theme.surfaceHover : .clear
    }
}

private struct SettingsSelectableCardModifier: ViewModifier {
    @Environment(\.theme) private var theme
    let isSelected: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
        content
            .background(shape.fill(isSelected ? theme.surfaceSelected : theme.surfaceElevated))
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    isSelected ? theme.accentPrimary.opacity(DSOpacity.borderTint) : theme.borderSubtle,
                    lineWidth: DSStroke.subtle
                )
            )
    }
}

extension View {
    func settingsSelectableCard(isSelected: Bool) -> some View {
        modifier(SettingsSelectableCardModifier(isSelected: isSelected))
    }
}

/// Единая строка MCP-сервера для разделов Connectors и Project Settings с индикатором статуса, бейджами и действиями.
struct SettingsMCPServerRowView<Badges: View, Actions: View>: View {
    @Environment(\.theme) private var theme

    let title: String
    let scope: HarnessScope
    let transport: HarnessMCPTransportKind?
    let statusTone: DSTone?
    let isDimmed: Bool
    @ViewBuilder let badges: () -> Badges
    @ViewBuilder let actions: () -> Actions

    init(
        title: String,
        scope: HarnessScope,
        transport: HarnessMCPTransportKind?,
        statusTone: DSTone? = nil,
        isDimmed: Bool = false,
        @ViewBuilder badges: @escaping () -> Badges = { EmptyView() },
        @ViewBuilder actions: @escaping () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.scope = scope
        self.transport = transport
        self.statusTone = statusTone
        self.isDimmed = isDimmed
        self.badges = badges
        self.actions = actions
    }

    var body: some View {
        HStack(alignment: .center, spacing: DSSpacing.sm) {
            if let statusTone {
                Circle()
                    .fill(theme.toneColor(for: statusTone))
                    .frame(width: DSControlMetrics.statusDotSize, height: DSControlMetrics.statusDotSize)
            }

            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                HStack(spacing: DSSpacing.xs) {
                    Text(title)
                        .font(statusTone != nil ? DSTypography.callout.weight(.medium) : DSTypography.callout)
                        .foregroundStyle(isDimmed ? theme.textMuted : theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    DSBadge(text: scope.displayBadgeText, tone: scope == .local ? .accent : .neutral)
                    badges()
                }

                if let transport {
                    Text(transport.endpointDescription)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(isDimmed ? theme.textMuted : theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .opacity(isDimmed ? DSOpacity.inactiveIcon : 1)

            actions()
        }
    }
}
