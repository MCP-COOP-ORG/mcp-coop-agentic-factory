// ABOUTME: EngineSandbox/Persistence/SessionArtifactStore+PromptAttachments.swift
// ROLE: Извлечение артефактов планов/отчётов из ответов LLM и безопасная сборка текстовых и мультимодальных промпт-вложений.
// BOUNDARIES: nonisolated; запрещены обход проверок симлинков/секретов и дублирование модификатора package внутри расширения.
// CONTEXT: Расширяет SessionArtifactStore форматированием вложений и парсингом артефактов для контекста запросов EngineRuntime.

package import Domain
package import Foundation
import CommonFoundation

/// Константы форматирования контекста вложений для промпта LLM.
package enum SessionArtifactPromptSyntaxTokens: Sendable {
    package static let contextSectionHeader = "\n\n---\n[Attached Session Context]"
    package static let textAttachmentHeaderPrefix = "[Attached File: "
    package static let imageAttachmentHeaderPrefix = "[Attached Image: "
    package static let binaryAttachmentHeaderPrefix = "[Attached Binary: "
    package static let headerClosingBracket = "]"
    package static let metadataBytesLabel = " bytes, sha256: "
    package static let metadataInlineVisionSuffix = ", attached inline as multimodal image]"
    package static let metadataPathLabel = ", path: "
    package static let codeFenceMarker = "```"

    package static let mimeTypePNG = "image/png"
    package static let mimeTypeJPEG = "image/jpeg"
    package static let mimeTypeWebP = "image/webp"
    package static let mimeTypeGIF = "image/gif"
    package static let extJPG = "jpg"
    package static let extJPEG = "jpeg"
    package static let extWebP = "webp"
    package static let extGIF = "gif"
}

