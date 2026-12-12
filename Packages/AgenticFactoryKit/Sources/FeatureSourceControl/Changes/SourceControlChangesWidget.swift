// ABOUTME: FeatureSourceControl/Changes/SourceControlChangesWidget.swift
// ROLE: Виджет изменений Git в правом сайдбаре: иконочный фильтр A/M/D, плоский список файлов с Commit и нижний блок Unpushed Commits с Push.
// BOUNDARIES: Чистый SwiftUI-виджет поверх SourceControlStore, ProjectsStore и ModalRouter; без импортов STTextView и AppKit.
// CONTEXT: Монтируется во вкладку .changes правого сайдбара через AppComposition.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

private enum ChangesLayoutTokens {
    static let unpushedCommitsSectionHeight: CGFloat = 200
}

package struct SourceControlChangesWidget: View {
    @Environment(SourceControlStore.self) private var sourceControlStore
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(\.theme) private var theme
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var isCommitPopoverPresented = false

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var isScratchSession: Bool {
        projectsStore.selectedSession?.authority.mode.isScratch == true
    }

    private var changeFilterItems: [DSIconFilterItem<AgentChangeKind>] {
        AgentChangeKind.allCases.map { kind in
            DSIconFilterItem(
                id: kind,
                systemImage: changeKindSymbol(kind),
                tooltip: AppStrings.SourceControl.changeKindTitle(kind, manager: languageManager),
                tone: changeKindTone(kind),
                accessibilityID: AppAccessibilityIDs.SourceControl.filterKind(kind.rawValue)
            )
        }
    }

    package var body: some View {
        let files = sourceControlStore.filteredChangedFiles
        let commits = sourceControlStore.unpushedCommits

        VStack(alignment: .leading, spacing: DSSpacing.md) {
            headerControlRow

            if sourceControlStore.lastErrorMessage != nil || sourceControlStore.shadowDryRunOutcome != nil {
                bannersSection
            }

            uncommittedFilesArea(files: files)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if !commits.isEmpty {
                unpushedCommitsSection(commits: commits)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            await sourceControlStore.scanChanges()
        }
        .onChange(of: controlActiveState) { _, newState in
            guard newState == .key else { return }
            Task {
                await sourceControlStore.scanChanges()
            }
        }
        .onAppear {
            consumePendingCommitPopoverIfNeeded()
        }
        .onChange(of: projectsStore.selectedSessionID) { _, _ in
            isCommitPopoverPresented = false
        }
        .onChange(of: sourceControlStore.commitPopoverNonce) { _, _ in
            consumePendingCommitPopoverIfNeeded()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.changesRoot)
    }

    private func consumePendingCommitPopoverIfNeeded() {
        if sourceControlStore.consumePendingCommitPopoverRequest() {
            isCommitPopoverPresented = true
        }
    }

    // MARK: - Верхняя строка фильтров и действий

    private var headerControlRow: some View {
        let filterBinding = Binding(
            get: { sourceControlStore.selectedChangeKindFilter },
            set: { sourceControlStore.setChangeKindFilter($0) }
        )

        return HStack(spacing: DSSpacing.xs) {
            DSIconFilterBar(
                allSystemImage: AppSymbols.gitBranch,
                allTooltip: AppStrings.SourceControl.filterAllTooltip(manager: languageManager),
                allAccessibilityID: AppAccessibilityIDs.SourceControl.filterAll,
                items: changeFilterItems,
                selection: filterBinding
            )

            Spacer(minLength: 0)

            HStack(spacing: DSSpacing.md) {
                sortAndIsolationMenu
                refreshChangesButton

                if !sourceControlStore.changedFiles.isEmpty {
                    RevertConfirmButton(
                        target: .all(sourceControlStore.changedFiles.count),
                        languageManager: languageManager
                    ) {
                        Task {
                            await sourceControlStore.revertAllChanges()
                        }
                    }
                }
            }
        }
    }

    private var sortAndIsolationMenu: some View {
        Menu {
            DSMenuOptionButton(
                title: AppStrings.SourceControl.sortByPath(manager: languageManager),
                isSelected: sourceControlStore.sortOrder == .path
            ) {
                sourceControlStore.setSortOrder(.path)
            }

            DSMenuOptionButton(
                title: AppStrings.SourceControl.sortByMostChanged(manager: languageManager),
                isSelected: sourceControlStore.sortOrder == .mostChanged
            ) {
                sourceControlStore.setSortOrder(.mostChanged)
            }

            if !isScratchSession {
                Divider()

                ForEach(WorkspaceIsolationMode.allCases, id: \.rawValue) { mode in
                    DSMenuOptionButton(
                        title: AppStrings.isolationModeTitle(mode, manager: languageManager),
                        isSelected: sourceControlStore.isolationMode == mode,
                        accessibilityID: AppAccessibilityIDs.SourceControl.checkoutOption(mode.rawValue)
                    ) {
                        Task {
                            await sourceControlStore.switchIsolationMode(mode)
                        }
                    }
                }
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.actorFilter)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                isActive: sourceControlStore.sortOrder != .path,
                tooltip: AppStrings.SourceControl.filterMenuTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.filterMenuButton)
    }

    private var refreshChangesButton: some View {
        Button {
            Task {
                await sourceControlStore.scanChanges()
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.refresh)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.SourceControl.refreshTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.refreshButton)
    }

    // MARK: - Незакоммиченные файлы (плоский список)

    @ViewBuilder
    private func uncommittedFilesArea(files: [AgentChangedFileItem]) -> some View {
        if files.isEmpty {
            DSEmptyState(
                systemImage: AppSymbols.gitBranch,
                title: AppStrings.SourceControl.workingTreeClean(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.SourceControl.emptyState
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                uncommittedFilesHeader(count: files.count)
                uncommittedFilesScrollList(files: files)
            }
        }
    }

    private func uncommittedFilesHeader(count: Int) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Text(AppStrings.SourceControl.uncommittedHeader(count, manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
                .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.uncommittedHeader)

            Spacer(minLength: 0)

            Button {
                isCommitPopoverPresented.toggle()
            } label: {
                DSButtonLabel(
                    AppStrings.SourceControl.commitButtonTitle(manager: languageManager),
                    leadingSymbol: AppSymbols.checkmark
                )
            }
            .buttonStyle(.ds(.pill(
                tone: .success,
                size: .m,
                behavior: DSButtonBehavior(
                    isActive: isCommitPopoverPresented,
                    tooltip: AppStrings.SourceControl.commitButtonTooltip(manager: languageManager)
                )
            )))
            .disabled(sourceControlStore.isBusy)
            .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.commitButton)
            .popover(isPresented: $isCommitPopoverPresented, arrowEdge: .bottom) {
                CommitConfirmPopoverView(
                    languageManager: languageManager,
                    isBusy: sourceControlStore.isBusy,
                    onCancel: {
                        isCommitPopoverPresented = false
                    },
                    onCommit: { message in
                        isCommitPopoverPresented = false
                        Task {
                            await sourceControlStore.commitChanges(message: message)
                        }
                    }
                )
            }
        }
    }

    private func uncommittedFilesScrollList(files: [AgentChangedFileItem]) -> some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                ForEach(files, id: \.relativePath) { file in
                    ChangedFileRowView(
                        file: file,
                        languageManager: languageManager,
                        onSelect: {
                            if let sessionID = sourceControlStore.activeSessionID {
                                modalRouter.present(
                                    .diffViewer(sessionID: sessionID, initialFilePath: file.relativePath)
                                )
                            }
                        },
                        onRevert: {
                            Task {
                                await sourceControlStore.revertFile(file)
                            }
                        }
                    )
                    .equatable()
                }
            }
            .padding(.trailing, DSSpacing.xxs)
        }
        .scrollBounceBehavior(.basedOnSize)
        .clipShape(Rectangle())
    }

    // MARK: - Незапушенные коммиты (прижаты к низу, 200pt)

    private func unpushedCommitsSection(commits: [AgentUnpushedCommitItem]) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSDivider()

            HStack(spacing: DSSpacing.xs) {
                Text(AppStrings.SourceControl.unpushedCommitsHeader(commits.count, manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)

                Spacer(minLength: 0)

                pushBranchButton
            }

            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(commits) { commit in
                        HStack(spacing: DSSpacing.xs) {
                            Image(systemName: AppSymbols.contextGraph)
                                .font(DSTypography.caption)
                                .foregroundStyle(theme.textMuted)
                            DSBadge(text: commit.shortHash, tone: .neutral, isMonospaced: true)
                            Text(commit.subject)
                                .font(DSTypography.caption)
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            DiffLineDeltaView(added: commit.addedLines, deleted: commit.deletedLines)
                        }
                        .padding(.vertical, DSSpacing.xxs)
                        .optionalHelp(commit.fullTooltipText)
                    }
                }
                .padding(.trailing, DSSpacing.xxs)
            }
            .scrollBounceBehavior(.basedOnSize)
            .clipShape(Rectangle())
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: ChangesLayoutTokens.unpushedCommitsSectionHeight)
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.unpushedCommitsSection)
    }

    private var pushBranchButton: some View {
        Button {
            Task {
                await sourceControlStore.pushCurrentBranch()
            }
        } label: {
            DSButtonLabel(
                AppStrings.SourceControl.pushButtonTitle(manager: languageManager),
                leadingSymbol: AppSymbols.push
            )
        }
        .buttonStyle(.ds(.pill(
            tone: .warning,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.SourceControl.pushButtonTooltip(manager: languageManager)
            )
        )))
        .disabled(sourceControlStore.isBusy)
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.pushButton)
    }

    // MARK: - Баннеры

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
                        Button {
                            if let sessionID = sourceControlStore.activeSessionID {
                                modalRouter.present(.shadowDryRunReview(sessionID: sessionID))
                            }
                        } label: {
                            DSButtonLabel(AppStrings.SourceControl.shadowInspectDiffButton(manager: languageManager))
                        }
                        .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.shadowInspectButton)
                    }
                )
            }
        }
    }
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

