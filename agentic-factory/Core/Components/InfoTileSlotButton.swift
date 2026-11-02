//
//  InfoTileSlotButton.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единая кнопка-слот плитки (`+`, `i`, иконка действия): плоский стиль, курсор-рука, тултип, hover-состояние и accessibility ID (DRY)
//

import SwiftUI

struct InfoTileSlotButton<Label: View>: View {
    let tooltip: String
    let accessibilityID: String
    let action: (() -> Void)?
    private let label: (_ isHovered: Bool) -> Label

    @State private var isHovered = false

    init(
        tooltip: String,
        accessibilityID: String,
        action: (() -> Void)?,
        @ViewBuilder label: @escaping (_ isHovered: Bool) -> Label
    ) {
        self.tooltip = tooltip
        self.accessibilityID = accessibilityID
        self.action = action
        self.label = label
    }

    var body: some View {
        Button {
            action?()
        } label: {
            label(isHovered)
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .help(tooltip)
        .trackHover($isHovered)
        .accessibilityLabel(tooltip)
        .accessibilityIdentifier(accessibilityID)
    }
}
