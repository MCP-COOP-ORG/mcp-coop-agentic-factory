// ABOUTME: PresentationState/PromptComposerStore.swift
// ROLE: Изолированный реактивный стор ввода промпта, автодополнения / и @, вложений и голосовой диктовки.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и любые мутации ChatSessionStore при печати текста.
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit.

package import Domain
package import Foundation
package import Observation

private enum PromptComposerTokens {
    static let trailingInsertionSpace = " "
}

/// Справочники автодополнения `/` слэш-команд и `@`-упоминаний для инпута промпта.
package struct PromptAutocompleteCatalogs: Equatable {
    package var slashCommands: [SlashCommandDescriptor]
    package var atMentions: [AtMentionCandidateDescriptor]

    package init(
        slashCommands: [SlashCommandDescriptor] = [],
        atMentions: [AtMentionCandidateDescriptor] = []
    ) {
        self.slashCommands = slashCommands
        self.atMentions = atMentions
    }

    package static let empty = PromptAutocompleteCatalogs()

    package static let previewSample = PromptAutocompleteCatalogs(
        slashCommands: PresentationPreviewSeeds.sampleSlashCommands,
        atMentions: PresentationPreviewSeeds.sampleAtMentions
    )
}

/// Прикреплённый пользователем файл или изображение в черновике промпта до отправки хода.
package struct ComposerAttachmentDraft: Identifiable, Equatable {
    package let id: UUID
    package let fileURL: URL
    package let mode: PromptContextAttachmentMode
    package let displayName: String
    package let byteCount: Int

    package init(
        id: UUID = UUID(),
        fileURL: URL,
        mode: PromptContextAttachmentMode = .files,
        displayName: String? = nil,
        byteCount: Int = 0
    ) {
        self.id = id
        self.fileURL = fileURL
        self.mode = mode
        self.displayName = displayName ?? fileURL.lastPathComponent
        self.byteCount = byteCount
    }
}

/// Порт загрузки справочников автодополнения, выбора вложений и голосовой диктовки (`Struct Witness`).
package struct PromptComposerActionPort {
    package typealias VoiceStartHandler =
        @MainActor (_ onSegment: @escaping (SpeechTranscriptionSegment) -> Void) async throws -> Void

    package var loadAutocompleteCatalogs: @MainActor (_ sessionID: UUID?) async throws -> PromptAutocompleteCatalogs
    package var pickAttachmentFiles: @MainActor (_ mode: PromptContextAttachmentMode) async -> [ComposerAttachmentDraft]
    package var startVoiceRecording: VoiceStartHandler
    package var stopVoiceRecording: @MainActor () async -> Void

    package init(
        loadAutocompleteCatalogs: @escaping @MainActor (_ sessionID: UUID?) async throws
            -> PromptAutocompleteCatalogs = { _ in .empty },
        pickAttachmentFiles: @escaping @MainActor (_ mode: PromptContextAttachmentMode) async
            -> [ComposerAttachmentDraft] = { _ in [] },
        startVoiceRecording: @escaping VoiceStartHandler = { _ in },
        stopVoiceRecording: @escaping @MainActor () async -> Void = {}
    ) {
        self.loadAutocompleteCatalogs = loadAutocompleteCatalogs
        self.pickAttachmentFiles = pickAttachmentFiles
        self.startVoiceRecording = startVoiceRecording
        self.stopVoiceRecording = stopVoiceRecording
    }

    package static let noop = PromptComposerActionPort()

    package static let previewMock = PromptComposerActionPort(
        loadAutocompleteCatalogs: { _ in .previewSample },
        pickAttachmentFiles: { mode in
            [ComposerAttachmentDraft(
                fileURL: PresentationPreviewSeeds.sampleAttachmentURL,
                mode: mode,
                displayName: PresentationPreviewSeeds.sampleAttachmentFileName,
                byteCount: 2048
            )]
        }
    )
}

