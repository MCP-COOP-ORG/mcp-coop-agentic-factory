// ABOUTME: FeatureProjects/Shared/CompactCatalogRows.swift
// ROLE: Компактная однострочная строка проекта и общие хелперы действий без конфликта кликов и меню.
// BOUNDARIES: Pure SwiftUI поверх PresentationState и DesignSystem; без импортов AppKit, Engine* или DSTreeRow.
// CONTEXT: Предоставляет общие строки проектов и секции архива для ProjectsFolderTreeView и каталога проектов.

package import PresentationState
import DesignSystem
import Domain
import SwiftUI

/// Единые геометрические константы строк и раскрывающихся секций сайдбара.
nonisolated enum SidebarRowMetrics {
    static let chevronSlot: CGFloat = 10
    static let disclosureAngleExpanded: Double = 90
    static let disclosureAngleCollapsed: Double = 0
    static let nestedIndent: CGFloat = 18
    static let emptyNestedIndent: CGFloat = 22
    static let archivedRowIndent: CGFloat = 28
    static let archivedHeaderHeight: CGFloat = 22
    static let unreadDotSize: CGFloat = 6
    static let collapseScale: CGFloat = DSControlMetrics.pressedScale
    static let pinBadgeAngle: Double = DSControlMetrics.pinRotationDegrees
}

