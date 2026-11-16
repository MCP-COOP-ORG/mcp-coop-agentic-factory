// ABOUTME: Trailing sidebar widget displaying filtered Git changes tree, unpushed commits, and shadow dry-run banner.
// ROLE: Follows the unified right-sidebar rhythm (filter/action row + 2pt divider + scrollable directory tree).
// BOUNDARIES: Pure SwiftUI view reading SourceControlStore and ModalRouter; zero STTextView or AppKit imports.
// CONTEXT: Mounted in WorkbenchShell's trailing .changes tab via AppComposition.

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

private enum Metrics {
    static let headerDividerThickness: CGFloat = 2
}

private enum Symbols {
    static let refresh = "arrow.clockwise"
    static let commit = "point.3.connected.trianglepath.dotted"
    static let push = "arrow.up.circle"
}

package struct SourceControlChangesWidget: View {
    @Environment(SourceControlStore.self) private var sourceControlStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerControlRow
                .padding(.horizontal, DSSpacing.sm)
                .padding(.vertical, DSSpacing.xs)

            Rectangle()
                .fill(theme.borderSubtle)
                .frame(height: Metrics.headerDividerThickness)

            bannersSection

            contentBody
        }
        .background(theme.surfaceContent)
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.changesRoot)
    }

    private var headerControlRow: some View {
        HStack(spacing: DSSpacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.xxs) {
                    DSChip(
                        text: AppStrings.SourceControl.filterAllTitle(manager: languageManager),
                        tone: sourceControlStore.selectedChangeKindFilter == nil ? .accent : .neutral,
                        accessibilityID: AppAccessibilityIDs.SourceControl.filterAll
                    ) {
                        sourceControlStore.selectedChangeKindFilter = nil
                    }
                    .optionalHelp(AppStrings.SourceControl.filterAllTooltip(manager: languageManager))

                    ForEach(AgentChangeKind.allCases) { kind in
                        let isSelected = sourceControlStore.selectedChangeKindFilter == kind
                        DSChip(
                            text: AppStrings.SourceControl.changeKindTitle(kind, manager: languageManager),
                            tone: isSelected ? tone(for: kind) : .neutral,
                            accessibilityID: AppAccessibilityIDs.SourceControl.filterKind(kind.rawValue)
                        ) {
                            sourceControlStore.selectedChangeKindFilter = isSelected ? nil : kind
                        }
                    }
                }
            }

            WorkspaceCheckoutSelectorWidget()

            DSIconButton(
                systemImage: Symbols.refresh,
                tooltip: AppStrings.SourceControl.refreshTooltip(manager: languageManager),
                variant: .ghost,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.SourceControl.refreshButton
            ) {
                Task {
                    await sourceControlStore.scanChanges()
                }
            }

            if !sourceControlStore.changedFiles.isEmpty {
                DSIconButton(
                    systemImage: AppSymbols.undo,
                    tooltip: AppStrings.SourceControl.diffRevertAllTooltip(manager: languageManager),
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.SourceControl.revertAllButton
                ) {
                    Task {
                        await sourceControlStore.revertAllChanges()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var bannersSection: some View {
        VStack(spacing: DSSpacing.xs) {
            if let errorMessage = sourceControlStore.lastErrorMessage {
                DSBanner(
                    tone: .danger,
                    leadingSymbol: AppSymbols.statusError,
                    title: AppStrings.SourceControl.changesTitle(manager: languageManager),
                    message: errorMessage,
                    onDismiss: {
                        sourceControlStore.dismissError()
                    }
                )
            }

            if let outcome = sourceControlStore.shadowDryRunOutcome {
                DSBanner(
                    tone: .info,
                    leadingSymbol: AppSymbols.sparkles,
                    title: AppStrings.SourceControl.shadowBannerTitle(manager: languageManager),
                    message: AppStrings.SourceControl.shadowDeltaSummary(
                        created: outcome.delta.createdCount,
                        modified: outcome.delta.modifiedCount,
                        deleted: outcome.delta.deletedCount,
                        manager: languageManager
                    ),
                    accessibilityID: AppAccessibilityIDs.SourceControl.shadowBanner,
                    actions: {
                        DSButton(
                            title: AppStrings.SourceControl.shadowInspectDiffButton(manager: languageManager),
                            variant: .secondary,
                            size: .compact,
                            accessibilityID: AppAccessibilityIDs.SourceControl.shadowInspectButton
                        ) {
                            if let sessionID = sourceControlStore.activeSessionID {
                                modalRouter.present(.shadowDryRunReview(sessionID: sessionID))
                            }
                        }
                    }
                )
            }
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.top, (sourceControlStore.lastErrorMessage != nil || sourceControlStore.shadowDryRunOutcome != nil) ? DSSpacing.xs : 0)
    }

    @ViewBuilder
    private var contentBody: some View {
        let tree = sourceControlStore.directoryTree
        let commits = sourceControlStore.unpushedCommits

        if tree.isEmpty && commits.isEmpty {
            DSEmptyState(
                systemImage: AppSymbols.gitBranch,
                title: AppStrings.SourceControl.workingTreeClean(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.SourceControl.emptyState
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(tree) { node in
                        DirectoryTreeNodeView(
                            node: node,
                            indentLevel: 0,
                            languageManager: languageManager,
                            onSelectFile: { file in
                                if let sessionID = sourceControlStore.activeSessionID {
                                    modalRouter.present(
                                        .diffViewer(sessionID: sessionID, initialFilePath: file.relativePath)
                                    )
                                }
                            },
                            onRevertFile: { file in
                                Task {
                                    await sourceControlStore.revertFile(file)
                                }
                            }
                        )
                    }

                    if !commits.isEmpty {
                        unpushedCommitsSection(commits: commits)
                    }
                }
                .padding(DSSpacing.sm)
            }
        }
    }

    private func unpushedCommitsSection(commits: [AgentUnpushedCommitItem]) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSDivider()
                .padding(.vertical, DSSpacing.xs)

            HStack(spacing: DSSpacing.xs) {
                Text(AppStrings.SourceControl.unpushedCommitsHeader(commits.count, manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)

                Spacer(minLength: 0)

                DSButton(
                    title: AppStrings.SourceControl.pushButtonTitle(manager: languageManager),
                    leadingSymbol: Symbols.push,
                    variant: .primary,
                    size: .compact,
                    isLoading: sourceControlStore.isBusy,
                    accessibilityID: AppAccessibilityIDs.SourceControl.pushButton
                ) {
                    Task {
                        await sourceControlStore.pushCurrentBranch()
                    }
                }
                .optionalHelp(AppStrings.SourceControl.pushButtonTooltip(manager: languageManager))
            }

            ForEach(commits) { commit in
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: Symbols.commit)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                    DSBadge(text: commit.shortHash, tone: .neutral, isMonospaced: true)
                    Text(commit.subject)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(formatLineStats(added: commit.addedLines, deleted: commit.deletedLines))
                        .font(DSTypography.monoMicro)
                        .foregroundStyle(theme.textMuted)
                }
                .padding(.vertical, DSSpacing.xxs)
                .optionalHelp(commit.fullTooltipText)
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.unpushedCommitsSection)
    }

    private func tone(for kind: AgentChangeKind) -> DSTone {
        switch kind {
        case .added: .success
        case .modified: .warning
        case .deleted: .danger
        }
    }
}

