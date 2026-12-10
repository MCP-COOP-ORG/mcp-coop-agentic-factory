// ABOUTME: DesignSystem/Primitives/DSIconFilterBar.swift
// ROLE: Примитивы правого сайдбара: DSIconFilterBar, DSDestructiveConfirmIconButton и DSFileNameLabel (подсветка расширения).
// BOUNDARIES: Принимает только POD-параметры; запрещены доменные модели, PresentationState и локальные магические числа.
// CONTEXT: Базовые переиспользуемые примитивы DesignSystem для вкладок FeatureDiagnostics и FeatureSourceControl.

package import SwiftUI

/// Описание одного иконочного элемента быстрой фильтрации в `DSIconFilterBar`.
package struct DSIconFilterItem<ID: Hashable & Sendable>: Identifiable, Sendable {
    package let id: ID
    package let systemImage: String
    package let tooltip: String
    package let tone: DSTone?
    package let accessibilityID: String?

    package init(
        id: ID,
        systemImage: String,
        tooltip: String = "",
        tone: DSTone? = nil,
        accessibilityID: String? = nil
    ) {
        self.id = id
        self.systemImage = systemImage
        self.tooltip = tooltip
        self.tone = tone
        self.accessibilityID = accessibilityID
    }
}

/// Плоский ряд `.bare`-иконок быстрой фильтрации на едином стиле `DSButtonStyle` с ведущей кнопкой сброса «Все».
package struct DSIconFilterBar<ID: Hashable & Sendable>: View {
    private let allSystemImage: String
    private let allTooltip: String
    private let allAccessibilityID: String?
    private let items: [DSIconFilterItem<ID>]
    @Binding private var selection: ID?

    package init(
        allSystemImage: String,
        allTooltip: String = "",
        allAccessibilityID: String? = nil,
        items: [DSIconFilterItem<ID>],
        selection: Binding<ID?>
    ) {
        self.allSystemImage = allSystemImage
        self.allTooltip = allTooltip
        self.allAccessibilityID = allAccessibilityID
        self.items = items
        self._selection = selection
    }

    private struct FilterButtonConfig {
        let systemImage: String
        let tooltip: String
        let tone: DSTone?
        let isSelected: Bool
        let accessibilityID: String?
    }

    package var body: some View {
        HStack(spacing: DSSpacing.md) {
            filterButton(
                FilterButtonConfig(
                    systemImage: allSystemImage,
                    tooltip: allTooltip,
                    tone: nil,
                    isSelected: selection == nil,
                    accessibilityID: allAccessibilityID
                ),
                action: { selection = nil }
            )

            ForEach(items) { item in
                let isSelected = selection == item.id
                filterButton(
                    FilterButtonConfig(
                        systemImage: item.systemImage,
                        tooltip: item.tooltip,
                        tone: item.tone,
                        isSelected: isSelected,
                        accessibilityID: item.accessibilityID
                    ),
                    action: {
                        selection = isSelected ? nil : item.id
                    }
                )
            }
        }
    }

    private func filterButton(
        _ config: FilterButtonConfig,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(DSAnimation.micro) {
                action()
            }
        } label: {
            DSButtonLabel(leadingSymbol: config.systemImage)
        }
        .buttonStyle(.ds(.bare(
            tone: config.tone ?? .neutral,
            size: .m,
            behavior: DSButtonBehavior(isActive: config.isSelected, tooltip: config.tooltip)
        )))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .optionalAccessibilityIdentifier(config.accessibilityID)
    }
}