/// Реактивный стор черновика промпта, изолирующий посимвольные обновления от `ChatSessionStore` и `AttributeGraph`
/// таймлайна.
@Observable
package final class PromptComposerStore {
    package private(set) var draftText: String
    package internal(set) var cursorUTF16Offset: Int?
    package private(set) var slashCatalog: [SlashCommandDescriptor]
    package private(set) var atMentionCatalog: [AtMentionCandidateDescriptor]
    package internal(set) var activeSlashMatch: ActiveSlashAutocompleteMatch?
    package internal(set) var activeAtMentionMatch: ActiveAtMentionAutocompleteMatch?
    package internal(set) var filteredSlashCommands: [SlashCommandDescriptor] = []
    package internal(set) var filteredAtMentions: [AtMentionCandidateDescriptor] = []
    package internal(set) var highlightedPrimaryIndex: Int = 0
    package internal(set) var openSubmenuCategory: AtMentionCategoryKind?
    package internal(set) var highlightedSubmenuIndex: Int = 0
    package internal(set) var keyboardScrollNonce: Int = 0
    package private(set) var selectedMentions: [AtMentionAttachment]
    package private(set) var attachments: [ComposerAttachmentDraft]
    package private(set) var voiceState: VoiceRecordingState = .idle
    package var bottomInputMode: WorkspaceBottomInputMode = .prompt
    package var localPermissionMode: AgentLocalPermissionMode = .defaultValue
    package private(set) var lastErrorMessage: String?

    @ObservationIgnored private let port: PromptComposerActionPort
    @ObservationIgnored private var speechAccumulator = PromptSpeechTranscriptAccumulator()
    @ObservationIgnored private var inlineInsertedMentionIDs: Set<String> = []
    @ObservationIgnored var dismissedTriggerSignature: String?

    package var canSubmit: Bool {
        draftText.trimmedNonEmpty != nil || !attachments.isEmpty
    }

    package init(
        initialDraftText: String = "",
        initialCatalogs: PromptAutocompleteCatalogs = .empty,
        selectedMentions: [AtMentionAttachment] = [],
        attachments: [ComposerAttachmentDraft] = [],
        port: PromptComposerActionPort = .noop
    ) {
        self.draftText = initialDraftText
        self.cursorUTF16Offset = initialDraftText.isEmpty ? nil : initialDraftText.utf16.count
        self.slashCatalog = initialCatalogs.slashCommands
        self.atMentionCatalog = initialCatalogs.atMentions
        self.selectedMentions = selectedMentions
        self.attachments = attachments
        self.port = port
        recomputeAutocompleteMatches()
    }

    // MARK: - Загрузка каталогов `/` и `@`

    package func loadAutocompleteCatalogs(for sessionID: UUID? = nil) async {
        lastErrorMessage = nil
        do {
            let catalogs = try await port.loadAutocompleteCatalogs(sessionID)
            applyAutocompleteCatalogs(catalogs)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    package func applyAutocompleteCatalogs(_ catalogs: PromptAutocompleteCatalogs) {
        slashCatalog = catalogs.slashCommands
        atMentionCatalog = catalogs.atMentions
        recomputeAutocompleteMatches()
    }

    // MARK: - Ввод текста и триггеры ComposerTriggerScanner

    /// Обновляет черновик и пересчитывает активные палитры `/` и `@` через доменный `ComposerTriggerScanner`.
    package func updateDraftText(_ newText: String, cursorUTF16Offset: Int? = nil) {
        draftText = newText
        self.cursorUTF16Offset = cursorUTF16Offset ?? newText.utf16.count
        pruneRemovedInlineMentions()
        recomputeAutocompleteMatches()
    }

    package func applySlashCandidate(_ candidate: SlashCommandDescriptor) {
        let replacement = candidate.displayCommand + PromptComposerTokens.trailingInsertionSpace
        if let match = activeSlashMatch {
            draftText.replaceSubrange(match.tokenRange, with: replacement)
            cursorUTF16Offset = match.slashUTF16Location + replacement.utf16.count
        } else {
            draftText = replacement + draftText
            cursorUTF16Offset = replacement.utf16.count
        }
        clearAutocompleteState()
    }

    package func applyAtMentionCandidate(_ candidate: AtMentionCandidateDescriptor) {
        let replacement = candidate.displayTokenWithAt + PromptComposerTokens.trailingInsertionSpace
        if let match = activeAtMentionMatch {
            draftText.replaceSubrange(match.tokenRange, with: replacement)
            cursorUTF16Offset = match.atUTF16Location + replacement.utf16.count
        } else {
            if !draftText.isEmpty, !draftText.hasSuffix(PromptComposerTokens.trailingInsertionSpace) {
                draftText.append(PromptComposerTokens.trailingInsertionSpace)
            }
            draftText.append(replacement)
            cursorUTF16Offset = draftText.utf16.count
        }

        let attachment = AtMentionAttachment(candidate: candidate)
        if !selectedMentions.contains(where: { $0.target.canonicalTargetKey == attachment.target.canonicalTargetKey }) {
            selectedMentions.append(attachment)
        }
        inlineInsertedMentionIDs.insert(attachment.id)
        clearAutocompleteState()
    }

    package func addMention(_ attachment: AtMentionAttachment) {
        guard !selectedMentions
            .contains(where: { $0.target.canonicalTargetKey == attachment.target.canonicalTargetKey }) else {
            return
        }
        selectedMentions.append(attachment)
    }

    package func removeMention(id: String) {
        if let removed = selectedMentions.first(where: { $0.id == id }),
           inlineInsertedMentionIDs.contains(id) {
            draftText = draftText.replacingOccurrences(
                of: removed.displayTokenWithAt + PromptComposerTokens.trailingInsertionSpace,
                with: ""
            )
            draftText = draftText.replacingOccurrences(of: removed.displayTokenWithAt, with: "")
            cursorUTF16Offset = draftText.utf16.count
        }
        inlineInsertedMentionIDs.remove(id)
        selectedMentions.removeAll { $0.id == id }
        recomputeAutocompleteMatches()
    }

    // MARK: - Вложения и голосовая диктовка

    package func pickAttachments(mode: PromptContextAttachmentMode = .files) async {
        let picked = await port.pickAttachmentFiles(mode)
        for item in picked where !attachments.contains(where: { $0.fileURL == item.fileURL }) {
            attachments.append(item)
        }
    }

    package func addAttachment(_ draft: ComposerAttachmentDraft) {
        guard !attachments.contains(where: { $0.fileURL == draft.fileURL }) else { return }
        attachments.append(draft)
    }

    package func removeAttachment(id: UUID) {
        attachments.removeAll { $0.id == id }
    }

    package func startVoiceRecording() async {
        guard !voiceState.isActive else { return }
        speechAccumulator = PromptSpeechTranscriptAccumulator(baseText: draftText)
        voiceState = .recording
        lastErrorMessage = nil

        do {
            try await port.startVoiceRecording { [weak self] segment in
                self?.applyVoiceSegment(segment)
            }
        } catch let failure as VoiceInputFailureReason {
            voiceState = .failed(failure)
            lastErrorMessage = failure.localizedDescription
        } catch {
            voiceState = .failed(.audioCaptureFailed)
            lastErrorMessage = error.localizedDescription
        }
    }

    package func stopVoiceRecording() async {
        guard voiceState.isActive else { return }
        await port.stopVoiceRecording()
        voiceState = .idle
    }

    package func applyVoiceSegment(_ segment: SpeechTranscriptionSegment) {
        let updated = speechAccumulator.apply(segment)
        updateDraftText(updated, cursorUTF16Offset: updated.utf16.count)
    }

    // MARK: - Формирование и сброс пакета отправки

    /// Формирует пакет отправки хода и атомарно очищает черновик, если промпт или список вложений не пусты.
    package func consumeSubmission(actorTag: AgentActorTag = .mainAgent) -> PromptTurnSubmission? {
        let trimmedPrompt = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty || !attachments.isEmpty else {
            return nil
        }

        let submission = PromptTurnSubmission(
            prompt: trimmedPrompt,
            actorTag: actorTag,
            resolvedMentions: selectedMentions,
            attachmentURLs: attachments.map(\.fileURL),
            invokedSlashCommand: parseLeadingSlashCommand(in: trimmedPrompt)
        )

        resetComposerDraft()
        return submission
    }

    package func resetComposerDraft() {
        draftText = ""
        cursorUTF16Offset = nil
        selectedMentions = []
        inlineInsertedMentionIDs = []
        attachments = []
        dismissedTriggerSignature = nil
        speechAccumulator = PromptSpeechTranscriptAccumulator()
        clearAutocompleteState()
    }

    /// Восстанавливает текст, вложения и `@`-упоминания в композер после отката хода (`AC-4`).
    package func restoreDraft(from confirmation: ConversationUndoConfirmationState) {
        draftText = confirmation.promptText
        cursorUTF16Offset = confirmation.promptText.utf16.count
        selectedMentions = confirmation.mentions
        inlineInsertedMentionIDs = Set(
            confirmation.mentions
                .filter { confirmation.promptText.contains($0.displayTokenWithAt) }
                .map(\.id)
        )
        attachments = confirmation.attachments.compactMap { item in
            guard let path = item.artifactFilePath?.trimmedNonEmpty else { return nil }
            let url = URL(fileURLWithPath: path)
            return ComposerAttachmentDraft(
                fileURL: url,
                mode: .files,
                displayName: item.fileName,
                byteCount: item.byteCount
            )
        }
        dismissedTriggerSignature = nil
        recomputeAutocompleteMatches()
    }

    // MARK: - Приватная логика очистки инлайн-меншенов и разбора слэш-команд

    private func pruneRemovedInlineMentions() {
        guard !inlineInsertedMentionIDs.isEmpty else { return }
        selectedMentions.removeAll { mention in
            guard inlineInsertedMentionIDs.contains(mention.id) else { return false }
            let stillPresent = draftText.contains(mention.displayTokenWithAt)
            if !stillPresent {
                inlineInsertedMentionIDs.remove(mention.id)
            }
            return !stillPresent
        }
    }

    private func parseLeadingSlashCommand(in trimmedPrompt: String) -> ParsedSlashCommandInvocation? {
        guard trimmedPrompt.hasPrefix(SlashCommandTokens.leadingSlash) else { return nil }
        let parts = trimmedPrompt.dropFirst().split(
            separator: SlashCommandTokens.spaceCharacter, maxSplits: 1, omittingEmptySubsequences: true
        )
        guard let rawSlug = parts.first else { return nil }
        let slug = SlashCommandTokens.sanitizeSlug(String(rawSlug))
        guard let descriptor = slashCatalog.first(where: { $0.slug == slug }) else { return nil }
        let rawArguments = parts.count > 1 ? String(parts[1]) : ""
        let directiveOpenTag = SlashCommandTokens.makeDirectiveOpenTag(
            slug: descriptor.slug,
            sourceAttribute: descriptor.source.wireAttributeValue,
            lifecycleAttribute: descriptor.lifecycleMode.rawValue,
            isReadOnly: descriptor.blocksMutatingTools
        )
        return ParsedSlashCommandInvocation(
            explicitDescriptor: descriptor,
            rawArguments: rawArguments,
            visibleUserPrompt: trimmedPrompt,
            outboundUserMessageBody: rawArguments.isEmpty ? trimmedPrompt : rawArguments,
            renderedDirectiveXML: directiveOpenTag + descriptor.summary + SlashCommandTokens.directiveCloseTag,
            blocksMutatingToolsInTurn: descriptor.blocksMutatingTools,
            effectiveIterationMultiplier: descriptor.iterationMultiplier
        )
    }

    package static func previewMock() -> PromptComposerStore {
        PromptComposerStore(initialCatalogs: .previewSample, port: .previewMock)
    }
}
