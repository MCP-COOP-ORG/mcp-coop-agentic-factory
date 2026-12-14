// ABOUTME: PlatformServices/Feedback/FeedbackScreenshotPicker.swift
// ROLE: Нативный выбор скриншота с диска (NSOpenPanel) и вставка из буфера обмена (NSPasteboard) с автосжатием.
// BOUNDARIES: Изолирует AppKit строго в PlatformServices; не импортирует SwiftUI, PresentationState и Engine*.
// CONTEXT: Обеспечивает безопасную подготовку изображений (<= 1920px, <= 3 МБ) для FeedbackActionPort.

package import Domain
import AppKit
import Foundation
import UniformTypeIdentifiers

private enum ScreenshotPickerTokens {
    static let defaultClipboardFilename = "clipboard-screenshot.jpg"
    static let jpegMimeType = "image/jpeg"
    static let initialJPEGQuality: CGFloat = 0.84
    static let fallbackJPEGQuality: CGFloat = 0.68
    static let rgbBitsPerComponent = 8
}

/// Утилита выбора и нормализации скриншотов для формы обратной связи.
package enum FeedbackScreenshotPicker {
    /// Открывает системный `NSOpenPanel` для выбора изображения и нормализует его размер.
    @MainActor
    package static func pickFromDisk() -> Result<FeedbackScreenshot, FeedbackSubmissionError>? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .webP, .heic]

        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            return nil
        }

        return loadAndNormalize(from: selectedURL)
    }

    /// Читает изображение из системного буфера обмена `NSPasteboard.general`.
    @MainActor
    package static func readFromClipboard() -> Result<FeedbackScreenshot, FeedbackSubmissionError> {
        let pasteboard = NSPasteboard.general
        if let fileURL = pasteboard.readObjects(forClasses: [NSURL.self])?.first as? URL,
           fileURL.isFileURL {
            return loadAndNormalize(from: fileURL)
        }
        guard let image = NSImage(pasteboard: pasteboard) else {
            return .failure(.clipboardHasNoImage)
        }
        return encodeNormalizedImage(image, baseFilename: ScreenshotPickerTokens.defaultClipboardFilename)
    }

    private static func loadAndNormalize(
        from fileURL: URL
    ) -> Result<FeedbackScreenshot, FeedbackSubmissionError> {
        guard let rawData = try? Data(contentsOf: fileURL) else {
            return .failure(.unsupportedImageFormat)
        }

        let directMimeType: String? = switch fileURL.pathExtension.lowercased() {
        case "png": "image/png"
        case "jpg", "jpeg": ScreenshotPickerTokens.jpegMimeType
        case "webp": "image/webp"
        default: nil
        }

        if let directMimeType, rawData.count <= FeedbackLimits.maxScreenshotBytes {
            return .success(
                FeedbackScreenshot(
                    filename: fileURL.lastPathComponent,
                    mimeType: directMimeType,
                    data: rawData
                )
            )
        }

        guard let image = NSImage(data: rawData) else {
            return .failure(.unsupportedImageFormat)
        }
        let targetName = "\(fileURL.deletingPathExtension().lastPathComponent).jpg"
        return encodeNormalizedImage(image, baseFilename: targetName)
    }

    private static func encodeNormalizedImage(
        _ image: NSImage,
        baseFilename: String
    ) -> Result<FeedbackScreenshot, FeedbackSubmissionError> {
        guard let cgImage = scaledCGImage(from: image) else {
            return .failure(.unsupportedImageFormat)
        }

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        let qualities = [ScreenshotPickerTokens.initialJPEGQuality, ScreenshotPickerTokens.fallbackJPEGQuality]
        for quality in qualities {
            if let jpegData = bitmap.representation(
                using: .jpeg,
                properties: [.compressionFactor: quality]
            ), jpegData.count <= FeedbackLimits.maxScreenshotBytes {
                return .success(
                    FeedbackScreenshot(
                        filename: baseFilename,
                        mimeType: ScreenshotPickerTokens.jpegMimeType,
                        data: jpegData
                    )
                )
            }
        }
        return .failure(.screenshotTooLarge)
    }

    private static func scaledCGImage(from image: NSImage) -> CGImage? {
        guard let source = unsafe image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let maxSide = CGFloat(FeedbackLimits.maxScreenshotDimension)
        let width = CGFloat(source.width)
        let height = CGFloat(source.height)
        let longestSide = max(width, height)
        guard longestSide > maxSide, longestSide > 0 else {
            return source
        }

        let scale = maxSide / longestSide
        let targetWidth = max(1, Int((width * scale).rounded()))
        let targetHeight = max(1, Int((height * scale).rounded()))
        guard let context = unsafe CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: ScreenshotPickerTokens.rgbBitsPerComponent,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return source
        }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        return context.makeImage() ?? source
    }
}
