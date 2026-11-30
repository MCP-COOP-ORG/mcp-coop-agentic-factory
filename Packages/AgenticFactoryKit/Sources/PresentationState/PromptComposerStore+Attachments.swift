// ABOUTME: PresentationState/PromptComposerStore+Attachments.swift
// ROLE: Управление коллекцией прикреплённых файлов, изображений из буфера обмена и валидация размера вложений.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; оперирует DTO вложений без прямого чтения диска.
// CONTEXT: Расширяет PromptComposerStore поддержкой Drag & Drop файлов, вставки изображений и управления чипами вложений.

package import Domain
package import Foundation
internal import UniformTypeIdentifiers

/// Конфигурация ограничений черновиков вложений в композере промпта.
package nonisolated enum PromptComposerAttachmentConfig {
    package static let maxImageAttachments = 3
}

/// Прикреплённый пользователем файл или изображение в черновике промпта до отправки хода.
package nonisolated struct ComposerAttachmentDraft: Identifiable, Equatable, Sendable {
    package let id: UUID
    package let fileURL: URL
    package let displayName: String
    package let isImage: Bool
    package let isTemporary: Bool

    package init(
        id: UUID = UUID(),
        fileURL: URL,
        displayName: String? = nil
    ) {
        self.init(
            id: id,
            fileURL: fileURL,
            displayName: displayName,
            isImage: Self.inferIsImage(for: fileURL),
            isTemporary: false
        )
    }

    package init(
        id: UUID = UUID(),
        fileURL: URL,
        displayName: String? = nil,
        isImage: Bool,
        isTemporary: Bool = false
    ) {
        self.id = id
        self.fileURL = fileURL
        self.displayName = displayName ?? fileURL.lastPathComponent
        self.isImage = isImage
        self.isTemporary = isTemporary
    }

    private static func inferIsImage(for fileURL: URL) -> Bool {
        let ext = fileURL.pathExtension
        guard !ext.isEmpty, let contentType = UTType(filenameExtension: ext) else {
            return false
        }
        return contentType.conforms(to: .image)
    }
}

package extension PromptComposerStore {
    /// Открывает системный пикер вложений и добавляет выбранные файлы через единый конвейер с дедупликацией и лимитом.
    func pickAttachments(mode: PromptContextAttachmentMode = .files) async {
        let picked = await port.pickAttachmentFiles(mode)
        addAttachmentDrafts(picked)
    }

    /// Единый вход добавления вложений из пикера скрепки, Drag & Drop и вставки `Cmd+V`.
    func addAttachmentDrafts(_ drafts: [ComposerAttachmentDraft]) {
        guard !drafts.isEmpty else { return }

        var existingKeys = Set(attachments.map(\.fileURL.standardizedFileURL))
        var imageCount = attachments.count(where: \.isImage)
        var exceededLimit = false

        for draft in drafts {
            let key = draft.fileURL.standardizedFileURL
            guard !existingKeys.contains(key) else {
                cleanupTemporaryFileIfNeeded(draft)
                continue
            }

            if draft.isImage {
                guard imageCount < PromptComposerAttachmentConfig.maxImageAttachments else {
                    exceededLimit = true
                    cleanupTemporaryFileIfNeeded(draft)
                    continue
                }
                imageCount += 1
            }

            existingKeys.insert(key)
            attachments.append(draft)
        }

        if exceededLimit {
            attachmentLimitExceededCount = PromptComposerAttachmentConfig.maxImageAttachments
        }
    }

    /// Удаляет вложение по идентификатору и асинхронно очищает временный файл черновика при необходимости.
    func removeAttachment(id: UUID) {
        guard let index = attachments.firstIndex(where: { $0.id == id }) else { return }
        let removed = attachments.remove(at: index)
        cleanupTemporaryFileIfNeeded(removed)
        if attachments.count(where: \.isImage) < PromptComposerAttachmentConfig.maxImageAttachments {
            attachmentLimitExceededCount = nil
        }
    }

    /// Скрывает уведомление о превышении лимита изображений.
    func dismissAttachmentLimitNotice() {
        attachmentLimitExceededCount = nil
    }

    internal func cleanupTemporaryAttachments(_ items: [ComposerAttachmentDraft]) {
        for item in items {
            cleanupTemporaryFileIfNeeded(item)
        }
    }

    private func cleanupTemporaryFileIfNeeded(_ draft: ComposerAttachmentDraft) {
        guard draft.isTemporary else { return }
        let fileURL = draft.fileURL
        let cleanup = port.cleanupTemporaryAttachment
        Task(priority: .utility) {
            await cleanup(fileURL)
        }
    }
}
