//
//  SessionArtifactStoreTests.swift
//  agentic-factoryTests
//  Core/Persistence
//  Модульные SDD-тесты Zero-Trust карантинного хранилища артефактов (SessionArtifactStore): права 0o700 на папки и 0o600 на файлы (снятие +x), блокировка симлинков (lstat), секретов (.env, .ssh, .pem, .git/config), лимит размера, извлечение планов/отчётов и инъекция контекста в промпт (AC-3, AC-4, AC-6, AC-7 / Clean Architecture / Zero Magic)
//

import Darwin
import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SessionArtifactStore Zero-Trust Quarantine & Context Injection Tests (AC-3, AC-4, AC-6, AC-7)", .serialized)
struct SessionArtifactStoreTests {
    private static let testDirPrefix = "mcpcoop-artifact-store-tests-"
    private static let validAttachmentFileName = "mcp_server_schema.json"
    private static let validAttachmentContent = "{\"schema\":\"v1\"}\n"
    private static let validImageFileName = "architecture_diagram.png"
    private static let validImageBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    private static let symlinkFileName = "symlink_escape.txt"
    private static let dotenvSecretFileName = ".env.production"
    private static let pemSecretFileName = "private_cert.pem"
    private static let sshDirName = ".ssh"
    private static let sshKeyFileName = "id_ed25519"
    private static let oversizedFileName = "huge_dump.bin"
    private static let canonicalPlanFileName = "implementation_plan.md"
    private static let canonicalPlanContent = "# Implementation Plan\nStep 1: Domain\n"
    private static let canonicalWalkthroughFileName = "walkthrough.md"
    private static let canonicalWalkthroughContent = "# Walkthrough\nVerified 0 errors.\n"
    private static let executableSourcePermissions = 0o755
    private static let permissionMask: mode_t = 0o777
    private static let customSmallMaxBytes = 64
    private static let oversizedByteCount = 128
    private static let sampleUserPrompt = "Analyze attached schema"

