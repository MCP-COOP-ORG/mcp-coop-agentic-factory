// ABOUTME: FeatureOrchestration/Context/ContextGraphNodePopoverView.swift
// ROLE: Поповер «Паспорт узла» по клику на узел (суть, чипы границ/TechStack, раскрываемые ошибки/файлы/AST/связи и быстрые действия).
// BOUNDARIES: Чистый SwiftUI View в DSPopoverContainer; делегирует Obsidian в OrchestrationStore и @Mention в PromptComposerStore.
// CONTEXT: Реализует третий уровень Progressive Disclosure (Click Popover) без вываливания всего Markdown.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Компактный поповер-паспорт выбранного узла графа контекста.
struct ContextGraphNodePopoverView: View {
    private enum Tokens {
        static let popoverWidth: CGFloat = DSControlMetrics.popoverInspectorWidth
        static let maxBodyScrollHeight: CGFloat = DSControlMetrics.popoverMaxBodyHeight
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(PromptComposerStore.self) private var promptComposerStore: PromptComposerStore?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let projectedNode: ContextGraphProjectedNode
    let techStack: [TechStackItemDescriptor]
    let hitCount: Int
    let isPinned: Bool
    let onTogglePin: () -> Void
    let onSelectRelationTarget: (String) -> Void
    let onDismiss: () -> Void

    @State private var isIssuesExpanded = true
    @State private var isFilesExpanded = false
    @State private var isRelationsExpanded = false
    @State private var bodyContentHeight: CGFloat = 0