package extension SessionArtifactStore {
    /// Извлекает `Plan` и `Walkthrough` из Markdown-заголовков ответа агента и помещает их в карантин сессии.
    func extractAndStoreResponseArtifacts(
        from responseText: String,
        sessionID: UUID,
        actorTag: AgentActorTag = .defaultRoot
    ) -> [AgentArtifactItem] {
        let trimmed = responseText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return []
        }

        let lowercased = trimmed.lowercased()
        var produced: [AgentArtifactItem] = []

        let hasPlanHeading = AgentArtifactClassificationTokens.markdownPlanHeadings.contains {
            lowercased.contains($0)
        }
        if hasPlanHeading,
           let item = try? storeGeneratedArtifact(
               fileName: AgentArtifactClassificationTokens.synthesizedPlanDefaultFileName,
               kind: .plan,
               data: Data(trimmed.utf8),
               sessionID: sessionID,
               actorTag: actorTag
           ) {
            produced.append(item)
        }

        let hasWalkthroughHeading = AgentArtifactClassificationTokens.markdownWalkthroughHeadings.contains {
            lowercased.contains($0)
        }
        if hasWalkthroughHeading,
           let item = try? storeGeneratedArtifact(
               fileName: AgentArtifactClassificationTokens.synthesizedWalkthroughDefaultFileName,
               kind: .walkthrough,
               data: Data(trimmed.utf8),
               sessionID: sessionID,
               actorTag: actorTag
           ) {
            produced.append(item)
        }

        return produced
    }

    /// Собирает ограниченный по размеру текстовый блок контекста вложений для LLM-промпта.
    func buildPromptContextSupplement(for attachments: [AgentArtifactItem]) -> String {
        guard !attachments.isEmpty else {
            return ""
        }

        var blocks: [String] = []
        for item in attachments {
            guard let artifactPath = item.artifactFilePath, !artifactPath.isEmpty else {
                continue
            }
            let fileURL = URL(fileURLWithPath: artifactPath, isDirectory: false)
            guard !isSymbolicLink(at: fileURL),
                  !ProtectedPathPolicy.isSecretOrProtectedAttachment(url: fileURL) else {
                continue
            }

            if item.kind == .image {
                let shaText = item.sha256Hex ?? ""
                blocks.append(
                    "\(SessionArtifactPromptSyntaxTokens.imageAttachmentHeaderPrefix)\(item.fileName) (\(item.byteCount)\(SessionArtifactPromptSyntaxTokens.metadataBytesLabel)\(shaText)\(SessionArtifactPromptSyntaxTokens.metadataInlineVisionSuffix)"
                )
                continue
            }

            guard let rawData = try? Data(contentsOf: fileURL), !rawData.isEmpty else {
                continue
            }
            let samplePrefix = rawData.prefix(SandboxTokens.binaryCheckSampleBytes)
            let isBinary = samplePrefix.contains(SandboxTokens.nulByte)

            if !isBinary,
               let decodedUTF8 = String(data: rawData.prefix(maxInlinePromptBytes), encoding: .utf8) {
                blocks.append(
                    "\(SessionArtifactPromptSyntaxTokens.textAttachmentHeaderPrefix)\(item.fileName)\(SessionArtifactPromptSyntaxTokens.headerClosingBracket)\n\(SessionArtifactPromptSyntaxTokens.codeFenceMarker)\n\(decodedUTF8)\n\(SessionArtifactPromptSyntaxTokens.codeFenceMarker)"
                )
            } else {
                let shaText = item.sha256Hex ?? SHA256Digest.hex(for: rawData)
                blocks.append(
                    "\(SessionArtifactPromptSyntaxTokens.binaryAttachmentHeaderPrefix)\(item.fileName) (\(rawData.count)\(SessionArtifactPromptSyntaxTokens.metadataBytesLabel)\(shaText)\(SessionArtifactPromptSyntaxTokens.metadataPathLabel)\(artifactPath))\(SessionArtifactPromptSyntaxTokens.headerClosingBracket)"
                )
            }
        }

        guard !blocks.isEmpty else {
            return ""
        }
        return "\(SessionArtifactPromptSyntaxTokens.contextSectionHeader)\n" + blocks.joined(separator: "\n\n")
    }

    /// Кодирует карантинные изображения в мультимодальные base64-вложения `LLMChatImageAttachment`.
    func loadImageAttachments(for attachments: [AgentArtifactItem]) -> [LLMChatImageAttachment] {
        guard !attachments.isEmpty else {
            return []
        }

        var encodedImages: [LLMChatImageAttachment] = []
        for item in attachments where item.kind == .image {
            guard let artifactPath = item.artifactFilePath, !artifactPath.isEmpty else {
                continue
            }
            let fileURL = URL(fileURLWithPath: artifactPath, isDirectory: false)
            guard !isSymbolicLink(at: fileURL),
                  !ProtectedPathPolicy.isSecretOrProtectedAttachment(url: fileURL),
                  let rawData = try? Data(contentsOf: fileURL),
                  !rawData.isEmpty,
                  rawData.count <= maxAttachmentBytes else {
                continue
            }

            let ext = fileURL.pathExtension.lowercased()
            let mimeType = Self.resolveImageMIMEType(forExtension: ext)
            encodedImages.append(
                LLMChatImageAttachment(
                    fileName: item.fileName,
                    mimeType: mimeType,
                    base64Data: rawData.base64EncodedString()
                )
            )
        }
        return encodedImages
    }

    private static func resolveImageMIMEType(forExtension ext: String) -> String {
        switch ext {
        case SessionArtifactPromptSyntaxTokens.extJPG, SessionArtifactPromptSyntaxTokens.extJPEG:
            SessionArtifactPromptSyntaxTokens.mimeTypeJPEG
        case SessionArtifactPromptSyntaxTokens.extWebP:
            SessionArtifactPromptSyntaxTokens.mimeTypeWebP
        case SessionArtifactPromptSyntaxTokens.extGIF:
            SessionArtifactPromptSyntaxTokens.mimeTypeGIF
        default:
            SessionArtifactPromptSyntaxTokens.mimeTypePNG
        }
    }
}
