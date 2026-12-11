// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+SourceControl.swift
// ROLE: Канонические accessibility-идентификаторы для списка изменений Git, селектора веток, диффов и модалок dry-run.
// BOUNDARIES: Чистые статические строковые константы и фабричные хелперы строго через AppAccessibilityIDs.scopedID.
// CONTEXT: Предоставляет стабильные UI-селекторы для виджетов и инспекторов контроля версий FeatureSourceControl.

package extension AppAccessibilityIDs {
    enum SourceControl {
        package static let changesRoot = AppAccessibilityIDs.scopedID("sourceControl", "changesRoot")
        package static let filterAll = AppAccessibilityIDs.scopedID("sourceControl", "filterAll")
        package static let filterMenuButton = AppAccessibilityIDs.scopedID("sourceControl", "filterMenuButton")
        package static let refreshButton = AppAccessibilityIDs.scopedID("sourceControl", "refreshButton")
        package static let revertAllButton = AppAccessibilityIDs.scopedID("sourceControl", "revertAllButton")
        package static let revertAllConfirmPopover = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "revertAllConfirmPopover"
        )
        package static let revertAllConfirmButton = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "revertAllConfirmButton"
        )
        package static let revertAllCancelButton = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "revertAllCancelButton"
        )
        package static let emptyState = AppAccessibilityIDs.scopedID("sourceControl", "emptyState")

        package static let checkoutSelectorButton = AppAccessibilityIDs.scopedID("sourceControl", "checkoutSelector")
        package static let checkoutPopover = AppAccessibilityIDs.scopedID("sourceControl", "checkoutPopover")

        package static let shadowBanner = AppAccessibilityIDs.scopedID("sourceControl", "shadowBanner")
        package static let shadowInspectButton = AppAccessibilityIDs.scopedID("sourceControl", "shadowInspectButton")

        package static let unpushedCommitsSection = AppAccessibilityIDs.scopedID("sourceControl", "unpushedCommits")
        package static let pushButton = AppAccessibilityIDs.scopedID("sourceControl", "pushButton")
        package static let uncommittedHeader = AppAccessibilityIDs.scopedID("sourceControl", "uncommittedHeader")
        package static let commitButton = AppAccessibilityIDs.scopedID("sourceControl", "commitButton")
        package static let commitConfirmPopover = AppAccessibilityIDs.scopedID("sourceControl", "commitConfirmPopover")
        package static let commitMessageField = AppAccessibilityIDs.scopedID("sourceControl", "commitMessageField")
        package static let commitConfirmButton = AppAccessibilityIDs.scopedID("sourceControl", "commitConfirmButton")
        package static let commitCancelButton = AppAccessibilityIDs.scopedID("sourceControl", "commitCancelButton")

        package static let diffViewerModal = AppAccessibilityIDs.scopedID("sourceControl", "diffViewerModal")
        package static let diffViewerCloseButton = AppAccessibilityIDs.scopedID("sourceControl", "diffViewerClose")
        package static let diffViewerTextView = AppAccessibilityIDs.scopedID("sourceControl", "diffViewerTextView")
        package static let diffViewerRevertFileButton = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "diffViewerRevertFile"
        )
        package static let diffViewerRevertAllButton = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "diffViewerRevertAll"
        )
        package static let diffViewerOpenIDEButton = AppAccessibilityIDs.scopedID("sourceControl", "diffViewerOpenIDE")

        package static let diffIntentHeaderStrip = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "diffIntentHeaderStrip"
        )
        package static let diffIntentUntrackedBadge = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "diffIntentUntrackedBadge"
        )
        package static let diffIntentRejectButton = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "diffIntentRejectButton"
        )
        package static let diffIntentRejectPopover = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "diffIntentRejectPopover"
        )
        package static let diffIntentRejectField = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "diffIntentRejectField"
        )
        package static let diffIntentRejectSubmitButton = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "diffIntentRejectSubmitButton"
        )
        package static let diffIntentRejectCancelButton = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "diffIntentRejectCancelButton"
        )

        package static let shadowReviewModal = AppAccessibilityIDs.scopedID("sourceControl", "shadowReviewModal")
        package static let shadowReviewCloseButton = AppAccessibilityIDs.scopedID("sourceControl", "shadowReviewClose")
        package static let shadowReviewApplyButton = AppAccessibilityIDs.scopedID("sourceControl", "shadowReviewApply")
        package static let shadowReviewDiscardButton = AppAccessibilityIDs.scopedID(
            "sourceControl",
            "shadowReviewDiscard"
        )
        package static let arenaHeader = AppAccessibilityIDs.scopedID("sourceControl", "arenaHeader")
        package static let arenaApplyWinnerButton = AppAccessibilityIDs.scopedID("sourceControl", "arenaApplyWinner")
        package static let arenaDiscardBothButton = AppAccessibilityIDs.scopedID("sourceControl", "arenaDiscardBoth")

        package static func filterKind(_ kind: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "filterKind", item: kind)
        }

        package static func checkoutOption(_ mode: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "checkoutOption", item: mode)
        }

        package static func directoryNode(_ path: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "directoryNode", item: path)
        }

        package static func fileRow(_ path: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "fileRow", item: path)
        }

        package static func revertFileButton(_ path: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "revertFile", item: path)
        }

        package static func revertFileConfirmPopover(_ path: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "revertFileConfirmPopover", item: path)
        }

        package static func revertFileConfirmButton(_ path: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "revertFileConfirm", item: path)
        }

        package static func revertFileCancelButton(_ path: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "revertFileCancel", item: path)
        }

        package static func diffViewerFileRow(_ path: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "diffViewerFile", item: path)
        }

        package static func diffViewerExpandRangeButton(_ id: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "diffViewerExpandRange", item: id)
        }

        package static func arenaCandidateButton(_ label: String) -> String {
            AppAccessibilityIDs.scopedID("sourceControl", "arenaCandidate", item: label)
        }
    }
}