/// Компактная строка проекта: шеврон, синяя папка у активного проекта, название и соседние кнопки действий.
struct CompactProjectRowView: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let project: ProjectResourceConfig
    let isExpanded: Bool
    let isActiveProject: Bool

    @State private var isHovered = false

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            projectDisclosureButton

            if !project.isTrusted {
                projectUntrustedShieldButton
            }

            if isHovered {
                projectHoverActions
            }
        }
        .padding(.horizontal, DSSpacing.xs)
        .frame(height: DSControlMetrics.compactHeight)
        .contentShape(.rect(cornerRadius: DSRadius.sm))
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .contextMenu {
            projectMenuItems
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Projects.projectRow(project.id))
    }

    private var projectDisclosureButton: some View {
        Button {
            withAnimation(DSAnimation.panelSpring) {
                projectsStore.toggleProjectExpansion(project.id)
            }
        } label: {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: AppSymbols.chevronRight)
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textMuted)
                    .rotationEffect(.degrees(isExpanded ? SidebarRowMetrics
                            .disclosureAngleExpanded : SidebarRowMetrics.disclosureAngleCollapsed))
                    .frame(width: SidebarRowMetrics.chevronSlot, height: SidebarRowMetrics.chevronSlot)

                Image(systemName: AppSymbols.folder)
                    .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                    .foregroundStyle(isActiveProject ? theme
                        .tabActiveIcon : (isHovered ? theme.textPrimary : theme.textSecondary))

                Text(project.name)
                    .font(DSTypography.bodyMedium)
                    .foregroundStyle(isActiveProject || isHovered ? theme.textPrimary : theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointingHandCursor()
        .help(project.rootDirectoryPath)
    }

    private var projectUntrustedShieldButton: some View {
        Button {
            dispatcher?.dispatch(.requestProjectTrust(project))
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.securityShield)
        }
        .buttonStyle(.ds(.bare(
            tone: .warning,
            size: .s,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.Projects.untrustedBadge(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Projects.projectTrustBadgeButton(project.id))
    }

    private var projectHoverActions: some View {
        HStack(spacing: DSSpacing.md) {
            Button {
                if let dispatcher {
                    dispatcher.dispatch(.beginNewChatDraft(projectID: project.id))
                } else {
                    projectsStore.beginNewChatDraft(projectID: project.id)
                }
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.plus)
            }
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.Projects.projectNewConversationTooltip(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Projects.projectAddSessionButton(project.id))

            Menu {
                projectMenuItems
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.gripDots)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.Projects.projectMoreActionsTooltip(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Projects.projectActionsButton(project.id))
        }
    }

    @ViewBuilder
    private var projectMenuItems: some View {
        Button {
            projectsStore.copyToPasteboard(project.name)
        } label: {
            Label(AppStrings.Projects.projectCopyName(manager: languageManager), systemImage: AppSymbols.copy)
        }

        Button {
            projectsStore.copyToPasteboard(project.rootDirectoryPath)
        } label: {
            Label(AppStrings.Projects.projectCopyPath(manager: languageManager), systemImage: AppSymbols.copy)
        }

        Divider()

        Button {
            modalRouter.present(.settings(.project(id: project.id)))
        } label: {
            Label(AppStrings.Projects.projectSettings(manager: languageManager), systemImage: AppSymbols.settings)
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Projects.projectSettingsButton(project.id))

        Button {
            projectsStore.revealProjectInFinder(project)
        } label: {
            Label(
                AppStrings.Projects.projectRevealInFinder(manager: languageManager),
                systemImage: AppSymbols.revealInFinder
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Projects.projectRevealInFinderButton(project.id))

        Button {
            Task { await projectsStore.setProjectTrusted(id: project.id, isTrusted: !project.isTrusted) }
        } label: {
            Label {
                Text(AppStrings.Projects.projectTrustToggle(manager: languageManager))
            } icon: {
                Image(systemName: project.isTrusted ? AppSymbols.checkmark : AppSymbols.trustToggle)
            }
        }

        Divider()

        Button(role: .destructive) {
            Task { await projectsStore.removeProject(id: project.id) }
        } label: {
            Label(AppStrings.Projects.projectDelete(manager: languageManager), systemImage: AppSymbols.trash)
        }
    }
}

/// Единая раскрывающаяся секция `Archived (N)` для дерева проектов и списка автономных разговоров.
struct ArchivedSessionsDisclosureSection: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(AppWorkspaceContext.self) private var workspaceContext: AppWorkspaceContext?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let sessions: [AgentSessionManifest]
    let projectName: String?
    let isExpanded: Bool
    let headerLeadingPadding: CGFloat
    let rowLeadingIndent: CGFloat
    let showsLeadingIcon: Bool
    let toggleAccessibilityID: String?
    let onToggle: () -> Void

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Button(action: onToggle) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: AppSymbols.chevronRight)
                        .font(DSTypography.microBadge)
                        .foregroundStyle(theme.textMuted)
                        .rotationEffect(.degrees(isExpanded ? SidebarRowMetrics
                                .disclosureAngleExpanded : SidebarRowMetrics.disclosureAngleCollapsed))
                        .frame(width: SidebarRowMetrics.chevronSlot, height: SidebarRowMetrics.chevronSlot)

                    Image(systemName: AppSymbols.archive)
                        .font(DSTypography.microBadge)
                        .foregroundStyle(theme.textMuted)

                    Text("\(AppStrings.Projects.archivedFolderTitle(manager: languageManager)) (\(sessions.count))")
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)

                    Spacer(minLength: 0)
                }
                .padding(.leading, headerLeadingPadding)
                .padding(.trailing, DSSpacing.xs)
                .frame(height: SidebarRowMetrics.archivedHeaderHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .optionalAccessibilityIdentifier(toggleAccessibilityID)

            if isExpanded {
                let selectedSessionID = workspaceContext?.selectedSessionID ?? projectsStore.selectedSessionID
                let runningSessionIDs = workspaceContext?.runningSessionIDs ?? projectsStore.runningSessionIDs
                LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(sessions) { session in
                        SessionTreeRowView(
                            session: session,
                            projectName: projectName,
                            leadingIndent: rowLeadingIndent,
                            showsLeadingIcon: showsLeadingIcon,
                            isSelected: selectedSessionID == session.sessionID,
                            isRunning: runningSessionIDs.contains(session.sessionID)
                        )
                        .equatable()
                    }
                }
                .animation(DSAnimation.listReorder, value: sessions.map(\.sessionID))
            }
        }
    }
}