/// Единая красная `.chromeless`-кнопка разрушительного действия с подтверждающим поповером (`DRY` для Revert / Delete).
package struct DSDestructiveConfirmIconButton<ExtraContent: View>: View {
    @Environment(\.theme) private var theme
    @State private var isPresented = false

    private let title: String?
    private let systemImage: String
    private let tooltip: String
    private let confirmTitle: String
    private let confirmMessage: String
    private let confirmActionTitle: String
    private let cancelTitle: String
    private let buttonAccessibilityID: String?
    private let popoverAccessibilityID: String?
    private let confirmAccessibilityID: String?
    private let cancelAccessibilityID: String?
    private let onPopoverWillOpen: (() -> Void)?
    private let extraContent: () -> ExtraContent
    private let onConfirm: () -> Void

    package init(
        title: String? = nil,
        systemImage: String,
        tooltip: String,
        confirmTitle: String,
        confirmMessage: String,
        confirmActionTitle: String,
        cancelTitle: String,
        buttonAccessibilityID: String? = nil,
        popoverAccessibilityID: String? = nil,
        confirmAccessibilityID: String? = nil,
        cancelAccessibilityID: String? = nil,
        onPopoverWillOpen: (() -> Void)? = nil,
        @ViewBuilder extraContent: @escaping () -> ExtraContent,
        onConfirm: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tooltip = tooltip
        self.confirmTitle = confirmTitle
        self.confirmMessage = confirmMessage
        self.confirmActionTitle = confirmActionTitle
        self.cancelTitle = cancelTitle
        self.buttonAccessibilityID = buttonAccessibilityID
        self.popoverAccessibilityID = popoverAccessibilityID
        self.confirmAccessibilityID = confirmAccessibilityID
        self.cancelAccessibilityID = cancelAccessibilityID
        self.onPopoverWillOpen = onPopoverWillOpen
        self.extraContent = extraContent
        self.onConfirm = onConfirm
    }

    package init(
        title: String? = nil,
        systemImage: String,
        tooltip: String,
        confirmTitle: String,
        confirmMessage: String,
        confirmActionTitle: String,
        cancelTitle: String,
        buttonAccessibilityID: String? = nil,
        popoverAccessibilityID: String? = nil,
        confirmAccessibilityID: String? = nil,
        cancelAccessibilityID: String? = nil,
        onConfirm: @escaping () -> Void
    ) where ExtraContent == EmptyView {
        self.init(
            title: title,
            systemImage: systemImage,
            tooltip: tooltip,
            confirmTitle: confirmTitle,
            confirmMessage: confirmMessage,
            confirmActionTitle: confirmActionTitle,
            cancelTitle: cancelTitle,
            buttonAccessibilityID: buttonAccessibilityID,
            popoverAccessibilityID: popoverAccessibilityID,
            confirmAccessibilityID: confirmAccessibilityID,
            cancelAccessibilityID: cancelAccessibilityID,
            onPopoverWillOpen: nil,
            extraContent: { EmptyView() },
            onConfirm: onConfirm
        )
    }

    package var body: some View {
        let presentation: DSButtonPresentation = title == nil ? .bare : .pill
        Button {
            if !isPresented {
                onPopoverWillOpen?()
            }
            isPresented.toggle()
        } label: {
            if let title {
                DSButtonLabel(title, leadingSymbol: systemImage)
            } else {
                DSButtonLabel(leadingSymbol: systemImage)
            }
        }
        .buttonStyle(.ds(DSButtonConfiguration(
            presentation: presentation,
            tone: .danger,
            size: .m,
            behavior: DSButtonBehavior(isActive: isPresented, tooltip: tooltip)
        )))
        .optionalAccessibilityIdentifier(buttonAccessibilityID)
        .dsLazyPopover(isPresented: $isPresented, arrowEdge: .bottom) {
            confirmPopoverContent
        }
    }

    private var confirmPopoverContent: some View {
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

                extraContent()

                HStack(spacing: DSSpacing.md) {
                    Spacer(minLength: 0)

                    Button {
                        isPresented = false
                    } label: {
                        DSButtonLabel(cancelTitle)
                    }
                    .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                    .optionalAccessibilityIdentifier(cancelAccessibilityID)

                    Button {
                        isPresented = false
                        onConfirm()
                    } label: {
                        DSButtonLabel(confirmActionTitle)
                    }
                    .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
                    .optionalAccessibilityIdentifier(confirmAccessibilityID)
                }
            }
            .padding(DSSpacing.xs)
        }
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(popoverAccessibilityID)
    }
}

/// Отображение имени файла с оранжевой подсветкой расширения (`.swift`, `.md`, `.png`) в едином стиле сайдбара.
package struct DSFileNameLabel: View, Equatable {
    private enum Tokens {
        static let extensionDot: Character = "."
        static let pathSeparator: Character = "/"
    }

    @Environment(\.theme) private var theme

    private let stem: String
    private let ext: String
    private let baseColor: Color

    package init(fileName: String, baseColor: Color) {
        let parts = Self.splitFileName(fileName)
        self.stem = parts.stem
        self.ext = parts.ext
        self.baseColor = baseColor
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.stem == rhs.stem && lhs.ext == rhs.ext && lhs.baseColor == rhs.baseColor
    }

    private static func splitFileName(_ fileName: String) -> (stem: String, ext: String) {
        let searchStart = fileName.lastIndex(of: Tokens.pathSeparator)
            .map { fileName.index(after: $0) } ?? fileName.startIndex
        guard let dotIndex = fileName[searchStart...].lastIndex(of: Tokens.extensionDot),
              dotIndex != searchStart else {
            return (fileName, "")
        }
        return (String(fileName[..<dotIndex]), String(fileName[dotIndex...]))
    }

    package var body: some View {
        if ext.isEmpty {
            Text(verbatim: stem)
                .foregroundStyle(baseColor)
        } else {
            HStack(spacing: .zero) {
                Text(verbatim: stem)
                    .foregroundStyle(baseColor)
                    .truncationMode(.middle)
                Text(verbatim: ext)
                    .foregroundStyle(theme.statusWarning)
                    .fixedSize()
            }
            .lineLimit(1)
        }
    }
}