    init(
        projectedNode: ContextGraphProjectedNode,
        techStack: [TechStackItemDescriptor],
        hitCount: Int,
        isPinned: Bool,
        onTogglePin: @escaping () -> Void,
        onSelectRelationTarget: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.projectedNode = projectedNode
        self.techStack = techStack
        self.hitCount = hitCount
        self.isPinned = isPinned
        self.onTogglePin = onTogglePin
        self.onSelectRelationTarget = onSelectRelationTarget
        self.onDismiss = onDismiss
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var node: ContextGraphNodeDescriptor {
        projectedNode.node
    }

    var body: some View {
        DSPopoverContainer(width: Tokens.popoverWidth, surface: .nativeGlass) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                headerSection
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.sm) {
                        metadataRow
                        summaryAndChipsSection
                        collapsibleSections
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newHeight in
                        if newHeight > 0 {
                            bodyContentHeight = newHeight
                        }
                    }
                }
                .frame(height: bodyContentHeight > 0 ? min(bodyContentHeight, Tokens.maxBodyScrollHeight) : nil)
                .scrollDisabled(bodyContentHeight <= Tokens.maxBodyScrollHeight)
                DSDivider()
                footerActions
            }
        }
        .animation(DSAnimation.panelSpring, value: bodyContentHeight)
        .onExitCommand(perform: onDismiss)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphNodePopover)
    }

    // MARK: - Секции паспорта узла

    private var headerSection: some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(
                text: node.kind.codeBadge,
                tone: theme.tone(for: node.kind),
                isMonospaced: true
            )
            Text(node.title)
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            Spacer()
            if !node.validationIssues.isEmpty {
                DSBadge(
                    text: AppStrings.Orchestration.contextIssues(
                        node.validationIssues.count,
                        manager: languageManager
                    ),
                    tone: node.worstValidationStatus == .error ? .danger : .warning
                )
            }
            HStack(spacing: DSSpacing.md) {
                Button(action: onTogglePin) {
                    DSButtonLabel(leadingSymbol: isPinned ? AppSymbols.pinFilled : AppSymbols.pin)
                }
                .buttonStyle(.ds(.bare(
                    tone: .neutral,
                    size: .m,
                    behavior: DSButtonBehavior(
                        isActive: isPinned,
                        tooltip: isPinned
                            ? AppStrings.ContextGraph.nodeUnpinTooltip(manager: languageManager)
                            : AppStrings.ContextGraph.nodePinTooltip(manager: languageManager)
                    )
                )))

                Button(action: onDismiss) {
                    DSButtonLabel(leadingSymbol: AppSymbols.close)
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .m)))
            }
        }
    }

    private var metadataRow: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(node.relativeDisplayPath)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)

            HStack(spacing: DSSpacing.xs) {
                DSBadge(
                    text: AppStrings.Orchestration.contextTokens(node.markdownTokens, manager: languageManager),
                    tone: .neutral,
                    isMonospaced: true
                )
                DSBadge(
                    text: AppStrings.ContextGraph.nodeQueryTokens(node.querySliceTokens, manager: languageManager),
                    tone: .info,
                    isMonospaced: true
                )
                if hitCount > 0 {
                    DSBadge(
                        text: AppStrings.ContextGraph.nodeHits(hitCount, manager: languageManager),
                        tone: .teal,
                        isMonospaced: true
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var summaryAndChipsSection: some View {
        if !node.summaryText.isEmpty {
            Text(node.summaryText)
                .font(DSTypography.body)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        if node.kind == .index, !techStack.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.xs) {
                    ForEach(techStack) { item in
                        DSChip(text: item.name, systemImage: AppSymbols.techStack, tone: .accent)
                    }
                }
            }
        } else if let boundary = node.boundary, !boundary.isEmpty {
            let chips = [boundary.unit, boundary.execution, boundary.visibility]
                .filter { !$0.isEmpty } + boundary.constraints
            if !chips.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DSSpacing.xs) {
                        ForEach(chips, id: \.self) { chip in
                            DSChip(text: chip, tone: .accent)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var collapsibleSections: some View {
        let groupedFiles = groupedFileEntries
        let missingFiles = node.missingSourceFiles + node.missingTestFiles
        let totalFiles = groupedFiles.count + missingFiles.count

        if !node.validationIssues.isEmpty || totalFiles > 0 || !node.relations.isEmpty {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                if !node.validationIssues.isEmpty {
                    collapsibleSection(
                        title: AppStrings.Orchestration.contextIssues(
                            node.validationIssues.count,
                            manager: languageManager
                        ),
                        titleColor: node.worstValidationStatus == .error ? theme.statusError : theme.statusWarning,
                        isExpanded: Binding(get: { isIssuesExpanded }, set: { isIssuesExpanded = $0 })
                    ) {
                        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                            ForEach(Array(node.validationIssues.enumerated()), id: \.offset) { _, issue in
                                Text(issue.message)
                                    .font(DSTypography.caption)
                                    .foregroundStyle(issue.severity == .error ? theme.statusError : theme.statusWarning)
                            }
                        }
                        .padding(.top, DSSpacing.xxs)
                    }
                }

                if totalFiles > 0 {
                    collapsibleSection(
                        title: AppStrings.ContextGraph.nodeFilesAndTests(totalFiles, manager: languageManager),
                        titleColor: theme.textPrimary,
                        isExpanded: Binding(get: { isFilesExpanded }, set: { isFilesExpanded = $0 })
                    ) {
                        filesListContent(groupedFiles: groupedFiles, missingFiles: missingFiles)
                    }
                }

                if !node.relations.isEmpty {
                    collapsibleSection(
                        title: AppStrings.Orchestration.contextRelationsHeader(manager: languageManager),
                        titleColor: theme.textPrimary,
                        isExpanded: Binding(get: { isRelationsExpanded }, set: { isRelationsExpanded = $0 })
                    ) {
                        relationsListContent
                    }
                }
            }
        }
    }

    private func collapsibleSection(
        title: String,
        titleColor: Color,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(DSAnimation.panelSpring) {
                    isExpanded.wrappedValue.toggle()
                }
            } label: {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: isExpanded.wrappedValue ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                        .font(DSTypography.microBadge)
                        .foregroundStyle(theme.textMuted)
                    Text(title)
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(titleColor)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .pointingHandCursor()

            if isExpanded.wrappedValue {
                content()
                    .padding(.leading, DSSpacing.md)
            }
        }
    }

    private var groupedFileEntries: [(path: String, symbols: [SwiftASTSymbolDescriptor])] {
        let symbolsByPath = Dictionary(grouping: node.astSymbols, by: \.relativeFilePath)
        var orderedPaths = node.sourceFiles + node.testFiles
        let knownSet = Set(orderedPaths)
        let extraPaths = symbolsByPath.keys.filter { !knownSet.contains($0) }.sorted()
        orderedPaths.append(contentsOf: extraPaths)
        return orderedPaths.map { path in
            let symbols = (symbolsByPath[path] ?? []).sorted { $0.lineNumber < $1.lineNumber }
            return (path: path, symbols: symbols)
        }
    }

    private func filesListContent(
        groupedFiles: [(path: String, symbols: [SwiftASTSymbolDescriptor])],
        missingFiles: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            ForEach(groupedFiles, id: \.path) { entry in
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    Text(entry.path)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(entry.path)

                    ForEach(entry.symbols) { symbol in
                        HStack(spacing: DSSpacing.xs) {
                            Image(systemName: AppSymbols.astSymbol)
                                .font(DSTypography.microBadge)
                                .foregroundStyle(theme.accentViolet)
                            Text(symbol.kind.rawValue)
                                .font(DSTypography.monoCaption)
                                .foregroundStyle(theme.textMuted)
                            Text(symbol.name)
                                .font(DSTypography.monoCaption)
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                            Spacer()
                            Text("\(SwiftASTSyntaxTokens.lineAnchorPrefix)\(symbol.lineNumber)")
                                .font(DSTypography.monoCaption)
                                .foregroundStyle(theme.textMuted)
                        }
                        .padding(.leading, DSSpacing.md)
                    }
                }
            }
            ForEach(missingFiles, id: \.self) { missing in
                HStack(spacing: DSSpacing.xs) {
                    Text(missing)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.statusError)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(missing)
                    DSBadge(
                        text: AppStrings.ContextGraph.nodeMissingTag(manager: languageManager),
                        tone: .danger
                    )
                }
            }
        }
        .padding(.top, DSSpacing.xxs)
    }

    private var relationsListContent: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            ForEach(Array(node.relations.enumerated()), id: \.offset) { _, relation in
                HStack(spacing: DSSpacing.xs) {
                    DSBadge(
                        text: relation.kind.rawValue,
                        tone: relation.isBroken ? .danger : .neutral,
                        isMonospaced: true
                    )
                    if let targetID = relation.resolvedNodeID, !relation.isBroken {
                        Button {
                            onSelectRelationTarget(targetID)
                        } label: {
                            Text(relation.rawTarget)
                                .font(DSTypography.monoCaption)
                                .foregroundStyle(theme.accentPrimary)
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .pointingHandCursor()
                    } else {
                        Text(relation.rawTarget)
                            .font(DSTypography.monoCaption)
                            .foregroundStyle(relation.isBroken ? theme.statusError : theme.textMuted)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.top, DSSpacing.xxs)
    }

    private var footerActions: some View {
        HStack(spacing: DSSpacing.md) {
            Button {
                orchestrationStore.openContextNodeInObsidian(node)
            } label: {
                DSButtonLabel(
                    AppStrings.ContextGraph.nodeOpenInObsidian(manager: languageManager),
                    leadingSymbol: AppSymbols.openInObsidian
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphOpenObsidianButton)

            Button {
                orchestrationStore.focusContextGraphLocally(on: node.id, hops: ContextGraphTokens.defaultQueryDepth)
            } label: {
                DSButtonLabel(
                    AppStrings.ContextGraph.nodeLocalFocus(manager: languageManager),
                    leadingSymbol: AppSymbols.localFocus
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphLocalFocusButton)

            Spacer()

            if let promptComposerStore {
                Button {
                    let candidate = orchestrationStore.makeAtMentionCandidate(for: node)
                    promptComposerStore.applyAtMentionCandidate(candidate)
                    onDismiss()
                } label: {
                    DSButtonLabel(
                        AppStrings.ContextGraph.nodeMention(manager: languageManager),
                        leadingSymbol: AppSymbols.mention
                    )
                }
                .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphMentionButton)
            }
        }
    }
}
