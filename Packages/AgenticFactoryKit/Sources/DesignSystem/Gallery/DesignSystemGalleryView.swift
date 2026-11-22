// ABOUTME: DesignSystem/Gallery/DesignSystemGalleryView.swift
// ROLE: Интерактивная витрина всех токенов, примитивов и паттернов DesignSystem с живым поиском и превью тем.
// BOUNDARIES: Зависит исключительно от компонентов DesignSystem и Domain; демо-колбэки опциональны для автономной работы в #Preview.
// CONTEXT: Встроенный стенд DesignSystem для визуальной проверки палитр, контролов и интерактивных состояний.

package import SwiftUI

/// Интерактивный стенд компонентов дизайн-системы с поиском по секциям и двумя темами предпросмотра.
package struct DesignSystemGalleryView: View {
    private enum Tokens {
        static let swatchSize: CGFloat = 22
        static let gridMinWidth: CGFloat = 110
        static let tileDemoID = "demo-agent"
        static let treeRootID = "src"
        static let treeChildID = "palette"
        static let filterWarningID = 3
        static let filterErrorID = 4
        static let ringHealthyOuter: Double = 0.78
        static let ringHealthyInner: Double = 0.64
        static let ringWarningOuter: Double = 0.22
        static let ringWarningInner: Double = 0.45
        static let ringCriticalOuter: Double = 0.08
        static let ringCriticalInner: Double = 0.12
    }

    private enum GallerySectionKind: String, CaseIterable {
        case palette
        case buttons
        case inputs
        case badges
        case patterns
    }

    @Environment(\.theme) private var theme

    private let manager: LanguageManager
    private let onTriggerBanner: (() -> Void)?
    private let onTriggerEscalation: (() -> Void)?
    private let onTriggerModal: (() -> Void)?

    @State private var searchQuery = ""
    @State private var toggleValue = true
    @State private var selectedSegment = 0
    @State private var isPopoverPresented = false
    @State private var popoverSelection = "default"
    @State private var isTileSelected = true
    @State private var isTilePinned = true
    @State private var isTreeExpanded = true
    @State private var selectedTreeNode = Tokens.treeChildID
    @State private var visibleChips = ["Swift 6.2", "MainActor", "Liquid Glass"]

    package init(
        manager: LanguageManager = .shared,
        onTriggerBanner: (() -> Void)? = nil,
        onTriggerEscalation: (() -> Void)? = nil,
        onTriggerModal: (() -> Void)? = nil
    ) {
        self.manager = manager
        self.onTriggerBanner = onTriggerBanner
        self.onTriggerEscalation = onTriggerEscalation
        self.onTriggerModal = onTriggerModal
    }

    package var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.xl) {
                headerSection
                DSDivider()

                if matchesSection(.palette, keywords: "palette color theme tone badge") {
                    paletteSection
                }
                if matchesSection(.buttons, keywords: "button icon popover banner modal escalation") {
                    buttonsAndOverlaysSection
                }
                if matchesSection(.inputs, keywords: "input field search toggle segment") {
                    inputsSection
                }
                if matchesSection(.badges, keywords: "surface card chip badge empty divider") {
                    surfacesAndChipsSection
                }
                if matchesSection(.patterns, keywords: "tile tree row banner pattern") {
                    patternsSection
                }
            }
            .padding(DSSpacing.lg)
        }
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.DesignSystem.galleryRoot)
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            HStack(alignment: .top, spacing: DSSpacing.md) {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(AppStrings.DesignSystem.title(manager: manager))
                        .font(DSTypography.pageTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(AppStrings.DesignSystem.subtitle(manager: manager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer(minLength: DSSpacing.md)
                DSBadge(text: theme.id, systemImage: AppSymbols.sparkles, tone: .accent, isMonospaced: true)
            }

            DSTextField(
                placeholder: AppStrings.DesignSystem.searchPlaceholder(manager: manager),
                text: $searchQuery,
                isSearch: true,
                clearTooltip: AppStrings.DesignSystem.clearInputTooltip(manager: manager),
                accessibilityID: AppAccessibilityIDs.DesignSystem.searchField
            )
        }
    }

    private var paletteSection: some View {
        sectionContainer(title: AppStrings.DesignSystem.sectionPalette(manager: manager)) {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: Tokens.gridMinWidth), spacing: DSSpacing.sm)],
                spacing: DSSpacing.sm
            ) {
                paletteSwatch(name: "window", color: theme.surfaceWindow)
                paletteSwatch(name: "content", color: theme.surfaceContent)
                paletteSwatch(name: "elevated", color: theme.surfaceElevated)
                paletteSwatch(name: "input", color: theme.surfaceInput)
                paletteSwatch(name: "accent", color: theme.accentPrimary)
                paletteSwatch(name: "borderStrong", color: theme.borderStrong)
            }

            HStack(spacing: DSSpacing.xs) {
                ForEach(DSTone.allCases, id: \.self) { tone in
                    DSBadge(text: tone.rawValue, tone: tone, isMonospaced: true)
                }
            }
        }
    }

    private var buttonsAndOverlaysSection: some View {
        sectionContainer(title: AppStrings.DesignSystem.sectionButtons(manager: manager)) {
            buttonVariantsRow
            buttonSizesAndPopoverRow
            overlayTriggersRow
        }
    }

    private var buttonVariantsRow: some View {
        HStack(spacing: DSSpacing.md) {
            demoButton("Primary", leadingSymbol: AppSymbols.sparkles, .pill(tone: .accent, size: .m))
            demoButton("Secondary", .pill(tone: .neutral, size: .m))
            demoButton("Ghost", .bare(tone: .neutral, size: .m))
            demoButton("Destructive", .pill(tone: .danger, size: .m))
            demoButton("Disabled", .pill(tone: .neutral, size: .m))
                .disabled(true)
        }
    }

    private var buttonSizesAndPopoverRow: some View {
        HStack(spacing: DSSpacing.md) {
            demoButton("Small", .pill(tone: .neutral, size: .s))
            demoButton("Medium", .pill(tone: .neutral, size: .m))
            demoButton("Large", .pill(tone: .neutral, size: .l))

            Button {} label: { DSButtonLabel(leadingSymbol: AppSymbols.settings) }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .m, behavior: DSButtonBehavior(tooltip: "Settings"))))

            Button {} label: { DSButtonLabel(leadingSymbol: AppSymbols.pinFilled) }
                .buttonStyle(.ds(.bare(
                    tone: .neutral,
                    size: .m,
                    behavior: DSButtonBehavior(isActive: true, tooltip: "Pinned")
                )))

            Button {
                isPopoverPresented.toggle()
            } label: {
                DSButtonLabel(
                    AppStrings.DesignSystem.demoPopoverButton(manager: manager),
                    trailingSymbol: AppSymbols.chevronDown
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m, behavior: DSButtonBehavior(isActive: isPopoverPresented))))
            .accessibilityIdentifier(AppAccessibilityIDs.DesignSystem.demoPopoverButton)
            .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
                popoverDemoContent
            }
        }
    }

    private func demoButton(
        _ title: String,
        leadingSymbol: String? = nil,
        _ configuration: DSButtonConfiguration
    ) -> some View {
        Button {} label: {
            DSButtonLabel(title, leadingSymbol: leadingSymbol)
        }
        .buttonStyle(.ds(configuration))
    }

    private var popoverDemoContent: some View {
        DSPopoverContainer {
            DSPopoverOptionRow(
                title: "Default Policy",
                subtitle: "Balanced sandbox",
                systemImage: AppSymbols.securityShield,
                isSelected: popoverSelection == "default",
                tone: .accent
            ) {
                popoverSelection = "default"
                isPopoverPresented = false
            }
            DSPopoverOptionRow(
                title: "Strict Isolation",
                subtitle: "Read-only workspace",
                systemImage: AppSymbols.bolt,
                isSelected: popoverSelection == "strict",
                tone: .warning
            ) {
                popoverSelection = "strict"
                isPopoverPresented = false
            }
        }
        .padding(DSSpacing.xs)
    }

    @ViewBuilder
    private var overlayTriggersRow: some View {
        if onTriggerBanner != nil || onTriggerEscalation != nil || onTriggerModal != nil {
            HStack(spacing: DSSpacing.md) {
                if let onTriggerBanner {
                    Button(action: onTriggerBanner) {
                        DSButtonLabel(
                            AppStrings.DesignSystem.demoBannerButton(manager: manager),
                            leadingSymbol: AppSymbols.statusInfo
                        )
                    }
                    .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.DesignSystem.demoBannerButton)
                }
                if let onTriggerEscalation {
                    Button(action: onTriggerEscalation) {
                        DSButtonLabel(
                            AppStrings.DesignSystem.demoEscalationButton(manager: manager),
                            leadingSymbol: AppSymbols.securityShield
                        )
                    }
                    .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.DesignSystem.demoEscalationButton)
                }
                if let onTriggerModal {
                    Button(action: onTriggerModal) {
                        DSButtonLabel(
                            AppStrings.DesignSystem.demoModalButton(manager: manager),
                            leadingSymbol: AppSymbols.openExternalApp
                        )
                    }
                    .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.DesignSystem.demoModalButton)
                }
            }
        }
    }

    private var inputsSection: some View {
        sectionContainer(title: AppStrings.DesignSystem.sectionInputs(manager: manager)) {
            DSSegmentedControl(
                items: [
                    DSSegmentItem(id: 0, title: "Graph", systemImage: AppSymbols.gitBranch),
                    DSSegmentItem(id: 1, title: "Terminal", systemImage: AppSymbols.terminal),
                    DSSegmentItem(id: 2, title: "Chat", systemImage: AppSymbols.chatBubble)
                ],
                selection: $selectedSegment
            )

            DSIconFilterBar(
                allSystemImage: AppSymbols.logsEmpty,
                allTooltip: "All",
                items: [
                    DSIconFilterItem(id: 1, systemImage: AppSymbols.statusSuccess, tooltip: "Success", tone: .success),
                    DSIconFilterItem(id: 2, systemImage: AppSymbols.statusInfo, tooltip: "Info", tone: .info),
                    DSIconFilterItem(
                        id: Tokens.filterWarningID,
                        systemImage: AppSymbols.statusWarning,
                        tooltip: "Warning",
                        tone: .warning
                    ),
                    DSIconFilterItem(
                        id: Tokens.filterErrorID,
                        systemImage: AppSymbols.statusError,
                        tooltip: "Error",
                        tone: .danger
                    )
                ],
                selection: Binding(
                    get: { selectedSegment == 0 ? nil : selectedSegment },
                    set: { selectedSegment = $0 ?? 0 }
                )
            )

            DSToggle(
                title: "Strict Sandboxing",
                subtitle: "Route external tool execution through Seatbelt",
                isOn: Binding(get: { toggleValue }, set: { toggleValue = $0 })
            )
        }
    }

    private var surfacesAndChipsSection: some View {
        sectionContainer(title: AppStrings.DesignSystem.sectionBadges(manager: manager)) {
            DSSurfaceCard {
                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    chipsDemoRow
                    DSDivider()
                    concentricRingsDemoRow
                    DSDivider()
                    DSEmptyState(
                        systemImage: AppSymbols.sparkles,
                        title: "No Active Artifacts",
                        subtitle: "Generated files and dry-run patches appear here."
                    )
                }
            }
        }
    }

    private var chipsDemoRow: some View {
        HStack(spacing: DSSpacing.sm) {
            ForEach(visibleChips, id: \.self) { chip in
                DSChip(
                    text: chip,
                    codePrefix: "TAG",
                    tone: .info,
                    onRemove: {
                        visibleChips.removeAll { $0 == chip }
                    }
                )
            }
            if visibleChips.isEmpty {
                Button {
                    visibleChips = ["Swift 6.2", "MainActor", "Liquid Glass"]
                } label: {
                    DSButtonLabel("Reset Chips")
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
            }
        }
    }

    private var concentricRingsDemoRow: some View {
        HStack(spacing: DSSpacing.md) {
            DSConcentricRingsView(
                outerProgress: Tokens.ringHealthyOuter,
                innerProgress: Tokens.ringHealthyInner,
                outerTone: .success,
                innerTone: .teal,
                centerLabel: "78%"
            )
            DSConcentricRingsView(
                outerProgress: Tokens.ringWarningOuter,
                innerProgress: Tokens.ringWarningInner,
                outerTone: .warning,
                innerTone: .teal,
                centerLabel: "22%"
            )
            DSConcentricRingsView(
                outerProgress: Tokens.ringCriticalOuter,
                innerProgress: Tokens.ringCriticalInner,
                outerTone: .danger,
                innerTone: .teal,
                centerLabel: "8%"
            )
        }
    }

    private var patternsSection: some View {
        sectionContainer(title: AppStrings.DesignSystem.sectionPatterns(manager: manager)) {
            DSInfoTile(
                model: DSInfoTileModel(
                    id: Tokens.tileDemoID,
                    codeBadge: "EXEC",
                    title: "Lead Swift Engineer",
                    tone: .accent,
                    isPinned: isTilePinned,
                    isActive: true,
                    activeCount: 2,
                    tags: [
                        DSInfoTileTag(id: "skills", label: "3 skills", systemImage: AppSymbols.cpu, tone: .violet),
                        DSInfoTileTag(id: "mcp", label: "2 MCP", systemImage: AppSymbols.serverRack, tone: .teal)
                    ]
                ),
                isSelected: isTileSelected,
                onSelect: { isTileSelected.toggle() },
                onTogglePin: { isTilePinned.toggle() },
                onAccessoryTap: {}
            )

            treeDemoCard

            DSBanner(
                tone: .warning,
                code: "E_SANDBOX",
                title: "Untrusted Workspace Hook",
                message: "Review SHA-256 digest before executing external pre-tool script."
            )
        }
    }

    private var treeDemoCard: some View {
        DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(spacing: DSSpacing.xxs) {
                DSTreeRow(
                    title: "Sources/DesignSystem",
                    systemImage: AppSymbols.folder,
                    indentLevel: 0,
                    isExpandable: true,
                    isExpanded: isTreeExpanded,
                    isSelected: selectedTreeNode == Tokens.treeRootID,
                    badgeText: "DIR",
                    tone: .info,
                    onToggleExpand: { isTreeExpanded.toggle() },
                    onSelect: { selectedTreeNode = Tokens.treeRootID }
                )
                if isTreeExpanded {
                    DSTreeRow(
                        title: "ThemePalette.swift",
                        subtitle: "22 semantic slots",
                        systemImage: AppSymbols.document,
                        indentLevel: 1,
                        isSelected: selectedTreeNode == Tokens.treeChildID,
                        badgeText: "FILE",
                        tone: .success,
                        onSelect: { selectedTreeNode = Tokens.treeChildID }
                    )
                }
            }
        }
    }

    private func sectionContainer(
        title: String,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            Text(title)
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)
            content()
        }
    }

    private func paletteSwatch(name: String, color: Color) -> some View {
        HStack(spacing: DSSpacing.sm) {
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .fill(color)
                .frame(width: Tokens.swatchSize, height: Tokens.swatchSize)
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                        .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
                )
            Text(name)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(theme.surfaceElevated)
        )
    }

    private func matchesSection(_ kind: GallerySectionKind, keywords: String) -> Bool {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return true }
        return kind.rawValue.contains(trimmed) || keywords.contains(trimmed)
    }
}

#Preview("DesignSystem — Warm Graphite") {
    DesignSystemGalleryView()
        .frame(width: 760, height: 680)
        .appAppearanceEnvironment(palette: .warmGraphite, locale: Locale(identifier: "en"))
}

#Preview("DesignSystem — Light") {
    DesignSystemGalleryView()
        .frame(width: 760, height: 680)
        .appAppearanceEnvironment(palette: .light, locale: Locale(identifier: "en"))
}
