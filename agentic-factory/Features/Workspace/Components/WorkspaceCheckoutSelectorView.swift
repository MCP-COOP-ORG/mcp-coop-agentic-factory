//
//  WorkspaceCheckoutSelectorView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Компактная кнопка-селектор (Pill) и всплывающий поповер выбора ветки Git, изолированного режима Worktree / APFS Snapshot и промоушена Scratch-сессии в проект слева над PromptComposerView (AC-2 / Clean Architecture / 100% DRY / Zero Magic Numbers & Strings)
//

import SwiftUI

/// Компактный селектор ветки и режима изоляции рабочей области (`Direct Checkout` vs `Work in a New Worktree` / `APFS Snapshot` / `Scratch`),
/// располагающийся по левому краю (`.leading`) непосредственно над `PromptComposerView` (`AC-2`).
public struct WorkspaceCheckoutSelectorView: View {
    public let authority: WorkspaceAuthority?
    public let availableProjects: [ProjectResourceConfig]
    @Binding public var isPopoverPresented: Bool
    public let onSelectIsolationMode: (WorkspaceIsolationMode) -> Void
    public let onPromoteScratchToProject: (ProjectResourceConfig) -> Void

    @Environment(\.theme) private var theme
    @State private var isPillHovered = false

    public init(
        authority: WorkspaceAuthority?,
        availableProjects: [ProjectResourceConfig] = [],
        isPopoverPresented: Binding<Bool>,
        onSelectIsolationMode: @escaping (WorkspaceIsolationMode) -> Void,
        onPromoteScratchToProject: @escaping (ProjectResourceConfig) -> Void
    ) {
        self.authority = authority
        self.availableProjects = availableProjects
        self._isPopoverPresented = isPopoverPresented
        self.onSelectIsolationMode = onSelectIsolationMode
        self.onPromoteScratchToProject = onPromoteScratchToProject
    }

    /// Является ли текущая сессия эфемерной `Scratch`-песочницей вне папок проектов.
    private var isScratchSession: Bool {
        authority == nil || authority?.mode.isScratch == true
    }

    /// Является ли подключённая папка проекта Git-репозиторием.
    private var isGitRepository: Bool {
        authority?.checkoutContext?.isGitRepository == true
    }

    /// Отображаемое имя активной ветки Git (с фолбэком на `main`).
    private var resolvedBranchName: String {
        if let branch = authority?.checkoutContext?.baseBranchName, !branch.isEmpty {
            return branch
        }
        return SandboxTokens.gitFallbackDefaultBranchName
    }

    /// SF Symbol ведущей иконки компактной кнопки-пилюли (`AC-2`).
    private var pillSymbol: String {
        WorkspaceViewModel.checkoutBadgeSystemImage(for: authority)
    }

    /// Текстовая подпись компактной кнопки-пилюли (`AC-2`).
    private var pillTitle: String {
        WorkspaceViewModel.checkoutBadgeTitle(for: authority)
    }

    public var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        let pillShape = RoundedRectangle(
            cornerRadius: theme.dimensions.buttonCornerRadius,
            style: .continuous
        )
        let isHighlighted = isPillHovered || isPopoverPresented

