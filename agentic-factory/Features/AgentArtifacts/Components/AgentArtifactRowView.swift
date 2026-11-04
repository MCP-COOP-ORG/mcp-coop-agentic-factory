//
//  AgentArtifactRowView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentArtifacts/Components
//  Компактная строка файла-артефакта без иконки слева с переиспользуемым InspectorFileNameTextView, подсветкой расширения (.ext) цветом statusWarning, интерактивным выбором и контекстным меню (Clean Architecture / DRY / Zero Magic Numbers)
//

import SwiftUI

/// Изолированный UI-компонент одной строки файла-артефакта внутри раскрытой группы категории (`Features/AgentArtifacts/Components`).
/// Рендерится в том же визуальном стандарте, что и файлы в `Changes` (переход `textSecondary -> textPrimary` при ховере,
/// подсветка расширения `.ext` цветом `statusWarning`, тултип при усечении), с поддержкой выбора строки и контекстного меню (`100% DRY`).
public struct AgentArtifactRowView: View {
    public let item: AgentArtifactItem
    public let accessibilityID: String
    public let isSelected: Bool
    public var onSelect: (() -> Void)?
    public var onRevealInFinder: (() -> Void)?
    public var onCopyPath: (() -> Void)?

    @State private var isHovered = false

    public init(
        item: AgentArtifactItem,
        accessibilityID: String? = nil,
        isSelected: Bool = false,
        onSelect: (() -> Void)? = nil,
        onRevealInFinder: (() -> Void)? = nil,
        onCopyPath: (() -> Void)? = nil
    ) {
        self.item = item
        self.accessibilityID = accessibilityID ?? "\(AppAccessibilityIDs.inspectorArtifactsRowPrefix)\(item.fileName)"
        self.isSelected = isSelected
        self.onSelect = onSelect
        self.onRevealInFinder = onRevealInFinder
        self.onCopyPath = onCopyPath
    }

    public var body: some View {
        EquatableView(
            content: InspectorFileNameTextView(
                fileName: item.fileName,
                fileExtensionWithDot: item.fileExtensionWithDot,
                isHovered: isHovered || isSelected,
                tooltipText: item.fullTooltipText,
                accessibilityID: accessibilityID
            )
        )
        .inspectorInteractiveFileRowChrome(isHovered: $isHovered, isSelected: isSelected)
        .onTapGesture {
            onSelect?()
        }
        .inspectorFileRowContextMenu(
            filePath: item.artifactFilePath,
            onRevealInFinder: onRevealInFinder != nil ? { _ in onRevealInFinder?() } : nil,
            onCopyPath: onCopyPath != nil ? { _ in onCopyPath?() } : nil
        )
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    let sample = AgentArtifactItem(
        fileName: "implementation_plan.md",
        kind: .plan,
        artifactFilePath: "/tmp/sample/implementation_plan.md"
    )
    return VStack(spacing: theme.dimensions.iconGroupSpacing) {
        AgentArtifactRowView(
            item: sample,
            isSelected: false,
            onSelect: {},
            onRevealInFinder: {},
            onCopyPath: {}
        )
        AgentArtifactRowView(
            item: sample,
            isSelected: true,
            onSelect: {},
            onRevealInFinder: {},
            onCopyPath: {}
        )
    }
    .padding(theme.dimensions.sidebarRowInnerHorizontalPadding)
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}