    @Test("AC-3 & AC-4: Ingests valid files and images into session quarantine with 0o700 directory and 0o600 file permissions (stripping +x)")
    func ingestValidFilesEnforcesQuarantinePermissionsAndComputesSHA256() throws {
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let externalSourceDirURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: externalSourceDirURL)
        }

        let jsonSourceURL = externalSourceDirURL.appendingPathComponent(Self.validAttachmentFileName)
        try Data(Self.validAttachmentContent.utf8).write(to: jsonSourceURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: Self.executableSourcePermissions],
            ofItemAtPath: jsonSourceURL.path
        )

        let pngSourceURL = externalSourceDirURL.appendingPathComponent(Self.validImageFileName)
        try Data(Self.validImageBytes).write(to: pngSourceURL)

        let store = SessionArtifactStore(sessionsRootURL: sessionsRootURL)
        let sessionID = UUID()
        let result = store.ingestExternalFiles(
            [jsonSourceURL, pngSourceURL],
            sessionID: sessionID,
            actorTag: .mainAgent
        )

        #expect(result.securityWarnings.isEmpty)
        #expect(result.acceptedArtifacts.count == 2)

        // Порядок категорий: Images (.image) -> Attached Files (.attachment)
        #expect(result.acceptedArtifacts.map(\.kind) == [.image, .attachment])
        #expect(result.acceptedArtifacts.map(\.fileName) == [Self.validImageFileName, Self.validAttachmentFileName])

        for item in result.acceptedArtifacts {
            guard let quarantinedPath = item.artifactFilePath else {
                Issue.record("Expected non-nil artifactFilePath in quarantine")
                continue
            }
            #expect(FileManager.default.fileExists(atPath: quarantinedPath))
            #expect(item.byteCount > 0)
            #expect(item.sha256Hex?.count == 64)

            // Проверяем права 0o600 на файле (бит +x гарантированно снят)
            var fileStat = Darwin.stat()
            #expect(Darwin.lstat(quarantinedPath, &fileStat) == 0)
            #expect((fileStat.st_mode & Self.permissionMask) == mode_t(SandboxTokens.ownerOnlyFilePermissions))

            // Проверяем права 0o700 на родительской папке категории
            let parentDirPath = URL(fileURLWithPath: quarantinedPath).deletingLastPathComponent().path
            var dirStat = Darwin.stat()
            #expect(Darwin.lstat(parentDirPath, &dirStat) == 0)
            #expect((dirStat.st_mode & Self.permissionMask) == mode_t(SandboxTokens.ownerOnlyDirectoryPermissions))
        }
    }

    @Test("AC-4: Blocks symbolic links, secret files (.env*, .ssh/*, *.pem), and oversized files (> maxAttachmentBytes)")
    func blocksSymlinksSecretsAndOversizedAttachments() throws {
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let externalSourceDirURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: externalSourceDirURL)
        }

        // 1. Обычный файл-мишень и символическая ссылка на него
        let targetURL = externalSourceDirURL.appendingPathComponent(Self.validAttachmentFileName)
        try Data(Self.validAttachmentContent.utf8).write(to: targetURL)
        let symlinkURL = externalSourceDirURL.appendingPathComponent(Self.symlinkFileName)
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: targetURL)

        // 2. Секретные файлы (.env.production, private_cert.pem, .ssh/id_ed25519)
        let dotenvURL = externalSourceDirURL.appendingPathComponent(Self.dotenvSecretFileName)
        try Data("API_KEY=secret".utf8).write(to: dotenvURL)

        let pemURL = externalSourceDirURL.appendingPathComponent(Self.pemSecretFileName)
        try Data("-----BEGIN PRIVATE KEY-----".utf8).write(to: pemURL)

        let sshDirURL = externalSourceDirURL.appendingPathComponent(Self.sshDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: sshDirURL, withIntermediateDirectories: true)
        let sshKeyURL = sshDirURL.appendingPathComponent(Self.sshKeyFileName)
        try Data("OPENSSH PRIVATE KEY".utf8).write(to: sshKeyURL)

        // 3. Файл, превышающий лимит размера (128 байт при лимите 64 байта)
        let oversizedURL = externalSourceDirURL.appendingPathComponent(Self.oversizedFileName)
        try Data(repeating: 0x41, count: Self.oversizedByteCount).write(to: oversizedURL)

        let store = SessionArtifactStore(
            sessionsRootURL: sessionsRootURL,
            maxAttachmentBytes: Self.customSmallMaxBytes
        )
        let sessionID = UUID()
        let result = store.ingestExternalFiles(
            [symlinkURL, dotenvURL, pemURL, sshKeyURL, oversizedURL],
            sessionID: sessionID,
            actorTag: .mainAgent
        )

        #expect(result.acceptedArtifacts.isEmpty)
        #expect(result.securityWarnings.count == 5)

        let hasSymlinkWarning = result.securityWarnings.contains {
            if case .symlinkRejected = $0 { return true }
            return false
        }
        let secretWarningsCount = result.securityWarnings.filter {
            if case .protectedOrSecretFileBlocked = $0 { return true }
            return false
        }.count
        let hasOversizedWarning = result.securityWarnings.contains {
            if case .fileTooLarge = $0 { return true }
            return false
        }

        #expect(hasSymlinkWarning)
        #expect(secretWarningsCount == 3)
        #expect(hasOversizedWarning)
    }

    @Test("AC-6 & AC-7: Writes generated artifacts, scans workspace root plans/walkthroughs, injects bounded prompt context, and removes quarantined files")
    func writeGeneratedArtifactsScanWorkspaceAndComposePrompt() throws {
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let workspaceRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: workspaceRootURL)
        }

        let store = SessionArtifactStore(sessionsRootURL: sessionsRootURL)
        let sessionID = UUID()

        // 1. Записываем сгенерированный артефакт в карантин
        let attachedItem = try store.storeGeneratedArtifact(
            fileName: Self.validAttachmentFileName,
            kind: .attachment,
            data: Data(Self.validAttachmentContent.utf8),
            sessionID: sessionID,
            actorTag: .mainAgent
        )
        #expect(attachedItem.kind == .attachment)
        #expect(attachedItem.fileName == Self.validAttachmentFileName)

        // 2. Создаём канонические файлы планов и отчётов в корне рабочей области сессии
        let workspacePlanURL = workspaceRootURL.appendingPathComponent(Self.canonicalPlanFileName)
        try Data(Self.canonicalPlanContent.utf8).write(to: workspacePlanURL)
        let workspaceWalkthroughURL = workspaceRootURL.appendingPathComponent(Self.canonicalWalkthroughFileName)
        try Data(Self.canonicalWalkthroughContent.utf8).write(to: workspaceWalkthroughURL)

        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: workspaceRootURL,
            capabilities: .defaultScratchCapabilities
        )

        let scanned = store.scanSessionArtifacts(
            sessionID: sessionID,
            workspaceAuthority: authority,
            actorTag: .mainAgent
        )
        #expect(scanned.securityWarnings.isEmpty)
        #expect(scanned.acceptedArtifacts.map(\.kind) == [.plan, .walkthrough, .attachment])
        #expect(scanned.acceptedArtifacts.map(\.fileName) == [
            Self.canonicalPlanFileName,
            Self.canonicalWalkthroughFileName,
            Self.validAttachmentFileName
        ])

        // 3. Проверяем инъекцию текстового контекста и мультимодальную загрузку картинок в base64 для LLM
        let imageItem = try store.storeGeneratedArtifact(
            fileName: Self.validImageFileName,
            kind: .image,
            data: Data(Self.validImageBytes),
            sessionID: sessionID,
            actorTag: .mainAgent
        )
        let contextSupplement = store.buildPromptContextSupplement(for: [attachedItem, imageItem])
        #expect(contextSupplement.contains(Self.validAttachmentFileName))
        #expect(contextSupplement.contains(Self.validAttachmentContent))
        #expect(contextSupplement.contains(Self.validImageFileName))
        #expect(!contextSupplement.contains(SessionArtifactPromptSyntaxTokens.metadataPathLabel))

        let loadedImages = store.loadImageAttachments(for: [attachedItem, imageItem])
        #expect(loadedImages.count == 1)
        #expect(loadedImages.first?.fileName == Self.validImageFileName)
        #expect(loadedImages.first?.mimeType == SessionArtifactPromptSyntaxTokens.mimeTypePNG)
        #expect(loadedImages.first?.base64Data == Data(Self.validImageBytes).base64EncodedString())

        // 4. Удаляем вложение (чип ×) -> файл удаляется из карантина
        let removed = store.removeArtifact(
            fileName: attachedItem.fileName,
            kind: attachedItem.kind,
            sessionID: sessionID
        )
        #expect(removed)
        if let path = attachedItem.artifactFilePath {
            #expect(!FileManager.default.fileExists(atPath: path))
        }
    }
}