        Button {
            isPopoverPresented.toggle()
        } label: {
            HStack(alignment: .center, spacing: workspaceMetrics.checkoutPillItemSpacing) {
                Image(systemName: pillSymbol)
                    .font(theme.typography.logMessage)
                    .foregroundStyle(isHighlighted ? theme.textPrimary : theme.textSecondary)
                    .accessibilityHidden(true)

                Text(pillTitle)
                    .font(theme.typography.logMessage)
                    .foregroundStyle(isHighlighted ? theme.textPrimary : theme.textSecondary)
                    .lineLimit(1)

                Image(systemName: AppSymbols.chevronDown)
                    .font(theme.typography.chevron)
                    .foregroundStyle(theme.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, workspaceMetrics.checkoutPillHorizontalPadding)
            .padding(.vertical, workspaceMetrics.checkoutPillVerticalPadding)
            .background(
                pillShape
                    .fill(isHighlighted ? theme.surfaceHover : Color.clear)
            )
            .contentShape(pillShape)
        }
        .buttonStyle(.plain)
        .help(AppStrings.workspaceCheckoutSelectorTooltip)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceCheckoutSelectorButton)
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isPillHovered = hovering
            }
        }
        .popover(isPresented: $isPopoverPresented, arrowEdge: .top) {
            popoverContent
                .frame(width: workspaceMetrics.checkoutPopoverWidth)
                .padding(workspaceMetrics.checkoutPopoverPadding)
                .background(theme.surfaceContent)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceCheckoutPopover)
        }
    }

    // MARK: - Содержимое всплывающего поповера (Project vs Scratch — AC-2)

    @ViewBuilder
    private var popoverContent: some View {
        if let authority, !authority.mode.isScratch {
            projectPopoverContent(for: authority)
        } else {
            scratchPopoverContent
        }
    }

    /// Поповер для проектной сессии: шапка папки проекта, прямой чекаут (`✓`) и изолированный `Work in a New Worktree` / `APFS Snapshot` (`✓`).
    private func projectPopoverContent(for authority: WorkspaceAuthority) -> some View {
        let workspaceMetrics = theme.dimensions.workspace
        let isGit = isGitRepository
        let isIsolated = authority.isIsolatedWorktreeActive

        return VStack(alignment: .leading, spacing: workspaceMetrics.checkoutPopoverSectionSpacing) {
            HStack(alignment: .center, spacing: workspaceMetrics.checkoutPillItemSpacing) {
                Image(systemName: AppSymbols.folder)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: theme.dimensions.inspectorChangesFileIconWidth, alignment: .center)
                    .accessibilityHidden(true)

                AppTruncatedTextView(
                    authority.projectFolderDisplayName,
                    font: theme.typography.sectionHeader,
                    foregroundStyle: theme.textSecondary
                )
            }
            .padding(.horizontal, workspaceMetrics.checkoutPopoverRowHorizontalPadding)
            .padding(.vertical, workspaceMetrics.checkoutPopoverRowVerticalPadding)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceCheckoutHeader)

            CheckoutPopoverOptionRowView(
                systemImage: isGit ? AppSymbols.tabChanges : AppSymbols.folder,
                title: isGit ? resolvedBranchName : AppStrings.workspaceCheckoutDirectFolderTitle,
                isSelected: !isIsolated,
                accessibilityID: AppAccessibilityIDs.workspaceCheckoutDirectOption
            ) {
                isPopoverPresented = false
                onSelectIsolationMode(.directCheckout)
            }

            AppDivider(.horizontal)

            CheckoutPopoverOptionRowView(
                systemImage: AppSymbols.worktreeSplit,
                title: isGit
                    ? AppStrings.workspaceCheckoutNewWorktreeTitle
                    : AppStrings.workspaceCheckoutIsolatedSnapshotTitle,
                subtitle: isGit
                    ? AppStrings.workspaceCheckoutNewWorktreeSubtitle
                    : AppStrings.workspaceCheckoutIsolatedSnapshotSubtitle,
                isSelected: isIsolated,
                accessibilityID: AppAccessibilityIDs.workspaceCheckoutWorktreeOption
            ) {
                isPopoverPresented = false
                onSelectIsolationMode(.isolatedSnapshot)
            }
        }
    }

    /// Поповер для автономной `Scratch`-сессии (`0o700`): заголовок песочницы и быстрый перенос разговора в подключённый проект.
    private var scratchPopoverContent: some View {
        let workspaceMetrics = theme.dimensions.workspace

        return VStack(alignment: .leading, spacing: workspaceMetrics.checkoutPopoverSectionSpacing) {
            HStack(alignment: .top, spacing: workspaceMetrics.checkoutPillItemSpacing) {
                Image(systemName: AppSymbols.scratchSandbox)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: theme.dimensions.inspectorChangesFileIconWidth, alignment: .center)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: workspaceMetrics.checkoutPopoverSubtitleSpacing) {
                    Text(AppStrings.workspaceCheckoutScratchHeader)
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(theme.textPrimary)

                    Text(AppStrings.workspaceCheckoutScratchSubtitle)
                        .font(theme.typography.tileTag)
                        .foregroundStyle(theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, workspaceMetrics.checkoutPopoverRowHorizontalPadding)
            .padding(.vertical, workspaceMetrics.checkoutPopoverRowVerticalPadding)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceCheckoutHeader)

            if !availableProjects.isEmpty {
                AppDivider(.horizontal)

                Text(AppStrings.sidebarConversationMoveToProjectMenu)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textMuted)
                    .padding(.horizontal, workspaceMetrics.checkoutPopoverRowHorizontalPadding)

                ForEach(availableProjects) { project in
                    CheckoutPopoverOptionRowView(
                        systemImage: AppSymbols.folder,
                        title: project.name,
                        accessibilityID: AppAccessibilityIDs.workspaceCheckoutMoveToProject(id: project.id.uuidString)
                    ) {
                        isPopoverPresented = false
                        onPromoteScratchToProject(project)
                    }
                }
            }
        }
    }
}

// MARK: - Переиспользуемая интерактивная строка опции поповера (100% DRY / AttributeGraph Node)

private struct CheckoutPopoverOptionRowView: View {
    let systemImage: String
    let title: String
    var subtitle: String? = nil
    var isSelected: Bool = false
    let accessibilityID: String
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    var body: some View {
        let workspaceMetrics = theme.dimensions.workspace
        let rowShape = RoundedRectangle(
            cornerRadius: theme.dimensions.buttonCornerRadius,
            style: .continuous
        )

        Button(action: action) {
            HStack(alignment: .center, spacing: workspaceMetrics.checkoutPillItemSpacing) {
                Image(systemName: systemImage)
                    .font(theme.typography.logMessage)
                    .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                    .frame(width: theme.dimensions.inspectorChangesFileIconWidth, alignment: .center)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: workspaceMetrics.checkoutPopoverSubtitleSpacing) {
                    Text(title)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    if let subtitle {
                        Text(subtitle)
                            .font(theme.typography.tileTag)
                            .foregroundStyle(theme.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: .zero)

                if isSelected {
                    Image(systemName: AppSymbols.checkmark)
                        .font(theme.typography.tileTitle)
                        .foregroundStyle(theme.textPrimary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, workspaceMetrics.checkoutPopoverRowHorizontalPadding)
            .padding(.vertical, workspaceMetrics.checkoutPopoverRowVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                rowShape
                    .fill(isHovered ? theme.surfaceHover : Color.clear)
            )
            .contentShape(rowShape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}
