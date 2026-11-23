// ABOUTME: Modal diff viewer widget showing changed files sidebar and unified STTextView diff pane.
// ROLE: Orchestrates file selection, diff loading, collapsed range expansion, revert actions, and external IDE launch.
// BOUNDARIES: Pure SwiftUI entry point; delegates TextKit 2 rendering to STUnifiedDiffTextViewBridge.
// CONTEXT: Presented by ModalRouter for .diffViewer(sessionID:initialFilePath:) destination.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

private enum Metrics {
    static let sidebarWidth: CGFloat = 240
    static let bodyHeight: CGFloat = 520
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
            onClose: {
                sourceControlStore.closeActiveDiff()
                modalRouter.dismissSheet()
            }
        ) {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                modalContent
                    .frame(height: Metrics.bodyHeight)
                DSDivider()
                HStack(spacing: DSSpacing.md) {
                    Spacer(minLength: 0)
                    modalFooter
                }
            }
        }
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffViewerModal)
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

    private var diffDetailPane: some View {
        VStack(spacing: 0) {
            if let file = selectedFile {
                fileHeaderBar(file: file)
                DSDivider()
            }

            if let document = sourceControlStore.activeDiffDocument {
                if document.isBinary {
                    DSEmptyState(
                        systemImage: AppSymbols.binaryDocument,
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
                Button {
                    onOpenInExternalIDE(rootURL.appendingPathComponent(file.relativePath))
                } label: {
                    DSButtonLabel(leadingSymbol: AppSymbols.openExternalApp)
                }
                .buttonStyle(.ds(.bare(
                    tone: .neutral,
                    size: .m,
                    behavior: DSButtonBehavior(
                        tooltip: AppStrings.SourceControl.diffOpenFileInIDETooltip(
                            ide.displayName,
                            manager: languageManager
                        )
                    )
                )))
            }

            Button {
                Task {
                    await sourceControlStore.revertFile(file)
                }
            } label: {
                DSButtonLabel(
                    AppStrings.SourceControl.diffRevertButton(manager: languageManager),
                    leadingSymbol: AppSymbols.undo
                )
            }
            .buttonStyle(.ds(.pill(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.SourceControl.diffRevertTooltip(manager: languageManager)
                )
            )))
            .disabled(sourceControlStore.isBusy)
            .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffViewerRevertFileButton)
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.xs)
        .background(theme.surfaceElevated)
    }

    private var modalFooter: some View {
        HStack(spacing: DSSpacing.md) {
            externalIDEFooterButton

            Spacer(minLength: 0)

            if !sourceControlStore.changedFiles.isEmpty {
                revertAllFooterButton
            }
        }
    }

    @ViewBuilder
    private var externalIDEFooterButton: some View {
        if let ide = settingsStore.externalIDE {
            Button {
                if let rootURL = workspaceRootURL {
                    onOpenInExternalIDE?(rootURL)
                }
            } label: {
                DSButtonLabel(
                    AppStrings.SourceControl.diffOpenInIDEButton(ide.displayName, manager: languageManager),
                    leadingSymbol: AppSymbols.openExternalApp
                )
            }
            .buttonStyle(.ds(.pill(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.SourceControl.diffOpenInIDETooltip(
                        ide.displayName,
                        manager: languageManager
                    )
                )
            )))
            .disabled(onOpenInExternalIDE == nil || workspaceRootURL == nil)
            .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffViewerOpenIDEButton)
        } else {
            Button {
                modalRouter.present(.settings(.appearance))
            } label: {
                DSButtonLabel(
                    AppStrings.SourceControl.diffAddIDEButton(manager: languageManager),
                    leadingSymbol: AppSymbols.settings
                )
            }
            .buttonStyle(.ds(.pill(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.SourceControl.diffAddIDETooltip(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffViewerOpenIDEButton)
        }
    }

    private var revertAllFooterButton: some View {
        Button {
            Task {
                await sourceControlStore.revertAllChanges()
            }
        } label: {
            DSButtonLabel(
                AppStrings.SourceControl.diffRevertAllButton(manager: languageManager),
                leadingSymbol: AppSymbols.undo
            )
        }
        .buttonStyle(.ds(.pill(
            tone: .danger,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.SourceControl.diffRevertAllTooltip(manager: languageManager)
            )
        )))
        .disabled(sourceControlStore.isBusy)
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffViewerRevertAllButton)
    }

    private func loadInitialFileIfNeeded() async {
        let target: AgentChangedFileItem? = if let initialFilePath,
                                               let matched = sourceControlStore.changedFiles
                                                   .first(where: { $0.relativePath == initialFilePath }) {
            matched
        } else {
            sourceControlStore.changedFiles.first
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
