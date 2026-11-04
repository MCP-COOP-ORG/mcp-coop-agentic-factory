//
//  AgentChangedFileRowView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/Components
//  Компактная строка изменённого файла без рамок с иконкой статуса в стиле Xcode Source Control (18pt A / M / D), переиспользуемым InspectorFileNameTextView и изолированными Equatable-счётчиками (+N / -M) (Clean Architecture / DRY / Zero Magic Numbers)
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

    public static func == (lhs: AgentDiffLineStatView, rhs: AgentDiffLineStatView) -> Bool {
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

/// Единый переиспользуемый блок парных счётчиков диффа (`+N / -M`) справа в строке файла или незапушенного коммита (`100% DRY`).
public struct AgentDiffLineStatsPairView<Item: AgentDiffLineMetricsItem>: View {
    public let item: Item

    @Environment(\.theme) private var theme

    public init(item: Item) {
        self.item = item
    }

    public var body: some View {
        HStack(alignment: .center, spacing: theme.dimensions.iconGroupSpacing) {
            EquatableView(
                content: AgentDiffLineStatView(stat: item.addedStat)
            )

            if item.showsDiffSeparator {
                Text(AgentChangeSyntaxTokens.diffCountSeparator)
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
}

/// Отдельный изолированный `Equatable`-компонент заголовка файла (иконка статуса изменения `18pt` в стиле Xcode `A` / `M` / `D` слева
/// + общий `InspectorFileNameTextView` с подсветкой расширения `.ext` цветом `statusWarning`).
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

            InspectorFileNameTextView(
                fileName: fileName,
                fileExtensionWithDot: fileExtensionWithDot,
                isHovered: isHovered,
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
    public let isSelected: Bool
    public var onSelect: (() -> Void)?

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    public init(
        item: AgentChangedFileItem,
        accessibilityID: String,
        isSelected: Bool = false,
        onSelect: (() -> Void)? = nil
    ) {
        self.item = item
        self.accessibilityID = accessibilityID
        self.isSelected = isSelected
        self.onSelect = onSelect
    }

    public var body: some View {
        let dimensions = theme.dimensions
        let isHighlighted = isHovered || isSelected

        HStack(alignment: .center, spacing: dimensions.inspectorLogRowItemSpacing) {
            EquatableView(
                content: AgentChangedFileIdentityView(
                    fileName: item.fileName,
                    fileExtensionWithDot: item.fileExtensionWithDot,
                    kind: item.kind,
                    isHovered: isHighlighted,
                    tooltipText: item.fullTooltipText,
                    accessibilityID: accessibilityID
                )
            )

            AgentDiffLineStatsPairView(item: item)
        }
        .inspectorInteractiveFileRowChrome(isHovered: $isHovered, isSelected: isSelected)
        .onTapGesture {
            onSelect?()
        }
    }
}

/// Изолированный UI-компонент одной строки незапушенного коммита в нижней секции (`160pt`) вкладки `Inspector -> Changes` (`AC-9`, `AC-10`).
/// Переиспользует `AgentDiffLineStatsPairView` (`+N / -M`), `AppTruncatedTextView` и `.inspectorInteractiveFileRowChrome(...)` (`100% DRY`).
public struct AgentUnpushedCommitRowView: View {
    public let item: AgentUnpushedCommitItem
    public let accessibilityID: String

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    public init(
        item: AgentUnpushedCommitItem,
        accessibilityID: String
    ) {
        self.item = item
        self.accessibilityID = accessibilityID
    }

    public var body: some View {
        let dimensions = theme.dimensions

        HStack(alignment: .center, spacing: dimensions.inspectorLogRowItemSpacing) {
            Image(systemName: AppSymbols.gitCommit)
                .font(theme.typography.logMessage)
                .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)
                .frame(width: dimensions.inspectorChangesFileIconWidth, alignment: .center)
                .accessibilityHidden(true)

            Text(item.shortHash)
                .font(theme.typography.logActorBadge)
                .foregroundStyle(theme.textMuted)
                .fixedSize(horizontal: true, vertical: false)

            AppTruncatedTextView(
                item.subject,
                font: theme.typography.logMessage,
                foregroundStyle: isHovered ? theme.textPrimary : theme.textSecondary,
                tooltipText: item.fullTooltipText,
                accessibilityID: accessibilityID
            )

            AgentDiffLineStatsPairView(item: item)
        }
        .inspectorInteractiveFileRowChrome(isHovered: $isHovered)
    }
}
