// ABOUTME: DesignSystem/Primitives/DSMarkdownBlocksView.swift
// ROLE: Единый переиспользуемый рендер Markdown-блоков (заголовки, абзацы, списки, цитаты, разделители и код) с кэшем.
// BOUNDARIES: Чистый презентационный примитив DesignSystem поверх Domain без зависимостей от AppKit, PresentationState и Feature*.
// CONTEXT: Модуль DesignSystem (Primitives) пакета AgenticFactoryKit для унифицированной редакционной типографики во всех фичах.

package import Domain
package import SwiftUI

/// Унифицированный рендер структурированных блоков Markdown с редакционным межстрочным интервалом и ритмом.
package struct DSMarkdownBlocksView: View, Equatable {
    private nonisolated enum Tokens {
        static let headingLineSpacing: CGFloat = 2
        static let bulletDotDiameter: CGFloat = 4.5
        static let bulletTopOffset: CGFloat = 6
        static let blockquoteBackgroundOpacity: Double = 0.55
        static let orderedIndexSuffix = "."
    }

    @Environment(\.theme) private var theme

    private let turnID: UUID
    private let rawText: String
    private let languageManager: LanguageManager
    private let onCopyCode: (String) -> Void

    package init(
        turnID: UUID,
        rawText: String,
        languageManager: LanguageManager = .shared,
        onCopyCode: @escaping (String) -> Void
    ) {
        self.turnID = turnID
        self.rawText = rawText
        self.languageManager = languageManager
        self.onCopyCode = onCopyCode
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.turnID == rhs.turnID &&
            lhs.rawText == rhs.rawText &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    package var body: some View {
        let blocks = DSMarkdownBlockCache.shared.blocks(for: rawText)
        VStack(alignment: .leading, spacing: DSChatMetrics.paragraphSpacing) {
            ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
                blockView(block, isFirst: index == 0)
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: ConversationMarkdownBlock, isFirst: Bool) -> some View {
        switch block {
        case let .heading(_, level, text):
            headingView(level: level, text: text, isFirst: isFirst)
        case let .textParagraph(_, text):
            markdownBodyText(text, color: theme.textPrimary)
        case let .bulletList(_, items):
            bulletListView(items)
        case let .orderedList(_, start, items):
            orderedListView(start: start, items: items)
        case let .blockquote(_, text):
            blockquoteView(text)
        case .thematicBreak:
            DSDivider()
                .padding(.vertical, DSSpacing.xs)
        case let .codeBlock(blockID, language, code):
            codeBlockCard(blockID: blockID, language: language, code: code)
        }
    }

    private func headingView(level: Int, text: String, isFirst: Bool) -> some View {
        let font: Font = switch level {
        case 1: DSTypography.pageTitle
        case 2: DSTypography.sectionTitle
        default: DSTypography.cardTitle
        }
        return Text(DSMarkdownBlockCache.shared.attributed(for: text))
            .font(font)
            .foregroundStyle(theme.textPrimary)
            .lineSpacing(Tokens.headingLineSpacing)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .textSelection(.enabled)
            .padding(.top, isFirst ? .zero : DSSpacing.xs)
    }

    private func markdownBodyText(_ text: String, color: Color) -> some View {
        Text(DSMarkdownBlockCache.shared.attributed(for: text))
            .font(DSTypography.body)
            .foregroundStyle(color)
            .lineSpacing(DSChatMetrics.bodyLineSpacing)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .textSelection(.enabled)
    }

    private func bulletListView(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: DSChatMetrics.listItemSpacing) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: DSSpacing.sm) {
                    Circle()
                        .fill(theme.textMuted)
                        .frame(width: Tokens.bulletDotDiameter, height: Tokens.bulletDotDiameter)
                        .padding(.top, Tokens.bulletTopOffset)
                        .frame(width: DSChatMetrics.listMarkerWidth, alignment: .center)

                    markdownBodyText(item, color: theme.textPrimary)
                }
            }
        }
    }

    private func orderedListView(start: Int, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: DSChatMetrics.listItemSpacing) {
            ForEach(Array(items.enumerated()), id: \.offset) { offset, item in
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                    Text(verbatim: "\(start + offset)\(Tokens.orderedIndexSuffix)")
                        .font(DSTypography.callout.monospacedDigit().weight(.medium))
                        .foregroundStyle(theme.textMuted)
                        .frame(minWidth: DSChatMetrics.listMarkerWidth, alignment: .trailing)

                    markdownBodyText(item, color: theme.textPrimary)
                }
            }
        }
    }

    private func blockquoteView(_ text: String) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.md) {
            Capsule()
                .fill(theme.accentPrimary.opacity(DSOpacity.borderTint))
                .frame(width: DSChatMetrics.blockquoteBarWidth)

            markdownBodyText(text, color: theme.textSecondary)
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(theme.surfaceElevated.opacity(Tokens.blockquoteBackgroundOpacity))
        )
    }

    private func codeBlockCard(blockID: Int, language: String?, code: String) -> some View {
        VStack(alignment: .leading, spacing: .zero) {
            HStack(spacing: DSSpacing.xs) {
                Text(verbatim: language?.trimmedNonEmpty ?? AppStrings.Chat
                    .defaultCodeLanguage(manager: languageManager))
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.textMuted)
                Spacer(minLength: 0)
                DSCopyIconButton(
                    tooltip: AppStrings.Chat.copyCodeTooltip(manager: languageManager),
                    copiedTooltip: AppStrings.Chat.copiedTooltip(manager: languageManager),
                    accessibilityID: AppAccessibilityIDs.Chat.copyCodeButton(turnID: turnID, blockID: blockID)
                ) {
                    onCopyCode(code)
                }
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.xs)
            .background(theme.surfaceElevated)

            DSDivider()

            ScrollView([.horizontal, .vertical]) {
                Text(verbatim: code)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
                    .lineSpacing(DSChatMetrics.codeLineSpacing)
                    .fixedSize(horizontal: true, vertical: true)
                    .textSelection(.enabled)
                    .padding(DSSpacing.lg)
            }
            .frame(maxHeight: DSChatMetrics.codeCardMaxHeight)
            .background(theme.surfaceInput)
        }
        .clipShape(.rect(cornerRadius: DSRadius.md))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
    }
}

