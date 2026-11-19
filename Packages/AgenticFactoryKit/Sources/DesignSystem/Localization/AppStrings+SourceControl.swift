// ABOUTME: Localized string accessors for source control changes, checkout selector, diff viewer, and shadow dry-run modals.
// ROLE: Isolates source control and diff localization keys inside DesignSystem.
// BOUNDARIES: Uses AppStrings.tr / trFormat and Domain value types only; never imports STTextView or PresentationState.
// CONTEXT: Consumed by FeatureSourceControl widgets and modals.

package import Domain

package extension AppStrings {
    enum SourceControl {
        package static func changesTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.changes.title", default: "Changes", manager: manager)
        }

        package static func workingTreeClean(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.changes.workingTreeClean", default: "Working tree clean", manager: manager)
        }

        package static func pushButtonTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.changes.unpushed.pushButton.title", default: "Push", manager: manager)
        }

        package static func pushButtonTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "inspector.changes.unpushed.pushButton.tooltip",
                default: "Push commits to remote repository",
                manager: manager
            )
        }

        package static func unpushedCommitsHeader(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "inspector.changes.unpushedCommits.header",
                default: "Unpushed Commits (%lld)",
                manager: manager,
                count
            )
        }

        package static func uncommittedHeader(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "sourceControl.changes.uncommittedHeader",
                default: "Uncommitted (%lld)",
                manager: manager,
                count
            )
        }

        package static func commitButtonTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.commitButtonTitle",
                default: "Commit",
                manager: manager
            )
        }

        package static func commitButtonTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.commitButtonTooltip",
                default: "Stage all changes and create a commit",
                manager: manager
            )
        }

        package static func commitPopoverTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.commitPopoverTitle",
                default: "Create Commit",
                manager: manager
            )
        }

        package static func commitMessagePlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.commitMessagePlaceholder",
                default: "Commit message...",
                manager: manager
            )
        }

        package static func filterAllTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.sort.all.title", default: "All", manager: manager)
        }

        package static func filterAllTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.sort.all.tooltip", default: "Show All (Reset Sort)", manager: manager)
        }

        package static func changeKindTitle(_ kind: AgentChangeKind, manager: LanguageManager? = nil) -> String {
            switch kind {
            case .added:
                AppStrings.tr("inspector.sort.changes.added", default: "New Files", manager: manager)
            case .modified:
                AppStrings.tr("inspector.sort.changes.modified", default: "Modified Files", manager: manager)
            case .deleted:
                AppStrings.tr("inspector.sort.changes.deleted", default: "Deleted Files", manager: manager)
            }
        }

        package static func refreshTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.changes.refresh.tooltip", default: "Refresh Changes", manager: manager)
        }

        package static func filterMenuTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.filterTooltip",
                default: "Sort & Workspace Mode",
                manager: manager
            )
        }

        package static func sortByPath(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sourceControl.changes.sortPath", default: "By Path", manager: manager)
        }

        package static func sortByMostChanged(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sourceControl.changes.sortMostChanged", default: "Most Changed", manager: manager)
        }

        package static func revertAllConfirmTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertAllConfirmTitle",
                default: "Revert All Changes?",
                manager: manager
            )
        }

        package static func revertAllConfirmMessage(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "sourceControl.changes.revertAllConfirmMessage",
                default: "Discard uncommitted changes in %lld file(s)? This cannot be undone.",
                manager: manager,
                count
            )
        }

        package static func revertAllConfirmAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertAllConfirmAction",
                default: "Revert All",
                manager: manager
            )
        }

        package static func revertAllCancelAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertAllCancelAction",
                default: "Cancel",
                manager: manager
            )
        }

        package static func revertFileConfirmTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertFileConfirmTitle",
                default: "Revert File Changes?",
                manager: manager
            )
        }

        package static func revertFileConfirmMessage(_ fileName: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "sourceControl.changes.revertFileConfirmMessage",
                default: "Discard uncommitted changes in %@? This cannot be undone.",
                manager: manager,
                fileName
            )
        }

        package static func revertFileConfirmAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertFileConfirmAction",
                default: "Revert",
                manager: manager
            )
        }

        package static func checkoutSelectorTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.selector.tooltip",
                default: "Workspace Branch & Isolation Mode",
                manager: manager
            )
        }

        package static func checkoutDirectTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.checkout.directFolder.title", default: "Direct Project Folder", manager: manager)
        }

        package static func checkoutIsolatedTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.isolatedSnapshot.title",
                default: "Work in an Isolated Snapshot",
                manager: manager
            )
        }

        package static func checkoutIsolatedSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.isolatedSnapshot.subtitle",
                default: "Keeps your project folder untouched (APFS CoW)",
                manager: manager
            )
        }

        package static func checkoutWorktreeTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.checkout.newWorktree.title", default: "Work in a New Worktree", manager: manager)
        }

        package static func checkoutWorktreeSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.newWorktree.subtitle",
                default: "Keeps checkout untouched",
                manager: manager
            )
        }

        package static func checkoutScratchBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.checkout.scratch.badge", default: "Scratch", manager: manager)
        }

        package static func checkoutScratchHeader(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.checkout.scratch.header", default: "Scratch Sandbox (0o700)", manager: manager)
        }

        package static func checkoutScratchSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.scratch.subtitle",
                default: "Isolated temporary workspace outside project folders",
                manager: manager
            )
        }

        package static func shadowBannerTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.bannerTitle", default: "Shadow Dry-Run Review", manager: manager)
        }

        package static func shadowDeltaSummary(
            created: Int,
            modified: Int,
            deleted: Int,
            manager: LanguageManager? = nil
        ) -> String {
            AppStrings.trFormat(
                "workspace.shadowRun.deltaSummaryFormat",
                default: "+%d created, ~%d modified, -%d deleted",
                manager: manager,
                created,
                modified,
                deleted
            )
        }

        package static func shadowInspectDiffButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.inspectDiffButton", default: "Inspect Diff", manager: manager)
        }

        package static func shadowApplyButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.applyButton", default: "Apply Changes", manager: manager)
        }

        package static func shadowDiscardButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.discardButton", default: "Discard", manager: manager)
        }

        package static func diffModalTitle(_ fileCount: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("diffViewer.modal.title", default: "Review Changes (%lld)", manager: manager, fileCount)
        }

        package static func diffCloseTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.close.tooltip", default: "Close Diff Viewer", manager: manager)
        }

        package static func diffBinaryPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.card.binaryPlaceholder", default: "Binary file changed", manager: manager)
        }

        package static func diffEmptyPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.card.emptyPlaceholder", default: "Empty file", manager: manager)
        }

        package static func diffExpandLinesButton(_ hiddenCount: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "diffViewer.card.expandLinesButton",
                default: "Expand %lld hidden lines",
                manager: manager,
                hiddenCount
            )
        }

        package static func diffRevertButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.card.revertButton", default: "Revert", manager: manager)
        }

        package static func diffRevertTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.card.revertTooltip", default: "Revert changes in this file", manager: manager)
        }

        package static func diffOpenFileInIDETooltip(_ ideName: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "diffViewer.card.openFileInIDETooltip",
                default: "Open file in %@",
                manager: manager,
                ideName
            )
        }

        package static func diffAddIDEButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.footer.addIDEButton", default: "Add IDE", manager: manager)
        }

        package static func diffAddIDETooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "diffViewer.footer.addIDETooltip",
                default: "Configure an external IDE in Appearance Settings",
                manager: manager
            )
        }

        package static func diffOpenInIDEButton(_ ideName: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("diffViewer.footer.openInIDEButton", default: "Open in %@", manager: manager, ideName)
        }

        package static func diffOpenInIDETooltip(_ ideName: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "diffViewer.footer.openInIDETooltip",
                default: "Open workspace in %@",
                manager: manager,
                ideName
            )
        }

        package static func diffRevertAllButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.footer.revertAllButton", default: "Revert All Changes", manager: manager)
        }

        package static func diffRevertAllTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "diffViewer.footer.revertAllTooltip",
                default: "Revert all uncommitted changes in the workspace",
                manager: manager
            )
        }

        package static func shadowNoOutcomeTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.emptyTitle", default: "No Pending Shadow Dry-Run", manager: manager)
        }

        package static func shadowExitCodeLabel(_ exitCode: Int32, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("workspace.shadowRun.exitCode", default: "Exit %d", manager: manager, exitCode)
        }
    }
}
