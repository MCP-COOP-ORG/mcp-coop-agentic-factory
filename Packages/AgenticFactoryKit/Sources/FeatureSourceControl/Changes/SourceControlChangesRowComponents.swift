// ABOUTME: FeatureSourceControl/Changes/SourceControlChangesRowComponents.swift
// ROLE: Компоненты вкладки изменений: строка файла, единая кнопка отката с подтверждением RevertConfirmButton, иконки A/M/D и дельта +N / -M.
// BOUNDARIES: Чистые SwiftUI-вьюхи поверх Domain и DesignSystem; без импортов STTextView, AppKit и бизнес-сторов.
// CONTEXT: Используются в SourceControlChangesWidget для плоского списка изменений и секции незапушенных коммитов.

import DesignSystem
import Domain
import SwiftUI

private enum ChangesDeltaTokens {
    static let separator = "/"
    static let extensionDot: Character = "."
}

/// Цель отката для единой кнопки `RevertConfirmButton` (весь рабочий каталог или отдельный файл).
enum RevertTarget {
    case all(Int)
    case file(AgentChangedFileItem)
}

/// Единая красная `.chromeless`-кнопка отката с подтверждающим поповером для `Revert All` и отката файла (`DRY`).
struct RevertConfirmButton: View {
    @Environment(\.theme) private var theme
    @State private var isPresented = false

    let target: RevertTarget
    let languageManager: LanguageManager
    let onConfirm: () -> Void

    var body: some View {
        DSIconButton(
            systemImage: AppSymbols.undo,
            tooltip: tooltip,
            variant: .chromeless,
            size: .compact,
            iconSize: DSControlMetrics.barIconSize,
            tone: .danger,
            isActive: isPresented,
            accessibilityID: buttonAccessibilityID
        ) {
            isPresented.toggle()
        }
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            DSPopoverContainer {
                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    HStack(spacing: DSSpacing.xs) {
                        Image(systemName: AppSymbols.statusError)
                            .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                            .foregroundStyle(theme.statusError)
                        Text(confirmTitle)
                            .font(DSTypography.cardTitle)
                            .foregroundStyle(theme.textPrimary)
                    }

                    Text(confirmMessage)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: DSSpacing.xs) {
                        Spacer(minLength: 0)

                        DSButton(
                            title: AppStrings.SourceControl.revertAllCancelAction(manager: languageManager),
                            variant: .secondary,
                            size: .compact,
                            accessibilityID: cancelAccessibilityID
                        ) {
                            isPresented = false
                        }

                        DSButton(
                            title: confirmActionTitle,
                            variant: .destructive,
                            size: .compact,
                            accessibilityID: confirmAccessibilityID
                        ) {
                            isPresented = false
                            onConfirm()
                        }
                    }
                }
                .padding(DSSpacing.xs)
            }
            .accessibilityIdentifier(popoverAccessibilityID)
        }
    }

    private var tooltip: String {
        switch target {
        case .all: AppStrings.SourceControl.diffRevertAllTooltip(manager: languageManager)
        case .file: AppStrings.SourceControl.diffRevertTooltip(manager: languageManager)
        }
    }

    private var confirmTitle: String {
        switch target {
        case .all: AppStrings.SourceControl.revertAllConfirmTitle(manager: languageManager)
        case .file: AppStrings.SourceControl.revertFileConfirmTitle(manager: languageManager)
        }
    }

    private var confirmMessage: String {
        switch target {
        case .all(let count): AppStrings.SourceControl.revertAllConfirmMessage(count, manager: languageManager)
        case .file(let file): AppStrings.SourceControl.revertFileConfirmMessage(file.fileName, manager: languageManager)
        }
    }

    private var confirmActionTitle: String {
        switch target {
        case .all: AppStrings.SourceControl.revertAllConfirmAction(manager: languageManager)
        case .file: AppStrings.SourceControl.revertFileConfirmAction(manager: languageManager)
        }
    }

    private var buttonAccessibilityID: String {
        switch target {
        case .all: AppAccessibilityIDs.SourceControl.revertAllButton
        case .file(let file): AppAccessibilityIDs.SourceControl.revertFileButton(file.relativePath)
        }
    }

    private var popoverAccessibilityID: String {
        switch target {
        case .all: AppAccessibilityIDs.SourceControl.revertAllConfirmPopover
        case .file(let file): AppAccessibilityIDs.SourceControl.revertFileConfirmPopover(file.relativePath)
        }
    }

    private var cancelAccessibilityID: String {
        switch target {
        case .all: AppAccessibilityIDs.SourceControl.revertAllCancelButton
        case .file(let file): AppAccessibilityIDs.SourceControl.revertFileCancelButton(file.relativePath)
        }
    }

    private var confirmAccessibilityID: String {
        switch target {
        case .all: AppAccessibilityIDs.SourceControl.revertAllConfirmButton
        case .file(let file): AppAccessibilityIDs.SourceControl.revertFileConfirmButton(file.relativePath)
        }
    }
}

