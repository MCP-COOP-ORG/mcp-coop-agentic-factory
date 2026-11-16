// ABOUTME: Modal diff viewer widget showing changed files sidebar and unified STTextView diff pane.
// ROLE: Orchestrates file selection, diff loading, collapsed range expansion, revert actions, and external IDE launch.
// BOUNDARIES: Pure SwiftUI entry point; delegates TextKit 2 rendering to STUnifiedDiffTextViewBridge.
// CONTEXT: Presented by ModalRouter for .diffViewer(sessionID:initialFilePath:) destination.

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

private enum Metrics {
    static let modalWidth: CGFloat = 920
    static let sidebarWidth: CGFloat = 240
    static let bodyHeight: CGFloat = 520
}

private enum Symbols {
    static let binary = "doc.zipper"
}

package struct MultiFileDiffViewerModalWidget: View {
    private let sessionID: UUID
    private let initialFilePath: String?
    private let onOpenInExternalIDE: ((URL) -> Void)?

    @Environment(SourceControlStore.self) private var sourceControlStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var selectedFileID: UUID?

    package init(
        sessionID: UUID,
        initialFilePath: String?,
        onOpenInExternalIDE: ((URL) -> Void)? = nil
    ) {
        self.sessionID = sessionID
        self.initialFilePath = initialFilePath
        self.onOpenInExternalIDE = onOpenInExternalIDE
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var selectedFile: AgentChangedFileItem? {
        if let selectedFileID,
           let matched = sourceControlStore.changedFiles.first(where: { $0.id == selectedFileID }) {
            return matched
        }
        return sourceControlStore.changedFiles.first
    }

    private var workspaceRootURL: URL? {
        projectsStore.selectedSession?.authority.rootDirectoryURL
    }

    package var body: some View {
        DSModalFrame(
            title: AppStrings.SourceControl.diffModalTitle(
                sourceControlStore.changedFiles.count,
                manager: languageManager
            ),
            systemImage: AppSymbols.gitBranch,
            width: Metrics.modalWidth,
            closeTooltip: AppStrings.SourceControl.diffCloseTooltip(manager: languageManager),
            accessibilityID: AppAccessibilityIDs.SourceControl.diffViewerModal,
            closeAccessibilityID: AppAccessibilityIDs.SourceControl.diffViewerCloseButton,
            onClose: {
                sourceControlStore.closeActiveDiff()
                modalRouter.dismissSheet()
            },
            content: {
                modalContent
                    .frame(height: Metrics.bodyHeight)
            },
            footer: {
                modalFooter
            }
        )
        .task(id: sessionID) {
            await loadInitialFileIfNeeded()
        }
    }

    @ViewBuilder
    private var modalContent: some View {
        if sourceControlStore.changedFiles.isEmpty {
            DSEmptyState(
                systemImage: AppSymbols.gitBranch,
                title: AppStrings.SourceControl.workingTreeClean(manager: languageManager)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(spacing: 0) {
                fileSidebar
                    .frame(width: Metrics.sidebarWidth)

                DSDivider(axis: .vertical)

                diffDetailPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var fileSidebar: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                ForEach(sourceControlStore.changedFiles) { file in
                    DSTreeRow(
                        title: file.fileName,
                        subtitle: file.directoryPath.isEmpty ? nil : file.directoryPath,
                        systemImage: AppSymbols.document,
                        isSelected: selectedFile?.id == file.id,
                        badgeText: "+\(file.addedLines)/-\(file.deletedLines)",
                        tone: tone(for: file.kind),
                        accessibilityID: AppAccessibilityIDs.SourceControl.diffViewerFileRow(file.relativePath)
                    ) {
                        selectedFileID = file.id
                        Task {
                            await sourceControlStore.loadFileDiff(for: file)
                        }
                    }
                }
            }
            .padding(DSSpacing.sm)
        }
        .background(theme.surfaceElevated)
    }

    @ViewBuilder
    private var diffDetailPane: some View {
        VStack(spacing: 0) {
            if let file = selectedFile {
                fileHeaderBar(file: file)
                DSDivider()
            }

            if let document = sourceControlStore.activeDiffDocument {
                if document.isBinary {
                    DSEmptyState(
                        systemImage: Symbols.binary,
                        title: AppStrings.SourceControl.diffBinaryPlaceholder(manager: languageManager)
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if document.segments.isEmpty {
                    DSEmptyState(
                        systemImage: AppSymbols.document,
                        title: AppStrings.SourceControl.diffEmptyPlaceholder(manager: languageManager)
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        STUnifiedDiffTextViewBridge(
                            document: document,
                            languageManager: languageManager
                        ) { rangeID in
                            sourceControlStore.expandCollapsedDiffRange(id: rangeID)
                        }
                        .padding(DSSpacing.md)
                    }
                }
            } else {
                DSEmptyState(
                    systemImage: AppSymbols.document,
                    title: AppStrings.SourceControl.diffEmptyPlaceholder(manager: languageManager)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.surfaceContent)
    }

    private func fileHeaderBar(file: AgentChangedFileItem) -> some View {
        HStack(spacing: DSSpacing.sm) {
            Text(file.relativePath)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 0)

            if let ide = settingsStore.externalIDE, let onOpenInExternalIDE,
               let rootURL = projectsStore.selectedSession?.authority.effectiveRootURL(for: file) {
                DSIconButton(
                    systemImage: AppSymbols.openExternalApp,
                    tooltip: AppStrings.SourceControl.diffOpenFileInIDETooltip(
                        ide.displayName,
                        manager: languageManager
                    ),
                    variant: .outlined,
                    size: .compact
                ) {
                    onOpenInExternalIDE(rootURL.appendingPathComponent(file.relativePath))
                }
            }

            DSButton(
                title: AppStrings.SourceControl.diffRevertButton(manager: languageManager),
                leadingSymbol: AppSymbols.undo,
                variant: .secondary,
                size: .compact,
                isLoading: sourceControlStore.isBusy,
                accessibilityID: AppAccessibilityIDs.SourceControl.diffViewerRevertFileButton
            ) {
                Task {
                    await sourceControlStore.revertFile(file)
                }
            }
            .optionalHelp(AppStrings.SourceControl.diffRevertTooltip(manager: languageManager))
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.xs)
        .background(theme.surfaceElevated)
    }

    private var modalFooter: some View {
        HStack(spacing: DSSpacing.sm) {
            if let ide = settingsStore.externalIDE {
                DSButton(
                    title: AppStrings.SourceControl.diffOpenInIDEButton(ide.displayName, manager: languageManager),
                    leadingSymbol: AppSymbols.openExternalApp,
                    variant: .secondary,
                    size: .regular,
                    isDisabled: onOpenInExternalIDE == nil || workspaceRootURL == nil,
                    accessibilityID: AppAccessibilityIDs.SourceControl.diffViewerOpenIDEButton
                ) {
                    if let rootURL = workspaceRootURL {
                        onOpenInExternalIDE?(rootURL)
                    }
                }
                .optionalHelp(
                    AppStrings.SourceControl.diffOpenInIDETooltip(ide.displayName, manager: languageManager)
                )
            } else {
                DSButton(
                    title: AppStrings.SourceControl.diffAddIDEButton(manager: languageManager),
                    leadingSymbol: AppSymbols.settings,
                    variant: .secondary,
                    size: .regular,
                    accessibilityID: AppAccessibilityIDs.SourceControl.diffViewerOpenIDEButton
                ) {
                    modalRouter.present(.settings)
                }
                .optionalHelp(AppStrings.SourceControl.diffAddIDETooltip(manager: languageManager))
            }

            Spacer(minLength: 0)

            if !sourceControlStore.changedFiles.isEmpty {
                DSButton(
                    title: AppStrings.SourceControl.diffRevertAllButton(manager: languageManager),
                    leadingSymbol: AppSymbols.undo,
                    variant: .destructive,
                    size: .regular,
                    isLoading: sourceControlStore.isBusy,
                    accessibilityID: AppAccessibilityIDs.SourceControl.diffViewerRevertAllButton
                ) {
                    Task {
                        await sourceControlStore.revertAllChanges()
                    }
                }
                .optionalHelp(AppStrings.SourceControl.diffRevertAllTooltip(manager: languageManager))
            }
        }
    }

    private func loadInitialFileIfNeeded() async {
        let target: AgentChangedFileItem?
        if let initialFilePath,
           let matched = sourceControlStore.changedFiles.first(where: { $0.relativePath == initialFilePath }) {
            target = matched
        } else {
            target = sourceControlStore.changedFiles.first
        }

        guard let target else { return }
        selectedFileID = target.id
        await sourceControlStore.loadFileDiff(for: target)
    }

    private func tone(for kind: AgentChangeKind) -> DSTone {
        switch kind {
        case .added: .success
        case .modified: .warning
        case .deleted: .danger
        }
    }
}

#Preview("Multi-File Diff Viewer") {
    let sourceControl = SourceControlStore.previewMock()
    MultiFileDiffViewerModalWidget(
        sessionID: sourceControl.activeSessionID ?? UUID(),
        initialFilePath: nil
    )
    .environment(sourceControl)
    .environment(SettingsStore.previewMock())
    .environment(ProjectsStore.previewMock())
    .environment(ModalRouter.previewMock())
    .environment(LanguageManager.shared)
    .appAppearanceEnvironment(palette: .warmGraphite, locale: .current)
}
