//
//  AgentDiffViewerModalView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/DiffViewer/Views
//  Центрированное модальное окно мульти-файлового просмотра изменений в стиле Xcode 26 Coding Intelligence (AC-1..AC-5 / SRP / DRY / Zero Magic Numbers)
//

import SwiftUI

/// Центрированное модальное окно мульти-файлового просмотра изменений рабочей области (`AC-1..AC-5`).
/// Рендерит вертикальный поток всех изменённых файлов `A -> Z`, автоматически центрирует выбранную карточку при открытии (`ScrollViewReader`)
/// и предоставляет глобальный футер (`Open in <IDE> / + Add IDE` слева и `Revert All Changes` справа).
public struct AgentDiffViewerModalView: View {
    @Binding var isPresented: Bool
    @Bindable var viewModel: AgentDiffViewerViewModel
    let parentSize: CGSize

    @Environment(\.theme) private var theme

    public init(
        isPresented: Binding<Bool> = .constant(true),
        viewModel: AgentDiffViewerViewModel,
        parentSize: CGSize
    ) {
        self._isPresented = isPresented
        self.viewModel = viewModel
        self.parentSize = parentSize
    }

    private var targetWidth: CGFloat {
        let metrics = theme.dimensions.diffViewer
        return max(metrics.modalMinWidth, parentSize.width * metrics.modalParentScale)
    }

    private var targetHeight: CGFloat {
        let metrics = theme.dimensions.diffViewer
        return max(metrics.modalMinHeight, parentSize.height * metrics.modalParentScale)
    }

    public var body: some View {
        let metrics = theme.dimensions.diffViewer
        let modalShape = RoundedRectangle(cornerRadius: metrics.modalCornerRadius, style: .continuous)

        VStack(spacing: .zero) {
            modalHeader(metrics: metrics)
            AppDivider(.horizontal)
            modalScrollStream(metrics: metrics)
            AppDivider(.horizontal)
            modalFooter(metrics: metrics)
        }
        .frame(width: targetWidth, height: targetHeight)
        .background(theme.surfaceContent)
        .clipShape(modalShape)
        .overlay(
            modalShape.stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.diffViewerModal)
    }

    // MARK: - Верхняя шапка модального окна

    private func modalHeader(metrics: ThemeDimensions.DiffViewer) -> some View {
        HStack(alignment: .center, spacing: theme.dimensions.iconGroupSpacing) {
            Image(systemName: AppSymbols.tabChanges)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.textSecondary)

            Text(AppStrings.diffViewerModalTitle(count: viewModel.documents.count))
                .font(theme.typography.windowTitle)
                .foregroundStyle(theme.textPrimary)

            Spacer(minLength: theme.dimensions.iconGroupSpacing)

            AppIconButton(
                systemImage: AppSymbols.close,
                tooltip: AppStrings.diffViewerCloseTooltip,
                controlSize: .regular,
                imageScale: .medium,
                action: {
                    isPresented = false
                    viewModel.onDismiss?()
                }
            )
            .accessibilityIdentifier(AppAccessibilityIDs.diffViewerCloseButton)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, metrics.headerHorizontalPadding)
        .padding(.vertical, metrics.headerVerticalPadding)
        .background(theme.surfaceSidebar)
    }

    // MARK: - Центральный скролл-поток карточек файлов с автофокусом (AC-1)

    private func modalScrollStream(metrics: ThemeDimensions.DiffViewer) -> some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: metrics.cardSpacing) {
                    ForEach(viewModel.documents) { document in
                        let relativePath = document.fileItem.relativePath
                        AgentDiffFileCardView(
                            document: document,
                            isExpanded: viewModel.isFileExpanded(relativePath),
                            externalIDE: viewModel.externalIDE,
                            isReverting: viewModel.isReverting,
                            onToggleExpand: {
                                viewModel.toggleFileExpansion(relativePath)
                            },
                            onExpandRange: { rangeID in
                                viewModel.expandCollapsedRange(
                                    fileID: document.id,
                                    rangeID: rangeID
                                )
                            },
                            onOpenInIDE: {
                                viewModel.openFileInIDE(document.fileItem)
                            },
                            onRevertFile: {
                                Task {
                                    await viewModel.revertFile(document.fileItem)
                                }
                            }
                        )
                        .id(document.id)
                    }
                }
                .padding(metrics.contentPadding)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .accessibilityIdentifier(AppAccessibilityIDs.diffViewerScrollView)
            .appScrollEdgeFadeTracking(
                state: $viewModel.scrollFadeState,
                fadeHeight: theme.dimensions.inspectorListScrollFadeHeight,
                threshold: theme.dimensions.layoutSubpixelThreshold
            )
            .onAppear {
                scrollToFocusedFile(using: scrollProxy)
            }
            .onChange(of: viewModel.documentLoadGeneration) { _, _ in
                scrollToFocusedFile(using: scrollProxy)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func scrollToFocusedFile(using scrollProxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            scrollProxy.scrollTo(viewModel.initialFocusedFileID, anchor: .top)
        }
    }

    // MARK: - Нижний глобальный футер (AC-4, AC-5 / 100% DRY через AgentDiffActionPillButton)

    private func modalFooter(metrics: ThemeDimensions.DiffViewer) -> some View {
        let hasIDE = viewModel.externalIDE != nil
        let ideSymbol = hasIDE ? AppSymbols.openInExternalIDE : AppSymbols.plus
        let ideTitle = viewModel.externalIDE.map {
            AppStrings.diffViewerOpenInIDEButton(ideName: $0.displayName)
        } ?? AppStrings.diffViewerAddIDEButton
        let ideTooltip = viewModel.externalIDE.map {
            AppStrings.diffViewerOpenProjectInIDETooltip(ideName: $0.displayName)
        } ?? AppStrings.diffViewerAddIDETooltip

        return HStack(alignment: .center, spacing: metrics.cardHeaderItemSpacing) {
            AgentDiffActionPillButton(
                systemImage: ideSymbol,
                title: ideTitle,
                tooltip: ideTooltip,
                role: .neutral,
                accessibilityID: AppAccessibilityIDs.diffViewerIDEActionButton,
                action: {
                    viewModel.performFooterIDEAction()
                }
            )

            Spacer(minLength: metrics.cardHeaderItemSpacing)

            AgentDiffActionPillButton(
                systemImage: AppSymbols.revertChanges,
                title: AppStrings.diffViewerRevertAllButton,
                tooltip: AppStrings.diffViewerRevertAllTooltip,
                role: .destructiveAlways,
                isDisabled: viewModel.isReverting || viewModel.documents.isEmpty,
                accessibilityID: AppAccessibilityIDs.diffViewerRevertAllButton,
                action: {
                    Task {
                        await viewModel.revertAllChanges()
                    }
                }
            )
        }
        .padding(.horizontal, metrics.footerHorizontalPadding)
        .padding(.vertical, metrics.footerVerticalPadding)
        .background(theme.surfaceSidebar)
    }
}
