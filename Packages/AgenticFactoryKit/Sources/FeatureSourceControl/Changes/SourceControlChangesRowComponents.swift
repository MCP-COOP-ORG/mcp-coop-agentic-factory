// ABOUTME: FeatureSourceControl/Changes/SourceControlChangesRowComponents.swift
// ROLE: Компоненты вкладки изменений: строка файла, RevertConfirmButton поверх DSDestructiveConfirmIconButton, иконки A/M/D и дельта +N / -M.
// BOUNDARIES: Чистые SwiftUI-вьюхи поверх Domain и DesignSystem; без импортов STTextView, AppKit и бизнес-сторов.
// CONTEXT: Используются в SourceControlChangesWidget для плоского списка изменений и секции незапушенных коммитов.

import DesignSystem
import Domain
import SwiftUI

private enum ChangesDeltaTokens {
    static let separator = "/"
}

/// Цель отката для единой кнопки `RevertConfirmButton` (весь рабочий каталог или отдельный файл).
enum RevertTarget {
    case all(Int)
    case file(AgentChangedFileItem)
}

/// Единая красная кнопка отката с подтверждающим поповером поверх `DSDestructiveConfirmIconButton` (`DRY`).
struct RevertConfirmButton: View {
    let target: RevertTarget
    let languageManager: LanguageManager
    var buttonTitle: String?
    var buttonAccessibilityIDOverride: String?
    let onConfirm: () -> Void

    var body: some View {
        switch target {
        case let .all(count):
            DSDestructiveConfirmIconButton(
                title: buttonTitle,
                systemImage: AppSymbols.undo,
                tooltip: AppStrings.SourceControl.diffRevertAllTooltip(manager: languageManager),
                confirmTitle: AppStrings.SourceControl.revertAllConfirmTitle(manager: languageManager),
                confirmMessage: AppStrings.SourceControl.revertAllConfirmMessage(count, manager: languageManager),
                confirmActionTitle: AppStrings.SourceControl.revertAllConfirmAction(manager: languageManager),
                cancelTitle: AppStrings.SourceControl.revertAllCancelAction(manager: languageManager),
                buttonAccessibilityID: buttonAccessibilityIDOverride ?? AppAccessibilityIDs.SourceControl
                    .revertAllButton,
                popoverAccessibilityID: AppAccessibilityIDs.SourceControl.revertAllConfirmPopover,
                confirmAccessibilityID: AppAccessibilityIDs.SourceControl.revertAllConfirmButton,
                cancelAccessibilityID: AppAccessibilityIDs.SourceControl.revertAllCancelButton,
                onConfirm: onConfirm
            )
        case let .file(file):
            DSDestructiveConfirmIconButton(
                title: buttonTitle,
                systemImage: AppSymbols.undo,
                tooltip: AppStrings.SourceControl.diffRevertTooltip(manager: languageManager),
                confirmTitle: AppStrings.SourceControl.revertFileConfirmTitle(manager: languageManager),
                confirmMessage: AppStrings.SourceControl.revertFileConfirmMessage(
                    file.fileName,
                    manager: languageManager
                ),
                confirmActionTitle: AppStrings.SourceControl.revertFileConfirmAction(manager: languageManager),
                cancelTitle: AppStrings.SourceControl.revertAllCancelAction(manager: languageManager),
                buttonAccessibilityID: buttonAccessibilityIDOverride
                    ?? AppAccessibilityIDs.SourceControl.revertFileButton(file.relativePath),
                popoverAccessibilityID: AppAccessibilityIDs.SourceControl.revertFileConfirmPopover(file.relativePath),
                confirmAccessibilityID: AppAccessibilityIDs.SourceControl.revertFileConfirmButton(file.relativePath),
                cancelAccessibilityID: AppAccessibilityIDs.SourceControl.revertFileCancelButton(file.relativePath),
                onConfirm: onConfirm
            )
        }
    }
}

/// Компактная строка изменённого файла: статус-иконка A/M/D, имя файла с оранжевым расширением, дельта строк и кнопка
/// отката. Единый компонент для панели изменений и сайдбара Diff Viewer.
struct ChangedFileRowView: View, Equatable {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let file: AgentChangedFileItem
    let languageManager: LanguageManager
    var isSelected = false
    var accessibilityID: String?
    let onSelect: () -> Void
    let onRevert: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.file.id == rhs.file.id &&
            lhs.file.hasEquivalentContent(to: rhs.file) &&
            lhs.isSelected == rhs.isSelected &&
            lhs.accessibilityID == rhs.accessibilityID &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onSelect) {
                HStack(spacing: DSSpacing.sm) {
                    ChangeKindStatusIcon(kind: file.kind)

                    DSFileNameLabel(
                        fileName: file.fileName,
                        baseColor: (isSelected || isHovered) ? theme.textPrimary : theme.textSecondary
                    )
                    .font(DSTypography.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)

                    Spacer(minLength: DSSpacing.xs)

                    DiffLineDeltaView(added: file.addedLines, deleted: file.deletedLines)
                }
                .padding(.horizontal, DSSpacing.xs)
                .frame(maxWidth: .infinity, minHeight: DSControlMetrics.treeRowHeight, alignment: .leading)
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
            .padding(.trailing, DSSpacing.xs)
            .frame(minHeight: DSControlMetrics.treeRowHeight)
            .contentShape(.rect)
            .pointingHandCursor()
        }
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(isSelected ? theme.surfaceSelected : (isHovered ? theme.surfaceHover : .clear))
                .animation(DSAnimation.hover, value: isHovered)
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .optionalHelp(file.relativePath)
        .accessibilityIdentifier(accessibilityID ?? AppAccessibilityIDs.SourceControl.fileRow(file.relativePath))
    }
}

/// Статус-иконка изменения файла в стиле Xcode Source Control (`A` зелёный, `M` синий, `D` красный).
struct ChangeKindStatusIcon: View {
    @Environment(\.theme) private var theme
    let kind: AgentChangeKind

    var body: some View {
        let color = theme.toneColor(for: changeKindTone(kind))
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
                if added > 0, deleted > 0 {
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
