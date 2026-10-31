//
//  AgentArtifactRowView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentArtifacts/Components
//  Компактная строка файла-артефакта без иконки слева с переиспользуемым InspectorFileNameTextView и подсветкой расширения (.ext) цветом statusWarning (Clean Architecture / DRY / Zero Magic Numbers)
//

import SwiftUI

/// Изолированный UI-компонент одной строки файла-артефакта внутри раскрытой группы категории (`Features/AgentArtifacts/Components`).
/// Рендерится в том же визуальном стандарте, что и файлы в `Changes` (переход `textSecondary -> textPrimary` при ховере,
/// подсветка расширения `.ext` цветом `statusWarning`, тултип при усечении), но без левой иконки и без счётчиков диффа (`100% DRY`).
public struct AgentArtifactRowView: View {
    public let item: AgentArtifactItem
    public let accessibilityID: String

    @State private var isHovered = false

    public init(
        item: AgentArtifactItem,
        accessibilityID: String
    ) {
        self.item = item
        self.accessibilityID = accessibilityID
    }

    public var body: some View {
        EquatableView(
            content: InspectorFileNameTextView(
                fileName: item.fileName,
                fileExtensionWithDot: item.fileExtensionWithDot,
                isHovered: isHovered,
                tooltipText: item.fullTooltipText,
                accessibilityID: accessibilityID
            )
        )
        .inspectorInteractiveFileRowChrome(isHovered: $isHovered)
    }
}
