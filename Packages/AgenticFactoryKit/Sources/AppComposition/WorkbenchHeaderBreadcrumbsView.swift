// ABOUTME: AppComposition/WorkbenchHeaderBreadcrumbsView.swift
// ROLE: Интерактивная навигация хлебных крошек в центре верхней панели (Git-ветка, Проект / Чат) с нативными Liquid Glass поповерами.
// BOUNDARIES: Единственная точка композиции SourceControlStore и ProjectsStore для шапки без горизонтальных импортов Feature*.
// CONTEXT: Компонует элементы навигационной цепочки и индикаторы контуров песочницы в верхней панели WorkbenchShell.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private enum HeaderBreadcrumbTokens {
    static let branchCharLimit = 10
    static let projectCharLimit = 20
    static let chatCharLimit = 20
    static let maxVisibleBranches = 5
    static let maxVisibleChats = 3
    static let maxVisibleProjects = 6
    static let headerFolderIconSize: CGFloat = 12
    static let emptySearchQuery = ""
}

/// Центральная навигационная панель `WorkbenchHeaderBar`: `[Git-ветка]  [Проект] / [Чат]`.
struct WorkbenchHeaderBreadcrumbsView: View {
    @Environment(SourceControlStore.self) private var sourceControlStore
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?
    @Environment(ChatSessionStore.self) private var chatSessionStore: ChatSessionStore?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    var onOpenSecurityAudit: (() -> Void)?

    @State private var isBranchPopoverPresented = false
    @State private var isProjectPopoverPresented = false
    @State private var isChatPopoverPresented = false
    @State private var projectSearchQuery = ""

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var isScratchSession: Bool {
        projectsStore.selectedSession?.authority.mode.isScratch == true
    }

    private var activeProject: ProjectResourceConfig? {
        guard let projectID = projectsStore.selectedSession?.projectID else { return nil }
        return projectsStore.projects.first { $0.id == projectID }
    }

    private var activeProjectTitle: String {
        if let activeProject {
            return activeProject.name
        }
        return AppStrings.SourceControl.checkoutScratchBadge(manager: languageManager)
    }

    private var activeBranchTitle: String {
        sourceControlStore.branchName
            ?? AppStrings.isolationModeBadge(sourceControlStore.isolationMode, manager: languageManager)
    }

    private var activeChatTitle: String {
        projectsStore.selectedSession?.title
            ?? AppStrings.Projects.newConversationTitle(manager: languageManager)
    }

    private var displayedBranches: [String] {
        let branches = sourceControlStore.availableBranches
        if branches.isEmpty, let current = sourceControlStore.branchName {
            return [current]
        }
        return branches
    }

    private var activeProjectChats: [AgentSessionManifest] {
        if let projectID = activeProject?.id {
            return projectsStore.sortedProjectSessions(
                for: projectID,
                isArchived: false,
                matching: HeaderBreadcrumbTokens.emptySearchQuery
            )
        }
        return projectsStore.standaloneActiveSessions
    }

    var body: some View {
        HStack(alignment: .center, spacing: DSSpacing.xl) {
            if !isScratchSession, sourceControlStore.isGitRepository || sourceControlStore.branchName != nil {
                gitBranchBreadcrumb
            }

            projectBreadcrumb

            chatBreadcrumb

            if let chatSessionStore {
                sandboxContourBadge(for: chatSessionStore.activeSandboxContourBadge)
            }
        }
    }