/// Ограниченный по объёму `@MainActor` LRU-кэш разобранных Markdown-блоков и `AttributedString`.
package final class DSMarkdownBlockCache {
    private nonisolated enum Limits {
        static let maxEntries = 1024
        static let keySeparator = "|"
    }

    private final class LRUNode<Value> {
        let key: String
        var value: Value
        weak var prev: LRUNode<Value>?
        var next: LRUNode<Value>?

        init(key: String, value: Value) {
            self.key = key
            self.value = value
        }
    }

    private final class LRUStore<Value> {
        private let maxEntries: Int
        private var nodesByKey: [String: LRUNode<Value>] = [:]
        private var head: LRUNode<Value>?
        private var tail: LRUNode<Value>?

        init(maxEntries: Int) {
            self.maxEntries = max(1, maxEntries)
        }

        func contains(_ key: String) -> Bool {
            nodesByKey[key] != nil
        }

        func get(_ key: String) -> Value? {
            guard let node = nodesByKey[key] else { return nil }
            moveToHead(node)
            return node.value
        }

        func set(_ value: Value, for key: String) {
            if let existing = nodesByKey[key] {
                existing.value = value
                moveToHead(existing)
                return
            }
            let node = LRUNode(key: key, value: value)
            nodesByKey[key] = node
            insertAtHead(node)
            if nodesByKey.count > maxEntries {
                evictTail()
            }
        }

        private func moveToHead(_ node: LRUNode<Value>) {
            guard node !== head else { return }
            detach(node)
            insertAtHead(node)
        }

        private func insertAtHead(_ node: LRUNode<Value>) {
            node.prev = nil
            node.next = head
            head?.prev = node
            head = node
            if tail == nil {
                tail = node
            }
        }

        private func detach(_ node: LRUNode<Value>) {
            let prev = node.prev
            let next = node.next
            prev?.next = next
            next?.prev = prev
            if node === head {
                head = next
            }
            if node === tail {
                tail = prev
            }
            node.prev = nil
            node.next = nil
        }

        private func evictTail() {
            guard let victim = tail else { return }
            detach(victim)
            nodesByKey.removeValue(forKey: victim.key)
        }
    }

    package static let shared = DSMarkdownBlockCache()

    private let blocksCache: LRUStore<[ConversationMarkdownBlock]>
    private let attributedCache: LRUStore<AttributedString>
    private let highlightedPromptCache: LRUStore<AttributedString>

    package init(maxEntries: Int = Limits.maxEntries) {
        self.blocksCache = LRUStore(maxEntries: maxEntries)
        self.attributedCache = LRUStore(maxEntries: maxEntries)
        self.highlightedPromptCache = LRUStore(maxEntries: maxEntries)
    }

    package func hasCachedBlocks(for text: String) -> Bool {
        blocksCache.contains(text)
    }

    package func blocks(for text: String) -> [ConversationMarkdownBlock] {
        if let cached = blocksCache.get(text) {
            return cached
        }
        let parsed = ConversationContentParser.parseMarkdownBlocks(from: text)
        blocksCache.set(parsed, for: text)
        return parsed
    }

    package func attributed(for rawText: String) -> AttributedString {
        if let cached = attributedCache.get(rawText) {
            return cached
        }
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        let parsed = (try? AttributedString(markdown: rawText, options: options)) ?? AttributedString(rawText)
        attributedCache.set(parsed, for: rawText)
        return parsed
    }

    package func highlightedPrompt(
        messageID: UUID,
        text: String,
        mentionTokens: [String],
        theme: ThemePalette
    ) -> AttributedString {
        let cacheKey = "\(messageID.uuidString)\(Limits.keySeparator)\(theme.id)"
            + "\(Limits.keySeparator)\(text.count)\(Limits.keySeparator)\(text.hashValue)"
            + "\(Limits.keySeparator)\(mentionTokens.joined(separator: Limits.keySeparator))"
        if let cached = highlightedPromptCache.get(cacheKey) {
            return cached
        }
        var attributed = AttributedString(text)
        attributed.foregroundColor = theme.textPrimary
        for token in mentionTokens {
            var searchStart = attributed.startIndex
            while searchStart < attributed.endIndex,
                  let range = attributed[searchStart...].range(of: token) {
                attributed[range].foregroundColor = theme.accentPrimary
                attributed[range].font = DSTypography.bodyMedium
                searchStart = range.upperBound
            }
        }
        highlightedPromptCache.set(attributed, for: cacheKey)
        return attributed
    }
}
