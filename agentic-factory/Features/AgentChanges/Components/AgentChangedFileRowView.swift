//
//  AgentChangedFileRowView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/Components
//  Компактная строка изменённого файла без рамок с иконкой статуса в стиле Xcode Source Control (18pt A / M / D), подсветкой расширения файла (.swift, .json и т.д.) цветом statusWarning, консистентным переходом текста textSecondary -> textPrimary при ховере и изолированными Equatable-сущностями счётчиков (+N / -M) (Clean Architecture / DRY / Zero Magic Numbers)
//

import SwiftUI

public extension AgentDiffLineStatKind {
    /// Семантический цвет счётчика строк диффа из активной темы (`statusSuccess` для `+N`, `statusError` для `-M`).
    func textColor(in theme: any ThemePalette) -> Color {
        switch self {
        case .added:
            return theme.statusSuccess
        case .deleted:
            return theme.statusError
        }
    }
}

/// Единый изолированный `Equatable`-компонент счётчика строк диффа (`+N` или `-M`) без дублирования кода (`100% DRY`).
/// В строке файла монтируются два независимых экземпляра `EquatableView(content: AgentDiffLineStatView(stat: ...))`,
/// поэтому изменение одного счётчика перерисовывает только этот конкретный счётчик, не затрагивая второй счётчик и имя файла.
public struct AgentDiffLineStatView: View, Equatable {
    public let stat: AgentDiffLineStat

    @Environment(\.theme) private var theme

    public init(stat: AgentDiffLineStat) {
        self.stat = stat
    }

    public nonisolated static func == (lhs: AgentDiffLineStatView, rhs: AgentDiffLineStatView) -> Bool {
        lhs.stat == rhs.stat
    }

    public var body: some View {
        if let formattedText = stat.formattedText {
            Text(formattedText)
                .font(theme.typography.logActorBadge)
                .foregroundStyle(stat.kind.textColor(in: theme))
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

/// Отдельный изолированный `Equatable`-компонент заголовка файла (иконка статуса изменения `18pt` в стиле Xcode `A` / `M` / `D` слева,
/// имя файла с консистентным переходом цвета `textSecondary -> textPrimary` при ховере, подсветкой расширения `.ext` цветом `statusWarning` и тултипом только при усечении).
/// Не перерисовывается, если у файла изменились только счётчики добавленных или удалённых строк (`+N` / `-M`).
private struct AgentChangedFileIdentityView: View, Equatable {
    let fileName: String
    let fileExtensionWithDot: String?
    let kind: AgentChangeKind
    let isHovered: Bool
    let tooltipText: String
    let accessibilityID: String

    @Environment(\.theme) private var theme

    nonisolated static func == (lhs: AgentChangedFileIdentityView, rhs: AgentChangedFileIdentityView) -> Bool {
        lhs.fileName == rhs.fileName &&
        lhs.fileExtensionWithDot == rhs.fileExtensionWithDot &&
        lhs.kind == rhs.kind &&
        lhs.isHovered == rhs.isHovered &&
        lhs.tooltipText == rhs.tooltipText &&
        lhs.accessibilityID == rhs.accessibilityID
    }

    private var activeIconOpacity: Double {
        isHovered
            ? AppAnimations.statusIconActiveOpacity
            : AppAnimations.statusIconInactiveOpacity
    }

    var body: some View {
        HStack(alignment: .center, spacing: theme.dimensions.inspectorLogRowItemSpacing) {
            kind.styledStatusIcon(
                in: theme,
                opacity: activeIconOpacity
            )
            .frame(width: theme.dimensions.inspectorChangesStatusBadgeIconWidth, alignment: .center)
            .accessibilityHidden(true)

            AppTruncatedTextView(
                fileName,
                font: theme.typography.logMessage,
                foregroundStyle: isHovered ? theme.textPrimary : theme.textSecondary,
                truncationMode: .tail,
                highlightedSuffix: fileExtensionWithDot,
                highlightedSuffixColor: theme.statusWarning.opacity(activeIconOpacity),
                tooltipText: tooltipText,
                accessibilityID: accessibilityID
            )
        }
    }
}

/// Изолированный UI-компонент одной строки изменённого файла внутри группы папки (`Features/AgentChanges/Components`).
/// Иконка статуса в стиле Xcode + имя файла (`AgentChangedFileIdentityView`), добавленные строки (`item.addedStat`) и удалённые строки (`item.deletedStat`)
/// обёрнуты в независимые `EquatableView`, чтобы изменение одного счётчика не вызывало перерисовку остальных частей строки.
public struct AgentChangedFileRowView: View {
    public let item: AgentChangedFileItem
    public let accessibilityID: String

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    public init(
        item: AgentChangedFileItem,
        accessibilityID: String
    ) {
        self.item = item
        self.accessibilityID = accessibilityID
    }

    public var body: some View {
        let dimensions = theme.dimensions

        HStack(alignment: .center, spacing: dimensions.inspectorLogRowItemSpacing) {
            EquatableView(
                content: AgentChangedFileIdentityView(
                    fileName: item.fileName,
                    fileExtensionWithDot: item.fileExtensionWithDot,
                    kind: item.kind,
                    isHovered: isHovered,
                    tooltipText: item.fullTooltipText,
                    accessibilityID: accessibilityID
                )
            )

            HStack(alignment: .center, spacing: dimensions.iconGroupSpacing) {
                EquatableView(
                    content: AgentDiffLineStatView(stat: item.addedStat)
                )

                if item.showsDiffSeparator {
                    Text(AgentChangedFileItem.diffCountSeparator)
                        .font(theme.typography.logActorBadge)
                        .foregroundStyle(theme.textMuted)
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityHidden(true)
                }

                EquatableView(
                    content: AgentDiffLineStatView(stat: item.deletedStat)
                )
            }
        }
        .padding(.horizontal, dimensions.sidebarRowInnerHorizontalPadding)
        .padding(.vertical, dimensions.inspectorChangesFileRowVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(
                cornerRadius: dimensions.buttonCornerRadius,
                style: .continuous
            )
            .fill(isHovered ? theme.surfaceHover : Color.clear)
        )
        .contentShape(
            RoundedRectangle(
                cornerRadius: dimensions.buttonCornerRadius,
                style: .continuous
            )
        )
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}