    private func sandboxContourBadge(for badge: ActiveSandboxContourBadge) -> some View {
        let title = AppStrings.ZeroTrust.contourBadgeTitle(badge, manager: languageManager)
        let threatsSuffix = badge.blockedThreatsCount > 0
            ? " · \(AppStrings.ZeroTrust.contourThreatsBlocked(badge.blockedThreatsCount, manager: languageManager))"
            : ""
        let tone: DSTone = if badge.blockedThreatsCount > 0 {
            .warning
        } else if badge.tier == .microVMContainer {
            .teal
        } else {
            .neutral
        }
        return Button {
            onOpenSecurityAudit?()
        } label: {
            DSBadge(
                text: "\(title)\(threatsSuffix)",
                systemImage: AppSymbols.shieldCheck,
                tone: tone
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(AppAccessibilityIDs.Shell.headerSandboxContourBadge)
    }

    // MARK: - Git-селектор (ветки + Worktree)

    private var gitBranchBreadcrumb: some View {
        WorkbenchBreadcrumbButton(
            title: activeBranchTitle,
            icon: .gitBranch,
            characterLimit: HeaderBreadcrumbTokens.branchCharLimit,
            isActive: isBranchPopoverPresented,
            accessibilityID: AppAccessibilityIDs.Shell.headerGitBranchButton
        ) {
            isBranchPopoverPresented.toggle()
        }
        .popover(isPresented: $isBranchPopoverPresented, arrowEdge: .bottom) {
            DSPopoverContainer {
                if let activeProject {
                    HStack(spacing: DSSpacing.sm) {
                        Image(systemName: AppSymbols.folder)
                            .font(.system(size: HeaderBreadcrumbTokens.headerFolderIconSize, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        Text(activeProject.name)
                            .font(DSTypography.callout.weight(.medium))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, DSSpacing.sm)
                    .padding(.vertical, DSSpacing.xxs)
                }

                branchListSection

                Divider()

                DSPopoverOptionRow(
                    title: AppStrings.SourceControl.checkoutWorktreeTitle(manager: languageManager),
                    subtitle: AppStrings.SourceControl.checkoutWorktreeSubtitle(manager: languageManager),
                    systemImage: AppSymbols.gitWorktree,
                    isSelected: sourceControlStore.isolationMode == .isolatedSnapshot,
                    tone: .teal,
                    useSystemMenuHighlight: true,
                    accessibilityID: AppAccessibilityIDs.SourceControl
                        .checkoutOption(WorkspaceIsolationMode.isolatedSnapshot.rawValue)
                ) {
                    isBranchPopoverPresented = false
                    let targetMode: WorkspaceIsolationMode =
                        sourceControlStore.isolationMode == .isolatedSnapshot ? .directCheckout : .isolatedSnapshot
                    Task {
                        await sourceControlStore.switchIsolationMode(targetMode)
                    }
                }
            }
            .accessibilityIdentifier(AppAccessibilityIDs.Shell.headerGitBranchPopover)
        }
    }

    @ViewBuilder
    private var branchListSection: some View {
        let branches = displayedBranches
        DSScrollablePopoverList(
            itemCount: branches.count,
            maxVisibleItems: HeaderBreadcrumbTokens.maxVisibleBranches
        ) {
            ForEach(branches, id: \.self) { branch in
                let isCurrent = branch == sourceControlStore.branchName
                    && sourceControlStore.isolationMode == .directCheckout
                DSPopoverOptionRow(
                    title: branch,
                    iconSource: .gitBranch,
                    isSelected: isCurrent,
                    useSystemMenuHighlight: true
                ) {
                    isBranchPopoverPresented = false
                    Task {
                        if sourceControlStore.isolationMode == .isolatedSnapshot {
                            await sourceControlStore.switchIsolationMode(.directCheckout)
                        }
                        if branch != sourceControlStore.branchName {
                            await sourceControlStore.switchBranch(branch)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Селектор проекта

    private var projectBreadcrumb: some View {
        WorkbenchBreadcrumbButton(
            title: activeProjectTitle,
            systemImage: AppSymbols.folder,
            characterLimit: HeaderBreadcrumbTokens.projectCharLimit,
            isActive: isProjectPopoverPresented,
            accessibilityID: AppAccessibilityIDs.Shell.headerProjectButton
        ) {
            projectSearchQuery = ""
            isProjectPopoverPresented.toggle()
        }
        .popover(isPresented: $isProjectPopoverPresented, arrowEdge: .bottom) {
            DSPopoverContainer {
                DSTextField(
                    placeholder: AppStrings.Projects.searchProjectsPlaceholder(manager: languageManager),
                    text: $projectSearchQuery,
                    isSearch: true,
                    clearTooltip: AppStrings.Projects.searchClearTooltip(manager: languageManager),
                    accessibilityID: AppAccessibilityIDs.Shell.headerProjectSearchField
                )

                Text(AppStrings.Projects.recentProjectsSection(manager: languageManager))
                    .font(DSTypography.caption.weight(.medium))
                    .foregroundStyle(theme.textMuted)
                    .padding(.horizontal, DSSpacing.sm)
                    .padding(.top, DSSpacing.xxs)

                projectListSection

                Divider()

                DSPopoverOptionRow(
                    title: AppStrings.Projects.newProjectAction(manager: languageManager),
                    systemImage: AppSymbols.plus,
                    useSystemMenuHighlight: true,
                    accessibilityID: AppAccessibilityIDs.Shell.headerNewProjectButton
                ) {
                    isProjectPopoverPresented = false
                    Task {
                        await projectsStore.pickAndAddProject()
                    }
                }
            }
            .accessibilityIdentifier(AppAccessibilityIDs.Shell.headerProjectPopover)
        }
    }

    @ViewBuilder
    private var projectListSection: some View {
        let filtered = projectsStore.sortedProjects(matching: projectSearchQuery)
        if filtered.isEmpty {
            Text(AppStrings.Projects.noProjectsFound(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, DSSpacing.sm)
                .padding(.vertical, DSSpacing.xs)
        } else {
            DSScrollablePopoverList(
                itemCount: filtered.count,
                maxVisibleItems: HeaderBreadcrumbTokens.maxVisibleProjects
            ) {
                ForEach(filtered) { project in
                    DSPopoverOptionRow(
                        title: project.name,
                        systemImage: AppSymbols.folder,
                        isSelected: project.id == activeProject?.id,
                        useSystemMenuHighlight: true
                    ) {
                        isProjectPopoverPresented = false
                        selectProject(project)
                    }
                }
            }
        }
    }

    // MARK: - Селектор чата

    private var chatBreadcrumb: some View {
        let chats = activeProjectChats
        return WorkbenchBreadcrumbButton(
            title: activeChatTitle,
            systemImage: AppSymbols.chatBubble,
            characterLimit: HeaderBreadcrumbTokens.chatCharLimit,
            isInteractive: !chats.isEmpty,
            isActive: isChatPopoverPresented,
            accessibilityID: AppAccessibilityIDs.Shell.headerChatButton
        ) {
            isChatPopoverPresented.toggle()
        }
        .popover(isPresented: $isChatPopoverPresented, arrowEdge: .bottom) {
            DSPopoverContainer {
                DSScrollablePopoverList(
                    itemCount: chats.count,
                    maxVisibleItems: HeaderBreadcrumbTokens.maxVisibleChats
                ) {
                    ForEach(chats) { session in
                        DSPopoverOptionRow(
                            title: session.title,
                            systemImage: AppSymbols.chatBubble,
                            isSelected: session.id == projectsStore.selectedSessionID,
                            useSystemMenuHighlight: true
                        ) {
                            isChatPopoverPresented = false
                            selectSessionThroughDispatcher(session.id)
                        }
                    }
                }
            }
            .accessibilityIdentifier(AppAccessibilityIDs.Shell.headerChatPopover)
        }
    }

    // MARK: - Действия навигации

    private func selectProject(_ project: ProjectResourceConfig) {
        if let latestSession = projectsStore
            .sortedProjectSessions(
                for: project.id,
                isArchived: false,
                matching: HeaderBreadcrumbTokens.emptySearchQuery
            )
            .first {
            selectSessionThroughDispatcher(latestSession.id)
            return
        }
        Task {
            if let created = await projectsStore.createProjectSession(projectID: project.id) {
                selectSessionThroughDispatcher(created.id)
            }
        }
    }

    private func selectSessionThroughDispatcher(_ sessionID: UUID) {
        if let dispatcher {
            dispatcher.dispatch(.selectSession(sessionID))
        } else {
            projectsStore.selectSession(sessionID)
        }
    }
}