/// Изолированный поповер ввода сообщения коммита: посимвольный набор не перестраивает список изменений и коммитов.
private struct CommitConfirmPopoverView: View {
    @Environment(\.theme) private var theme
    @State private var commitMessageDraft = ""

    let languageManager: LanguageManager
    let isBusy: Bool
    let onCancel: () -> Void
    let onCommit: (String) -> Void

    private var trimmedCommitMessage: String {
        commitMessageDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        DSPopoverContainer {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: AppSymbols.statusSuccess)
                        .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                        .foregroundStyle(theme.statusSuccess)
                    Text(AppStrings.SourceControl.commitPopoverTitle(manager: languageManager))
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                }

                DSTextField(
                    placeholder: AppStrings.SourceControl.commitMessagePlaceholder(manager: languageManager),
                    text: $commitMessageDraft,
                    accessibilityID: AppAccessibilityIDs.SourceControl.commitMessageField,
                    onSubmit: submitCommit
                )

                HStack(spacing: DSSpacing.md) {
                    Spacer(minLength: 0)

                    Button(action: onCancel) {
                        DSButtonLabel(AppStrings.SourceControl.revertAllCancelAction(manager: languageManager))
                    }
                    .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.commitCancelButton)

                    Button(action: submitCommit) {
                        DSButtonLabel(AppStrings.SourceControl.commitButtonTitle(manager: languageManager))
                    }
                    .buttonStyle(.ds(.pill(tone: .success, size: .m)))
                    .disabled(trimmedCommitMessage.isEmpty || isBusy)
                    .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.commitConfirmButton)
                }
            }
            .padding(DSSpacing.xs)
        }
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.commitConfirmPopover)
    }

    private func submitCommit() {
        let message = trimmedCommitMessage
        guard !message.isEmpty else { return }
        commitMessageDraft = ""
        onCommit(message)
    }
}