/// Компактная строка изменённого файла: статус-иконка A/M/D, имя файла с оранжевым расширением, дельта строк и кнопка отката.
struct ChangedFileRowView: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let file: AgentChangedFileItem
    let languageManager: LanguageManager
    let onSelect: () -> Void
    let onRevert: () -> Void

    private var splitFileName: (stem: String, ext: String) {
        guard let dotIndex = file.fileName.lastIndex(of: ChangesDeltaTokens.extensionDot),
              dotIndex != file.fileName.startIndex else {
            return (file.fileName, "")
        }
        return (String(file.fileName[..<dotIndex]), String(file.fileName[dotIndex...]))
    }

    var body: some View {
        let nameParts = splitFileName

        HStack(spacing: DSSpacing.xs) {
            Button(action: onSelect) {
                HStack(spacing: DSSpacing.sm) {
                    ChangeKindStatusIcon(kind: file.kind)

                    fileNameLabel(stem: nameParts.stem, ext: nameParts.ext)
                        .font(DSTypography.callout)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: DSSpacing.xs)

                    DiffLineDeltaView(added: file.addedLines, deleted: file.deletedLines)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .pointingHandCursor()

            RevertConfirmButton(
                target: .file(file),
                languageManager: languageManager,
                onConfirm: onRevert
            )
        }
        .frame(minHeight: DSControlMetrics.treeRowHeight)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(isHovered ? theme.surfaceHover : .clear)
        )
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .optionalHelp(file.relativePath)
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.fileRow(file.relativePath))
    }

    @ViewBuilder
    private func fileNameLabel(stem: String, ext: String) -> some View {
        let baseColor = isHovered ? theme.textPrimary : theme.textSecondary
        if ext.isEmpty {
            Text(stem)
                .foregroundStyle(baseColor)
        } else {
            Text("\(Text(stem).foregroundStyle(baseColor))\(Text(ext).foregroundStyle(theme.statusWarning))")
        }
    }
}

/// Статус-иконка изменения файла в стиле Xcode Source Control (`A` зелёный, `M` синий, `D` красный).
struct ChangeKindStatusIcon: View {
    @Environment(\.theme) private var theme
    let kind: AgentChangeKind

    var body: some View {
        let color = theme.foregroundColor(for: changeKindTone(kind))
        if kind != .modified {
            Image(systemName: changeKindSymbol(kind))
                .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                .symbolRenderingMode(.palette)
                .foregroundStyle(theme.textOnAccent, color)
        } else {
            Image(systemName: changeKindSymbol(kind))
                .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                .foregroundStyle(color)
        }
    }
}

/// Дельта изменённых строк в едином формате (`+415 / -255`, `+15`, `-12`) для файлов и коммитов.
struct DiffLineDeltaView: View {
    @Environment(\.theme) private var theme
    let added: Int
    let deleted: Int

    var body: some View {
        if added > 0 || deleted > 0 {
            HStack(spacing: DSSpacing.xxs) {
                if added > 0 {
                    Text("\(AgentChangeSyntaxTokens.addedLinesPrefix)\(added)")
                        .foregroundStyle(theme.statusSuccess)
                }
                if added > 0 && deleted > 0 {
                    Text(ChangesDeltaTokens.separator)
                        .foregroundStyle(theme.textMuted)
                }
                if deleted > 0 {
                    Text("\(AgentChangeSyntaxTokens.deletedLinesPrefix)\(deleted)")
                        .foregroundStyle(theme.statusError)
                }
            }
            .font(DSTypography.monoMicro)
            .fixedSize()
        }
    }
}

func changeKindSymbol(_ kind: AgentChangeKind) -> String {
    switch kind {
    case .added: AppSymbols.changeAdded
    case .modified: AppSymbols.changeModified
    case .deleted: AppSymbols.changeDeleted
    }
}

func changeKindTone(_ kind: AgentChangeKind) -> DSTone {
    switch kind {
    case .added: .success
    case .modified: .info
    case .deleted: .danger
    }
}
