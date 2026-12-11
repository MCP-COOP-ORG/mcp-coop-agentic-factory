// ABOUTME: DesignSystem/Localization/AppStrings+SourceControl.swift
// ROLE: Типизированные строки локализации для списка изменений Git, селектора веток, диффов и dry-run модалок.
// BOUNDARIES: Чистый слой поверх AppStrings.tr / trFormat; запрещены импорты STTextView и PresentationState.
// CONTEXT: Обеспечивает локализованные строки для виджетов, модальных окон и селекторов веток FeatureSourceControl.

package import Domain

package extension AppStrings {
    enum SourceControl {
        package static func changesTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.changes.title", manager: manager)
        }

        package static func workingTreeClean(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.changes.workingTreeClean", manager: manager)
        }

        package static func pushButtonTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.changes.unpushed.pushButton.title", manager: manager)
        }

        package static func pushButtonTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "inspector.changes.unpushed.pushButton.tooltip",
                manager: manager
            )
        }

        package static func unpushedCommitsHeader(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "inspector.changes.unpushedCommits.header",
                manager: manager,
                count
            )
        }

        package static func uncommittedHeader(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "sourceControl.changes.uncommittedHeader",
                manager: manager,
                count
            )
        }

        package static func commitButtonTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.commitButtonTitle",
                manager: manager
            )
        }

        package static func commitButtonTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.commitButtonTooltip",
                manager: manager
            )
        }

        package static func commitPopoverTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.commitPopoverTitle",
                manager: manager
            )
        }

        package static func commitMessagePlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.commitMessagePlaceholder",
                manager: manager
            )
        }

        package static func filterAllTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.sort.all.title", manager: manager)
        }

        package static func filterAllTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.sort.all.tooltip", manager: manager)
        }

        package static func changeKindTitle(_ kind: AgentChangeKind, manager: LanguageManager? = nil) -> String {
            switch kind {
            case .added:
                AppStrings.tr("inspector.sort.changes.added", manager: manager)
            case .modified:
                AppStrings.tr("inspector.sort.changes.modified", manager: manager)
            case .deleted:
                AppStrings.tr("inspector.sort.changes.deleted", manager: manager)
            }
        }

        package static func refreshTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("inspector.changes.refresh.tooltip", manager: manager)
        }

        package static func filterMenuTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.filterTooltip",
                manager: manager
            )
        }

        package static func sortByPath(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sourceControl.changes.sortPath", manager: manager)
        }

        package static func sortByMostChanged(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sourceControl.changes.sortMostChanged", manager: manager)
        }

        package static func revertAllConfirmTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertAllConfirmTitle",
                manager: manager
            )
        }

        package static func revertAllConfirmMessage(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "sourceControl.changes.revertAllConfirmMessage",
                manager: manager,
                count
            )
        }

        package static func revertAllConfirmAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertAllConfirmAction",
                manager: manager
            )
        }

        package static func revertAllCancelAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertAllCancelAction",
                manager: manager
            )
        }

        package static func revertFileConfirmTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertFileConfirmTitle",
                manager: manager
            )
        }

        package static func revertFileConfirmMessage(_ fileName: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "sourceControl.changes.revertFileConfirmMessage",
                manager: manager,
                fileName
            )
        }

        package static func revertFileConfirmAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sourceControl.changes.revertFileConfirmAction",
                manager: manager
            )
        }

        package static func checkoutSelectorTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.selector.tooltip",
                manager: manager
            )
        }

        package static func checkoutDirectTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.checkout.directFolder.title", manager: manager)
        }

        package static func checkoutIsolatedTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.isolatedSnapshot.title",
                manager: manager
            )
        }

        package static func checkoutIsolatedSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.isolatedSnapshot.subtitle",
                manager: manager
            )
        }

        package static func checkoutWorktreeTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.checkout.newWorktree.title", manager: manager)
        }

        package static func checkoutWorktreeSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.newWorktree.subtitle",
                manager: manager
            )
        }

        package static func checkoutScratchBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.checkout.scratch.badge", manager: manager)
        }

        package static func checkoutScratchHeader(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.checkout.scratch.header", manager: manager)
        }

        package static func checkoutScratchSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "workspace.checkout.scratch.subtitle",
                manager: manager
            )
        }

        package static func shadowBannerTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.bannerTitle", manager: manager)
        }

        package static func shadowDeltaSummary(
            created: Int,
            modified: Int,
            deleted: Int,
            manager: LanguageManager? = nil
        ) -> String {
            AppStrings.trFormat(
                "workspace.shadowRun.deltaSummaryFormat",
                manager: manager,
                created,
                modified,
                deleted
            )
        }

        package static func shadowInspectDiffButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.inspectDiffButton", manager: manager)
        }

        package static func shadowApplyButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.applyButton", manager: manager)
        }

        package static func shadowDiscardButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.discardButton", manager: manager)
        }

        package static func diffModalTitle(_ fileCount: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("diffViewer.modal.title", manager: manager, fileCount)
        }

        package static func diffCloseTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.close.tooltip", manager: manager)
        }

        package static func diffBinaryPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.card.binaryPlaceholder", manager: manager)
        }

        package static func diffEmptyPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.card.emptyPlaceholder", manager: manager)
        }

        package static func diffExpandLinesButton(_ hiddenCount: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "diffViewer.card.expandLinesButton",
                manager: manager,
                hiddenCount
            )
        }

        package static func diffRevertButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.card.revertButton", manager: manager)
        }

        package static func diffRevertTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.card.revertTooltip", manager: manager)
        }

        package static func diffOpenFileInIDETooltip(_ ideName: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "diffViewer.card.openFileInIDETooltip",
                manager: manager,
                ideName
            )
        }

        package static func diffAddIDEButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.footer.addIDEButton", manager: manager)
        }

        package static func diffAddIDETooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "diffViewer.footer.addIDETooltip",
                manager: manager
            )
        }

        package static func diffOpenInIDEButton(_ ideName: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("diffViewer.footer.openInIDEButton", manager: manager, ideName)
        }

        package static func diffOpenInIDETooltip(_ ideName: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat(
                "diffViewer.footer.openInIDETooltip",
                manager: manager,
                ideName
            )
        }

        package static func diffRevertAllButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.footer.revertAllButton", manager: manager)
        }

        package static func diffRevertAllTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "diffViewer.footer.revertAllTooltip",
                manager: manager
            )
        }

        package static func shadowNoOutcomeTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("workspace.shadowRun.emptyTitle", manager: manager)
        }

        package static func shadowExitCodeLabel(_ exitCode: Int32, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("workspace.shadowRun.exitCode", manager: manager, exitCode)
        }

        // MARK: - Кнопка контекста #H-N / .context/ и возврата фидбэка

        package static func diffIntentContextButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.contextButton", manager: manager)
        }

        package static func diffIntentContextTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.contextTooltip", manager: manager)
        }

        package static func diffIntentContextPopoverTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.contextPopoverTitle", manager: manager)
        }

        package static func diffIntentModulesHeader(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("diffViewer.intent.modulesHeader", manager: manager, count)
        }

        package static func diffIntentContractsHeader(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("diffViewer.intent.contractsHeader", manager: manager, count)
        }

        package static func diffIntentUntrackedBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.untrackedBadge", manager: manager)
        }

        package static func diffIntentUntrackedCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("diffViewer.intent.untrackedCount", manager: manager, count)
        }

        package static func diffIntentUntrackedTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.untrackedTooltip", manager: manager)
        }

        package static func diffIntentRejectButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.rejectButton", manager: manager)
        }

        package static func diffIntentRejectTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.rejectTooltip", manager: manager)
        }

        package static func diffIntentRejectPopoverTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.rejectPopoverTitle", manager: manager)
        }

        package static func diffIntentRejectPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.rejectPlaceholder", manager: manager)
        }

        package static func diffIntentRejectSubmitButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diffViewer.intent.rejectSubmitButton", manager: manager)
        }

        // MARK: - Сравнение кандидатов спекулятивной гонки (Arena)

        package static func arenaTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sourceControl.arena.title", manager: manager)
        }

        package static func arenaCandidateLabel(_ label: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("sourceControl.arena.candidateLabel", manager: manager, label)
        }

        package static func arenaRecommendedBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sourceControl.arena.recommendedBadge", manager: manager)
        }

        package static func arenaVerificationStatusTitle(
            _ status: SpeculativeRaceVerificationStatus,
            manager: LanguageManager? = nil
        ) -> String {
            switch status {
            case .passed:
                AppStrings.tr("sourceControl.arena.verificationPassed", manager: manager)
            case .failed:
                AppStrings.tr("sourceControl.arena.verificationFailed", manager: manager)
            case .skipped:
                AppStrings.tr("sourceControl.arena.verificationSkipped", manager: manager)
            }
        }

        package static func arenaJudgeLabel(_ formattedScore: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("sourceControl.arena.judgeLabel", manager: manager, formattedScore)
        }

        package static func arenaTokensLabel(_ formattedTokens: String, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("sourceControl.arena.tokensLabel", manager: manager, formattedTokens)
        }

        package static func arenaApplyWinnerButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sourceControl.arena.applyWinnerButton", manager: manager)
        }

        package static func arenaDiscardBothButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sourceControl.arena.discardBothButton", manager: manager)
        }

        package static func arenaRaceInProgress(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sourceControl.arena.raceInProgress", manager: manager)
        }

        package static func arenaDeltaShortSummary(
            created: Int,
            modified: Int,
            deleted: Int,
            manager: LanguageManager? = nil
        ) -> String {
            AppStrings.trFormat(
                "sourceControl.arena.deltaShortSummary",
                manager: manager,
                Int64(created),
                Int64(modified),
                Int64(deleted)
            )
        }
    }
}