private struct DirectoryTreeNodeView: View {
    let node: AgentChangeDirectoryTreeNode
    let indentLevel: Int
    let languageManager: LanguageManager
    let onSelectFile: (AgentChangedFileItem) -> Void
    let onRevertFile: (AgentChangedFileItem) -> Void

    @State private var isExpanded = true

    var body: some View {
        DSTreeRow(
            title: node.displayTitle,
            systemImage: AppSymbols.folder,
            indentLevel: indentLevel,
            isExpandable: true,
            isExpanded: isExpanded,
            badgeText: formatLineStats(added: node.totalAddedLines, deleted: node.totalDeletedLines),
            tone: .neutral,
            accessibilityID: AppAccessibilityIDs.SourceControl.directoryNode(node.directoryPath),
            onToggleExpand: {
                isExpanded.toggle()
            },
            onSelect: {
                isExpanded.toggle()
            }
        )

        if isExpanded {
            ForEach(node.children) { child in
                DirectoryTreeNodeView(
                    node: child,
                    indentLevel: indentLevel + 1,
                    languageManager: languageManager,
                    onSelectFile: onSelectFile,
                    onRevertFile: onRevertFile
                )
            }

            ForEach(node.files) { file in
                DSTreeRow(
                    title: file.fileName,
                    systemImage: AppSymbols.document,
                    indentLevel: indentLevel + 1,
                    badgeText: formatLineStats(added: file.addedLines, deleted: file.deletedLines),
                    tone: tone(for: file.kind),
                    accessibilityID: AppAccessibilityIDs.SourceControl.fileRow(file.relativePath),
                    onSelect: {
                        onSelectFile(file)
                    },
                    trailingActions: {
                        DSIconButton(
                            systemImage: AppSymbols.undo,
                            tooltip: AppStrings.SourceControl.diffRevertTooltip(manager: languageManager),
                            variant: .ghost,
                            size: .compact,
                            accessibilityID: AppAccessibilityIDs.SourceControl.revertFileButton(file.relativePath)
                        ) {
                            onRevertFile(file)
                        }
                    }
                )
            }
        }
    }

    private func tone(for kind: AgentChangeKind) -> DSTone {
        switch kind {
        case .added: .success
        case .modified: .warning
        case .deleted: .danger
        }
    }
}

private func formatLineStats(added: Int, deleted: Int) -> String {
    let addedText = "\(AgentChangeSyntaxTokens.addedLinesPrefix)\(added)"
    let deletedText = "\(AgentChangeSyntaxTokens.deletedLinesPrefix)\(deleted)"
    return "\(addedText)\(AgentChangeSyntaxTokens.diffCountSeparator)\(deletedText)"
}

#Preview("Source Control Changes") {
    SourceControlChangesWidget()
        .environment(SourceControlStore.previewMock())
        .environment(ProjectsStore.previewMock())
        .environment(ModalRouter.previewMock())
        .environment(LanguageManager.shared)
        .appAppearanceEnvironment(palette: .warmGraphite, locale: .current)
        .frame(width: 340, height: 520)
}
