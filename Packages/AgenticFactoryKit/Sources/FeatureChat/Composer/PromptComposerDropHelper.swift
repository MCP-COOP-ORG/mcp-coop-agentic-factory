// ABOUTME: FeatureChat/Composer/PromptComposerDropHelper.swift
// ROLE: Извлечение перетаскиваемых и вставляемых из буфера обмена файлов/изображений с внепоточной записью временных PNG.
// BOUNDARIES: Единственный хелпер Drag & Drop / Pasteboard для FeatureChat; не импортирует Engine* и не хранит UI-состояние.
// CONTEXT: Обслуживает PromptComposerWidget (.onDrop) и PromptNativeTextEditor (paste / dragging) по единому контракту черновика.

internal import AppKit
internal import ImageIO
internal import UniformTypeIdentifiers
import Foundation
import PresentationState

private nonisolated enum DropHelperTokens {
    static let tempFilePrefix = "mcp-coop-composer-"
    static let pngExtension = "png"
    static let firstImageIndex = 0
    static let singleDestinationCount = 1
}

/// Нормализованный переносимый payload вложения до фоновой материализации во временный PNG при необходимости.
enum ComposerDropPayload: Sendable {
    case fileURL(URL)
    case imageData(Data)
}

/// Утилиты безопасной обработки Drag & Drop и вставки из `NSPasteboard` в композере.
enum PromptComposerDropHelper {
    /// Проверяет, содержит ли набор `NSItemProvider` поддерживаемые ссылки на файлы или изображения.
    static func canAcceptDrop(providers: [NSItemProvider]) -> Bool {
        providers.contains { provider in
            provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
                || provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
        }
    }

    /// Проверяет, содержит ли AppKit pasteboard файлы из Finder или сырые изображения (исключая чистый текст).
    static func containsAttachableContent(in pasteboard: NSPasteboard) -> Bool {
        !extractPasteboardPayloads(from: pasteboard, preferPlainText: true).isEmpty
    }

    /// Извлекает переносимые payload из `NSDraggingInfo` pasteboard без модификации текстового буфера редактора.
    static func extractPasteboardPayloads(
        from pasteboard: NSPasteboard,
        preferPlainText: Bool = false
    ) -> [ComposerDropPayload] {
        let fileURLs = readFileURLs(from: pasteboard)
        if !fileURLs.isEmpty {
            return fileURLs.map { .fileURL($0) }
        }

        // Обычный текст (включая скопированный строковый путь к файлу) должен вставляться как текст.
        if preferPlainText, let text = pasteboard.string(forType: .string), !text.isEmpty {
            return []
        }

        if let imageData = readRawImageData(from: pasteboard) {
            return [.imageData(imageData)]
        }

        return []
    }

    /// Решает, должна ли вставка `Cmd+V` прикрепить файлы/картинку вместо текстовой вставки.
    static func extractPasteboardPayloadsIfPreferred(
        from pasteboard: NSPasteboard
    ) -> (handled: Bool, payloads: [ComposerDropPayload]) {
        let payloads = extractPasteboardPayloads(from: pasteboard, preferPlainText: true)
        return (!payloads.isEmpty, payloads)
    }

    /// Асинхронно извлекает черновики вложений из SwiftUI `.onDrop` провайдеров вне `@MainActor`.
    static func extractDrafts(from providers: [NSItemProvider]) async -> [ComposerAttachmentDraft] {
        var payloads: [ComposerDropPayload] = []
        payloads.reserveCapacity(providers.count)
        for provider in providers {
            if let payload = await extractPayload(from: provider) {
                payloads.append(payload)
            }
        }
        return await materializeDrafts(from: payloads)
    }

    /// Преобразует извлечённые payload в `ComposerAttachmentDraft`, сохраняя сырые картинки во временный PNG в фоне.
    @concurrent
    static func materializeDrafts(from payloads: [ComposerDropPayload]) async -> [ComposerAttachmentDraft] {
        var drafts: [ComposerAttachmentDraft] = []
        drafts.reserveCapacity(payloads.count)

        for payload in payloads {
            switch payload {
            case let .fileURL(url):
                drafts.append(ComposerAttachmentDraft(fileURL: url))
            case let .imageData(data):
                if let tempURL = writeTemporaryPNG(from: data) {
                    drafts.append(
                        ComposerAttachmentDraft(
                            fileURL: tempURL,
                            isImage: true,
                            isTemporary: true
                        )
                    )
                }
            }
        }
        return drafts
    }

    private static func readFileURLs(from pasteboard: NSPasteboard) -> [URL] {
        let objects = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )
        return ((objects as? [URL]) ?? []).map(normalizeFileURL)
    }

    private static func readRawImageData(from pasteboard: NSPasteboard) -> Data? {
        pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff)
    }

    private static func extractPayload(from provider: NSItemProvider) async -> ComposerDropPayload? {
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
           let data = await loadDataRepresentation(
               from: provider,
               typeIdentifier: UTType.fileURL.identifier
           ),
           let url = URL(dataRepresentation: data, relativeTo: nil) {
            return .fileURL(normalizeFileURL(url))
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
           let data = await loadDataRepresentation(
               from: provider,
               typeIdentifier: UTType.image.identifier
           ) {
            return .imageData(data)
        }

        return nil
    }

    private nonisolated static func normalizeFileURL(_ url: URL) -> URL {
        (url as NSURL).filePathURL ?? url
    }

    private static func loadDataRepresentation(
        from provider: NSItemProvider,
        typeIdentifier: String
    ) async -> Data? {
        await withCheckedContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    private nonisolated static func writeTemporaryPNG(from rawData: Data) -> URL? {
        guard let pngData = encodePNGData(from: rawData) else {
            return nil
        }
        let fileName = DropHelperTokens.tempFilePrefix + UUID().uuidString + "." + DropHelperTokens.pngExtension
        let targetURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try pngData.write(to: targetURL, options: [.atomic])
            return targetURL
        } catch {
            return nil
        }
    }

    private nonisolated static func encodePNGData(from rawData: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(rawData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(
                  source,
                  DropHelperTokens.firstImageIndex,
                  nil
              ) else {
            return nil
        }

        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData as CFMutableData,
            UTType.png.identifier as CFString,
            DropHelperTokens.singleDestinationCount,
            nil
        ) else {
            return nil
        }

        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return mutableData as Data
    }
}
