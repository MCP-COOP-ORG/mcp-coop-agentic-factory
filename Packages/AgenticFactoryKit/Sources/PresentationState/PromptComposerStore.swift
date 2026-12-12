// ABOUTME: PresentationState/PromptComposerStore.swift
// ROLE: Изолированный реактивный стор ввода промпта, автодополнения / и @, вложений и голосовой диктовки.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и любые мутации ChatSessionStore при печати текста.
// CONTEXT: Управляет вводом пользователя в поле промпта, изолируя частые апдейты текста от таймлайна диалога.

package import Domain
package import Foundation
package import Observation

private enum PromptComposerTokens {
    static let trailingInsertionSpace = " "
    static let racePrefix = "/race "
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

/// Изолированный черновик композера для конкретной чат-сессии.
package struct ComposerSessionDraft: Equatable {
    package var draftText: String
    package var cursorUTF16Offset: Int?
    package var selectedMentions: [AtMentionAttachment]
    package var inlineInsertedMentionIDs: Set<String>
    package var attachments: [ComposerAttachmentDraft]
    package var localPermissionMode: AgentLocalPermissionMode

    package init(
        draftText: String = "",
        cursorUTF16Offset: Int? = nil,
        selectedMentions: [AtMentionAttachment] = [],
        inlineInsertedMentionIDs: Set<String> = [],
        attachments: [ComposerAttachmentDraft] = [],
        localPermissionMode: AgentLocalPermissionMode = .defaultValue
    ) {
        self.draftText = draftText
        self.cursorUTF16Offset = cursorUTF16Offset
        self.selectedMentions = selectedMentions
        self.inlineInsertedMentionIDs = inlineInsertedMentionIDs
        self.attachments = attachments
        self.localPermissionMode = localPermissionMode
    }
}

/// Порт загрузки справочников автодополнения, выбора вложений и голосовой диктовки (`Struct Witness`).
package struct PromptComposerActionPort {
    package typealias VoiceStartHandler =
        @MainActor (_ onSegment: @escaping (SpeechTranscriptionSegment) -> Void) async throws -> Void

    package var loadAutocompleteCatalogs: @MainActor (_ sessionID: UUID?) async throws -> PromptAutocompleteCatalogs
    package var pickAttachmentFiles: @MainActor (_ mode: PromptContextAttachmentMode) async -> [ComposerAttachmentDraft]
    package var cleanupTemporaryAttachment: @Sendable (_ fileURL: URL) async -> Void
    package var startVoiceRecording: VoiceStartHandler
    package var stopVoiceRecording: @MainActor () async -> Void
    package var persistLocalPermissionMode: @MainActor (_ sessionID: UUID, _ mode: AgentLocalPermissionMode) async
        -> Void

    package init(
        loadAutocompleteCatalogs: @escaping @MainActor (_ sessionID: UUID?) async throws
            -> PromptAutocompleteCatalogs = { _ in .empty },
        pickAttachmentFiles: @escaping @MainActor (_ mode: PromptContextAttachmentMode) async
            -> [ComposerAttachmentDraft] = { _ in [] },
        cleanupTemporaryAttachment: @escaping @Sendable (_ fileURL: URL) async -> Void = { _ in },
        startVoiceRecording: @escaping VoiceStartHandler = { _ in },
        stopVoiceRecording: @escaping @MainActor () async -> Void = {},
        persistLocalPermissionMode: @escaping @MainActor (
            _ sessionID: UUID,
            _ mode: AgentLocalPermissionMode
        ) async -> Void = { _, _ in }
    ) {
        self.loadAutocompleteCatalogs = loadAutocompleteCatalogs
        self.pickAttachmentFiles = pickAttachmentFiles
        self.cleanupTemporaryAttachment = cleanupTemporaryAttachment
        self.startVoiceRecording = startVoiceRecording
        self.stopVoiceRecording = stopVoiceRecording
        self.persistLocalPermissionMode = persistLocalPermissionMode
    }

    package static let noop = PromptComposerActionPort()

    package static let previewMock = PromptComposerActionPort(
        loadAutocompleteCatalogs: { _ in .previewSample },
        pickAttachmentFiles: { _ in
            [ComposerAttachmentDraft(
                fileURL: PresentationPreviewSeeds.sampleAttachmentURL,
                displayName: PresentationPreviewSeeds.sampleAttachmentFileName
            )]
        }
    )
}

/// Реактивный стор черновика промпта, изолирующий посимвольные обновления от `ChatSessionStore` и `AttributeGraph`
/// таймлайна.
@Observable
package final class PromptComposerStore: SessionScopedStore {
    package internal(set) var activeSessionID: UUID?
    package internal(set) var draftsBySessionID: [UUID: ComposerSessionDraft] = [:]
    package internal(set) var newChatDraft = ComposerSessionDraft()
    package internal(set) var draftText: String {
        didSet { updateSubmissionState() }
    }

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
    package internal(set) var editorFocusNonce: Int = 0
    package internal(set) var selectedMentions: [AtMentionAttachment]
    package internal(set) var attachments: [ComposerAttachmentDraft] {
        didSet { updateSubmissionState() }
    }

    package internal(set) var attachmentLimitExceededCount: Int?
    package internal(set) var voiceState: VoiceRecordingState = .idle
    package var bottomInputMode: WorkspaceBottomInputMode = .prompt
    package internal(set) var localPermissionMode: AgentLocalPermissionMode = .defaultValue
    package internal(set) var isRaceModeEnabled: Bool = false
    package internal(set) var isProjectWorkspaceActive: Bool = false
    package internal(set) var lastErrorMessage: String?
    package private(set) var canSubmit: Bool
    package private(set) var isDraftEmpty: Bool

    @ObservationIgnored let port: PromptComposerActionPort
    @ObservationIgnored var speechAccumulator = PromptSpeechTranscriptAccumulator()
    @ObservationIgnored var inlineInsertedMentionIDs: Set<String> = []
    @ObservationIgnored var dismissedTriggerSignature: String?
    @ObservationIgnored var draftAccessOrder: [UUID] = []
    @ObservationIgnored private var persistPermissionModeTasksBySessionID: [UUID: Task<Void, Never>] = [:]

    private func updateSubmissionState() {
        let nextCanSubmit = draftText.trimmedNonEmpty != nil || !attachments.isEmpty
        if canSubmit != nextCanSubmit {
            canSubmit = nextCanSubmit
        }
        let nextIsEmpty = draftText.isEmpty
        if isDraftEmpty != nextIsEmpty {
            isDraftEmpty = nextIsEmpty
        }
    }

    /// Синхронизирует локальный режим разрешений композера и сохраняет его в манифест активной сессии.
    package func syncLocalPermissionMode(_ mode: AgentLocalPermissionMode) {
        guard localPermissionMode != mode else { return }
        localPermissionMode = mode
        guard let sessionID = activeSessionID else { return }
        if var cachedDraft = draftsBySessionID[sessionID] {
            cachedDraft.localPermissionMode = mode
            draftsBySessionID[sessionID] = cachedDraft
        }
        let previousTask = persistPermissionModeTasksBySessionID[sessionID]
        previousTask?.cancel()
        persistPermissionModeTasksBySessionID[sessionID] = Task { [port] in
            _ = await previousTask?.value
            guard !Task.isCancelled else { return }
            await port.persistLocalPermissionMode(sessionID, mode)
        }
    }

    package func enforceMicroVMGating(isMicroVMReady: Bool) {
        if !isMicroVMReady, localPermissionMode == .turbo {
            localPermissionMode = .defaultMode
        }
    }

    /// Обновляет признак проектного воркспейса и автоматически сбрасывает режим `Race 2x` в Scratch-сессиях.
    package func setProjectWorkspaceActive(_ isProject: Bool) {
        if isProjectWorkspaceActive != isProject {
            isProjectWorkspaceActive = isProject
        }
        if !isProject, isRaceModeEnabled {
            isRaceModeEnabled = false
        }
    }

    /// Переключает спекулятивный режим `Race 2x`, если активен проектный воркспейс.
    package func toggleRaceMode() {
        guard isProjectWorkspaceActive else {
            isRaceModeEnabled = false
            return
        }
        isRaceModeEnabled.toggle()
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
        self.canSubmit = initialDraftText.trimmedNonEmpty != nil || !attachments.isEmpty
        self.isDraftEmpty = initialDraftText.isEmpty
        self.port = port
        recomputeAutocompleteMatches()
    }

    // MARK: - Переключение сессии и управление LRU-черновиками вынесены в PromptComposerStore+Drafts.swift

    package func loadAutocompleteCatalogs(for sessionID: UUID? = nil) async {
        activeSessionID = sessionID
        lastErrorMessage = nil
        await performIfSessionActive(
            sessionID,
            operation: { try await self.port.loadAutocompleteCatalogs(sessionID) },
            onSuccess: { self.applyAutocompleteCatalogs($0) },
            onError: { self.lastErrorMessage = $0.localizedDescription }
        )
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

    // MARK: - Голосовая диктовка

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

    /// Фиксирует сбой голосовой диктовки, игнорируя штатную отмену задачи.
    package func applyVoiceFailure(_ error: any Error) {
        if error is CancellationError {
            return
        }
        let reason = (error as? VoiceInputFailureReason) ?? .audioCaptureFailed
        voiceState = .failed(reason)
        lastErrorMessage = reason.localizedDescription
    }

    // MARK: - Формирование и сброс пакета отправки

    /// Формирует пакет отправки хода и атомарно очищает черновик, если промпт или список вложений не пусты.
    package func consumeSubmission(actorTag: AgentActorTag = .defaultRoot) -> PromptTurnSubmission? {
        let trimmedPrompt = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty || !attachments.isEmpty else {
            return nil
        }

        let (effectivePrompt, hasRacePrefix) = Self.extractRacePrefix(from: trimmedPrompt)
        guard !effectivePrompt.isEmpty || !attachments.isEmpty else {
            return nil
        }

        let submission = PromptTurnSubmission(
            prompt: effectivePrompt,
            actorTag: actorTag,
            resolvedMentions: selectedMentions,
            attachmentURLs: attachments.map(\.fileURL),
            invokedSlashCommand: parseLeadingSlashCommand(in: effectivePrompt),
            isRaceModeEnabled: isProjectWorkspaceActive && (hasRacePrefix || isRaceModeEnabled)
        )

        resetComposerDraft(cleanupTemporaryFiles: false)
        if activeSessionID == nil {
            newChatDraft = ComposerSessionDraft(localPermissionMode: localPermissionMode)
        }
        return submission
    }

    private static func extractRacePrefix(from trimmedPrompt: String) -> (prompt: String, hasRacePrefix: Bool) {
        let prefixCount = PromptComposerTokens.racePrefix.count
        guard trimmedPrompt.lowercased().hasPrefix(PromptComposerTokens.racePrefix) else {
            return (trimmedPrompt, false)
        }
        let remainder = String(trimmedPrompt.dropFirst(prefixCount))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (remainder, true)
    }

    package func resetComposerDraft(cleanupTemporaryFiles: Bool = true) {
        if cleanupTemporaryFiles {
            cleanupTemporaryAttachments(attachments)
        }
        draftText = ""
        cursorUTF16Offset = nil
        selectedMentions = []
        inlineInsertedMentionIDs = []
        attachments = []
        attachmentLimitExceededCount = nil
        dismissedTriggerSignature = nil
        speechAccumulator = PromptSpeechTranscriptAccumulator()
        clearAutocompleteState()
    }

    /// Восстанавливает текст, вложения и `@`-упоминания в композер после отката хода (`AC-4`).
    package func restoreDraft(from confirmation: ConversationUndoConfirmationState) {
        let attachmentDrafts = confirmation.attachments.compactMap { item -> ComposerAttachmentDraft? in
            guard let path = item.artifactFilePath?.trimmedNonEmpty else { return nil }
            let url = URL(fileURLWithPath: path)
            return ComposerAttachmentDraft(
                fileURL: url,
                displayName: item.fileName
            )
        }
        applyRestoredDraft(
            promptText: confirmation.promptText,
            mentions: confirmation.mentions,
            attachmentDrafts: attachmentDrafts
        )
    }

    /// Восстанавливает текст, вложения и `@`-упоминания в композер при редактировании элемента очереди (`UC-2`).
    package func restoreDraft(from queued: QueuedPromptItem) {
        let attachmentDrafts = queued.attachmentURLs.map { url in
            ComposerAttachmentDraft(fileURL: url)
        }
        applyRestoredDraft(
            promptText: queued.prompt,
            mentions: queued.resolvedMentions,
            attachmentDrafts: attachmentDrafts
        )
    }

    private func applyRestoredDraft(
        promptText: String,
        mentions: [AtMentionAttachment],
        attachmentDrafts: [ComposerAttachmentDraft]
    ) {
        draftText = promptText
        cursorUTF16Offset = promptText.utf16.count
        selectedMentions = mentions
        inlineInsertedMentionIDs = Set(
            mentions
                .filter { promptText.contains($0.displayTokenWithAt) }
                .map(\.id)
        )
        attachments = attachmentDrafts
        attachmentLimitExceededCount = nil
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
        guard let extracted = SlashCommandTokens.extractExplicitCommand(
            from: trimmedPrompt,
            catalog: slashCatalog,
            leadingOnly: true
        ) else {
            return nil
        }
        let descriptor = extracted.descriptor
        let rawArguments = extracted.remainingArguments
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
