// ABOUTME: FeaturesTests/PromptComposerDropAndStripTests.swift
// ROLE: Тесты обработки Drag & Drop, буфера обмена Cmd+V (путь как текст vs файл/картинка) и ленты вложений.
// BOUNDARIES: Используются только изолированные NSPasteboard(withUniqueName) и синтетические данные в памяти.
// CONTEXT: Тестовый сьют FeaturesTests пакета AgenticFactoryKit.

import AppKit
import DesignSystem
import Domain
@testable import FeatureChat
import Foundation
import PresentationState
import SwiftUI
import Testing

@Suite("PromptComposer Drop, Paste & Compact Strip")
@MainActor
struct PromptComposerDropAndStripTests {
    @Test
    func `Pasteboard keeps plain file-path string as text while attaching Finder file URL and raw PNG image`(
    ) async throws {
        // 1. Скопированный строковый путь к картинке вставляется как обычный текст (handled == false).
        let textPasteboard = NSPasteboard.withUniqueName()
        defer { textPasteboard.releaseGlobally() }
        textPasteboard.clearContents()
        textPasteboard.setString("/Users/dev/Desktop/screenshot.png", forType: .string)

        let textResolution = PromptComposerDropHelper.extractPasteboardPayloadsIfPreferred(from: textPasteboard)
        #expect(!textResolution.handled)
        #expect(textResolution.payloads.isEmpty)
        #expect(!PromptComposerDropHelper.containsAttachableContent(in: textPasteboard))

        // 2. Файл из Finder (NSURL fileURL) перехватывается и прикрепляется как вложение.
        let filePasteboard = NSPasteboard.withUniqueName()
        defer { filePasteboard.releaseGlobally() }
        filePasteboard.clearContents()
        let fileURL = URL(fileURLWithPath: "/tmp/sample-diagram.png")
        filePasteboard.writeObjects([fileURL as NSURL])

        let fileResolution = PromptComposerDropHelper.extractPasteboardPayloadsIfPreferred(from: filePasteboard)
        #expect(fileResolution.handled)
        #expect(PromptComposerDropHelper.containsAttachableContent(in: filePasteboard))
        let fileDrafts = await PromptComposerDropHelper.materializeDrafts(from: fileResolution.payloads)
        #expect(fileDrafts.count == 1)
        #expect(fileDrafts.first?.fileURL == fileURL)
        #expect(fileDrafts.first?.isImage == true)
        #expect(fileDrafts.first?.isTemporary == false)

        // 3. Сырое изображение из буфера обмена (без текста) материализуется во временный PNG.
        let imagePasteboard = NSPasteboard.withUniqueName()
        defer { imagePasteboard.releaseGlobally() }
        imagePasteboard.clearContents()
        let syntheticImage = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { rect in
            NSColor.systemBlue.setFill()
            rect.fill()
            return true
        }
        let tiffData = try #require(syntheticImage.tiffRepresentation)
        imagePasteboard.setData(tiffData, forType: .tiff)

        let imageResolution = PromptComposerDropHelper.extractPasteboardPayloadsIfPreferred(from: imagePasteboard)
        #expect(imageResolution.handled)
        #expect(PromptComposerDropHelper.containsAttachableContent(in: imagePasteboard))

        let imageDrafts = await PromptComposerDropHelper.materializeDrafts(from: imageResolution.payloads)
        let createdTempURL = try #require(imageDrafts.first?.fileURL)
        defer { try? FileManager.default.removeItem(at: createdTempURL) }

        #expect(imageDrafts.first?.isImage == true)
        #expect(imageDrafts.first?.isTemporary == true)
        #expect(FileManager.default.fileExists(atPath: createdTempURL.path))
    }

    @Test
    func `PromptComposerWidget and compact strip host cleanly with images, docs, mentions, and limit warning`() {
        let composer = PromptComposerStore.previewMock()
        composer.addAttachmentDrafts([
            ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/img-1.png")),
            ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/img-2.png")),
            ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/img-3.png")),
            ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/img-4.png")),
            ComposerAttachmentDraft(fileURL: URL(fileURLWithPath: "/tmp/README.md"))
        ])
        if let mention = PresentationPreviewSeeds.sampleAtMentions.first {
            composer.applyAtMentionCandidate(mention)
        }

        let chat = ChatSessionStore.previewMock()
        let rootView = PromptComposerWidget()
            .environment(composer)
            .environment(chat)
            .environment(LanguageManager.shared)
            .appAppearanceEnvironment(palette: .light, locale: .current)

        let host = NSHostingView(rootView: rootView)
        host.frame = NSRect(x: 0, y: 0, width: 640, height: 180)
        host.layoutSubtreeIfNeeded()

        #expect(composer.attachmentLimitExceededCount == PromptComposerAttachmentConfig.maxImageAttachments)
        #expect(composer.attachments.count == 4)
        #expect(host.fittingSize.height > 0)
    }
}
