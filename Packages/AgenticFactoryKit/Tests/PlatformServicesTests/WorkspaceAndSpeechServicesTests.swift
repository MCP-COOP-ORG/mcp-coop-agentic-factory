// ABOUTME: PlatformServicesTests/WorkspaceAndSpeechServicesTests.swift
// ROLE: Детерминированные модульные тесты WorkspaceSystemService и каскада локалей SpeechAnalyzerService без модальных окон и TCC-запросов.
// BOUNDARIES: Запрещены вызовы NSOpenPanel.runModal(), запись в NSPasteboard.general и захват микрофона.
// CONTEXT: Тестовый сьют PlatformServicesTests пакета AgenticFactoryKit.

import Domain
import Foundation
import PlatformServices
import Testing

@Suite("WorkspaceSystemService & SpeechAnalyzerService Headless Tests")
struct WorkspaceAndSpeechServicesTests {
    private enum TestTokens {
        static let tempPrefix = "afkit-platform-tests-"
        static let realFolderName = "RealProjectRoot"
        static let symlinkFolderName = "SymlinkProjectRoot"
        static let fileAName = "ContextA.md"
        static let fileBName = "ScreenshotB.png"
        static let fakeIDEBundleName = "CursorCustom.app"
        static let missingIDEPath = "/nonexistent-ide-bundle/MissingIDE.app"
        static let pasteboardPayload = "clipboard-isolated-verification-payload"
        static let obsidianSamplePath = "/Users/dev/My Vault/.context/index.md"
        static let obsidianExpectedPrefix = "obsidian://open?path="
    }

    @MainActor
    @Test("WorkspaceSystemService разрешает тестовые переменные окружения, симлинки и изолированный буфер обмена без NSOpenPanel")
    func workspaceSystemNonModalPaths() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent(
            "\(TestTokens.tempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let realProjectURL = tempRoot.appendingPathComponent(TestTokens.realFolderName, isDirectory: true)
        let symlinkProjectURL = tempRoot.appendingPathComponent(TestTokens.symlinkFolderName, isDirectory: true)
        try fm.createDirectory(at: realProjectURL, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: symlinkProjectURL, withDestinationURL: realProjectURL)

        let fileAURL = realProjectURL.appendingPathComponent(TestTokens.fileAName)
        let fileBURL = realProjectURL.appendingPathComponent(TestTokens.fileBName)
        let fakeIDEURL = tempRoot.appendingPathComponent(TestTokens.fakeIDEBundleName, isDirectory: true)
        try fm.createDirectory(at: fakeIDEURL, withIntermediateDirectories: true)

        let isolatedPasteboardName = "com.mcp-coop.tests.pb.\(UUID().uuidString)"
        let service = WorkspaceSystemService(
            environmentOverride: [
                WorkspaceSystemTokens.envKeyTestPickProjectPath: symlinkProjectURL.path,
                WorkspaceSystemTokens.envKeyTestPickContextFiles: " \(fileAURL.path) , \(fileBURL.path) , ",
                WorkspaceSystemTokens.envKeyTestPickExternalIDEPath: fakeIDEURL.path
            ],
            pasteboardName: isolatedPasteboardName
        )

        let pickedProject = try #require(service.pickProjectDirectory())
        #expect(pickedProject.path == realProjectURL.resolvingSymlinksInPath().standardizedFileURL.path)

        let pickedFiles = service.pickContextFiles(mode: .files)
        #expect(pickedFiles.map(\.path) == [fileAURL.path, fileBURL.path])

        let pickedIDE = try #require(service.pickExternalIDEApplication())
        #expect(pickedIDE.displayName == "CursorCustom")
        #expect(pickedIDE.applicationPath == fakeIDEURL.path)

        service.copyToPasteboard(TestTokens.pasteboardPayload)
        #expect(service.readFromPasteboard() == TestTokens.pasteboardPayload)

        let missingIDE = ExternalIDESelection(applicationPath: TestTokens.missingIDEPath, displayName: "Missing")
        #expect(service.openInExternalIDE(targetURL: fileAURL, ide: missingIDE) == false)

        let obsidianURL = try #require(
            ContextGraphTokens.obsidianOpenURL(forCanonicalFilePath: TestTokens.obsidianSamplePath)
        )
        #expect(obsidianURL.absoluteString.hasPrefix(TestTokens.obsidianExpectedPrefix))
        #expect(obsidianURL.absoluteString.contains("My%20Vault"))
        #expect(ContextGraphTokens.obsidianOpenURL(forCanonicalFilePath: "") == nil)
    }

    @MainActor
    @Test("SpeechAnalyzerService безопасно завершает пустую сессию без обращения к аудиоустройствам")
    func speechAnalyzerIdleStopSafety() async {
        let service = SpeechAnalyzerService()
        #expect(!service.hasActiveSession)
        await service.stopTranscribing()
        #expect(!service.hasActiveSession)
    }

    @Test("Каскадный выбор локалей SpeechAnalyzerService дедуплицирует BCP-47 и ограничивает параллельные языки до 2")
    func speechCascadeLocaleSelection() async throws {
        let ruLocale = Locale(identifier: "ru-RU")
        let enLocale = Locale(identifier: "en-US")
        let deLocale = Locale(identifier: "de-DE")

        let bilingual = try await SpeechAnalyzerService.selectCascadeLocales(
            preferredLocale: enLocale,
            preferredLanguageIdentifiers: ["ru-RU", "ru", "en-US", "de-DE"],
            currentLocale: enLocale,
            installedLocales: [ruLocale, enLocale, deLocale],
            resolveSupported: { candidate in
                let prefix = candidate.language.languageCode?.identifier ?? ""
                switch prefix {
                case "ru": return ruLocale
                case "en": return enLocale
                case "de": return deLocale
                default: return nil
                }
            }
        )
        #expect(bilingual.map { $0.identifier(.bcp47) } == ["ru-RU", "en-US"])

        let uninstalledSupportedFallback = try await SpeechAnalyzerService.selectCascadeLocales(
            preferredLocale: deLocale,
            preferredLanguageIdentifiers: ["de-DE"],
            currentLocale: deLocale,
            installedLocales: [],
            resolveSupported: { _ in deLocale }
        )
        #expect(uninstalledSupportedFallback.map { $0.identifier(.bcp47) } == ["de-DE"])

        let installedOnlyFallback = try await SpeechAnalyzerService.selectCascadeLocales(
            preferredLocale: Locale(identifier: "ja-JP"),
            preferredLanguageIdentifiers: [],
            currentLocale: Locale(identifier: "ja-JP"),
            installedLocales: [enLocale],
            resolveSupported: { _ in nil }
        )
        #expect(installedOnlyFallback.map { $0.identifier(.bcp47) } == ["en-US"])

        await #expect(throws: VoiceInputFailureReason.speechModelUnavailable) {
            _ = try await SpeechAnalyzerService.selectCascadeLocales(
                preferredLocale: Locale(identifier: "ja-JP"),
                preferredLanguageIdentifiers: [],
                currentLocale: Locale(identifier: "ja-JP"),
                installedLocales: [],
                resolveSupported: { _ in nil }
            )
        }
    }
}
