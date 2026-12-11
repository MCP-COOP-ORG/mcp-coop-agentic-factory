// ABOUTME: FeatureSourceControl/DiffViewer/MultiFileDiffViewerModalWidget.swift
// ROLE: Модальный виджет диффов с сайдбаром изменённых файлов и панелью объединённого диффа на базе STTextView.
// BOUNDARIES: Чистый SwiftUI-виджет; изолирует рендеринг TextKit 2 через мост STUnifiedDiffTextViewBridge.
// CONTEXT: Презентуется через ModalRouter для детального просмотра диффов сессии и вызова отката изменений или внешнего IDE.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

private enum Metrics {
    static let sidebarWidth: CGFloat = 240
}

package struct MultiFileDiffViewerModalWidget: View {
    private let sessionID: UUID
    private let initialFilePath: String?
    private let onOpenInExternalIDE: ((URL) -> Void)?

    @Environment(SourceControlStore.self) private var sourceControlStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(WorkbenchEventDispatcher.self) private var eventDispatcher: WorkbenchEventDispatcher?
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

    private var changedRelativePaths: [String] {
        sourceControlStore.changedFiles.map(\.relativePath)
    }

    private var intentMetadataTaskKey: String {
        "\(sessionID.uuidString):\(changedRelativePaths.joined(separator: "\n"))"
    }

    package var body: some View {
        let hasFiles = !sourceControlStore.changedFiles.isEmpty
        DSModalFrame(
            title: AppStrings.SourceControl.diffModalTitle(
                sourceControlStore.changedFiles.count,
                manager: languageManager
            ),
            systemImage: AppSymbols.gitBranch,
            configuration: DSModalConfiguration(
                size: hasFiles ? .extraLarge : .adaptive,
                scrollsContent: !hasFiles
            ),
            onClose: {
                sourceControlStore.closeActiveDiff()
                modalRouter.dismissSheet()
            }
        ) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                modalContent
                modalFooter
                    .padding(.horizontal, DSSpacing.md)
                    .padding(.bottom, DSSpacing.xs)
            }
        }
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffViewerModal)
        .task(id: sessionID) {
            await loadInitialFileIfNeeded()
        }
        .task(id: intentMetadataTaskKey) {
            await sourceControlStore.refreshDiffIntentMetadata(
                for: sessionID,
                paths: changedRelativePaths
            )
        }
    }

    @ViewBuilder
    private var modalContent: some View {
        if sourceControlStore.changedFiles.isEmpty {
            DSEmptyState(
                systemImage: AppSymbols.gitBranch,
                title: AppStrings.SourceControl.workingTreeClean(manager: languageManager)
            )
        } else {
            HStack(spacing: 0) {
                fileSidebar
                    .frame(width: Metrics.sidebarWidth)
                    .frame(maxHeight: .infinity)

                DSDivider(axis: .vertical)

                diffDetailPane
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var fileSidebar: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DSSpacing.xxs) {
                ForEach(sourceControlStore.changedFiles, id: \.relativePath) { file in
                    ChangedFileRowView(
                        file: file,
                        languageManager: languageManager,
                        isSelected: selectedFile?.id == file.id,
                        accessibilityID: AppAccessibilityIDs.SourceControl.diffViewerFileRow(file.relativePath),
                        onSelect: {
                            selectedFileID = file.id
                            Task {
                                await sourceControlStore.loadFileDiff(for: file)
                            }
                        },
                        onRevert: {
                            Task {
                                await sourceControlStore.revertFile(file)
                                await handlePostRevertSelection()
                            }
                        }
                    )
                    .equatable()
                }
            }
            .padding(DSSpacing.sm)
        }
    }

    private var diffDetailPane: some View {
        VStack(spacing: 0) {
            if let file = selectedFile {
                fileHeaderBar(file: file)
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
                        .padding(.horizontal, DSSpacing.md)
                        .padding(.vertical, DSSpacing.sm)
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
    }

    private func fileHeaderBar(file: AgentChangedFileItem) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSFileNameLabel(
                fileName: file.relativePath,
                baseColor: theme.textPrimary
            )
            .font(DSTypography.monoBody)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(minWidth: 0, alignment: .leading)
            .textSelection(.enabled)

            Spacer(minLength: DSSpacing.xs)

            DiffIntentHeaderStripView(
                metadata: sourceControlStore.diffIntentMetadata,
                relativePath: file.relativePath,
                languageManager: languageManager,
                onRejectFeedback: eventDispatcher.map { dispatcher in
                    { feedback in
                        dispatcher.dispatch(.submitDiffHunkFeedback(sessionID: sessionID, feedback: feedback))
                    }
                }
            )
            .fixedSize(horizontal: true, vertical: false)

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
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.xs)
        .overlay(alignment: .bottom) {
            DSDivider()
        }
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
        RevertConfirmButton(
            target: .all(sourceControlStore.changedFiles.count),
            languageManager: languageManager,
            buttonTitle: AppStrings.SourceControl.diffRevertAllButton(manager: languageManager),
            buttonAccessibilityIDOverride: AppAccessibilityIDs.SourceControl.diffViewerRevertAllButton
        ) {
            Task {
                await sourceControlStore.revertAllChanges()
                dismissIfNoChangesRemaining()
            }
        }
        .disabled(sourceControlStore.isBusy)
    }

    private func handlePostRevertSelection() async {
        if sourceControlStore.changedFiles.isEmpty {
            dismissIfNoChangesRemaining()
            return
        }
        if let nextFile = selectedFile {
            selectedFileID = nextFile.id
            await sourceControlStore.loadFileDiff(for: nextFile)
        }
    }

    private func dismissIfNoChangesRemaining() {
        guard sourceControlStore.changedFiles.isEmpty else { return }
        sourceControlStore.closeActiveDiff()
        modalRouter.dismissSheet()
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
