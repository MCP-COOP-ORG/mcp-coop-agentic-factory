// ABOUTME: PresentationStateTests/PromptComposerAttachmentsTests.swift
// ROLE: Модульные тесты лимита 3 изображений, дедупликации и независимого добавления документов в PromptComposerStore.
// BOUNDARIES: Используются только синтетические URL без блокирующих обращений к UI или сетевым слоям.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
import PresentationState
import Synchronization
import Testing

private final nonisolated class CleanedUpURLRecorder: Sendable {
    private let storage = Mutex<[URL]>([])

    func record(_ url: URL) {
        storage.withLock { $0.append(url) }
    }

    var urls: [URL] {
        storage.withLock { $0 }
    }
}

@Suite("PromptComposerStore Attachments Limit & Deduplication")
struct PromptComposerAttachmentsTests {
    @Test
    func `Enforces 3-image cap while allowing documents and deduplicating standardized URLs`() {
        let store = PromptComposerStore()
        let img1 = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/one.png"))
        let img1Duplicate = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/../tmp/one.png"))
        let img2 = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/two.jpg"))
        let img3 = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/three.webp"))
        let img4 = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/four.png"))
        let doc1 = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/notes.md"))
        let doc2 = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/spec.pdf"))

        store.addAttachmentDrafts([img1, img1Duplicate, img2, img3, img4, doc1, doc2])

        #expect(store.attachments.count == 5)
        #expect(store.attachments.count(where: \.isImage) == PromptComposerAttachmentConfig.maxImageAttachments)
        #expect(store.attachments.map(\.displayName) == ["one.png", "two.jpg", "three.webp", "notes.md", "spec.pdf"])
        #expect(store.attachmentLimitExceededCount == PromptComposerAttachmentConfig.maxImageAttachments)

        // Документ можно добавить и после достижения лимита картинок.
        let doc3 = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/report.txt"))
        store.addAttachmentDrafts([doc3])
        #expect(store.attachments.count == 6)

        // Удаление одного изображения сбрасывает уведомление о лимите и освобождает слот.
        store.removeAttachment(id: img1.id)
        #expect(store.attachmentLimitExceededCount == nil)
        store.addAttachmentDrafts([img4])
        #expect(store.attachments.count(where: \.isImage) == 3)
        #expect(store.attachments.contains(where: { $0.displayName == "four.png" }))
    }

    @Test
    func `Dismiss notice, removal cleanup port, and consumeSubmission handoff behave as expected`() async throws {
        let tempImgURL = URL(fileURLWithPath: "/tmp/composer-test-\(UUID().uuidString).png")
        let deletedTempURL = URL(fileURLWithPath: "/tmp/composer-removed-\(UUID().uuidString).png")
        let recorder = CleanedUpURLRecorder()

        let store = PromptComposerStore(
            port: PromptComposerActionPort(
                cleanupTemporaryAttachment: { url in
                    recorder.record(url)
                }
            )
        )
        let img1 = ComposerAttachmentDraft(fileURL: tempImgURL, isImage: true, isTemporary: true)
        let img2 = ComposerAttachmentDraft(fileURL: deletedTempURL, isImage: true, isTemporary: true)
        let img3 = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/b.png"))
        let img4 = ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/c.png"))

        store.addAttachmentDrafts([img1, img2, img3, img4])
        #expect(store.attachmentLimitExceededCount == 3)

        store.dismissAttachmentLimitNotice()
        #expect(store.attachmentLimitExceededCount == nil)

        // Удаление временного черновика вызывает порт очистки, нетрогая неотправленный img1.
        store.removeAttachment(id: img2.id)
        try await Task.sleep(for: .milliseconds(30))
        #expect(recorder.urls.contains(deletedTempURL))

        let submission = try #require(store.consumeSubmission())
        #expect(submission.attachmentURLs.contains(tempImgURL))
        // После consumeSubmission порт очистки для img1 не вызывается (файл нужен для инжеста артефакта).
        try await Task.sleep(for: .milliseconds(30))
        #expect(!recorder.urls.contains(tempImgURL))
        #expect(store.attachments.isEmpty)
    }
}
