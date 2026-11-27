// ABOUTME: DesignSystemTests/LanguageManagerAndDiagnosticsLocalizationTests.swift
// ROLE: Проверка реактивности LanguageManager, записи в AppProfileStoring и двуязычной локализации всех доменных контуров.
// BOUNDARIES: Использует чистый in-memory стаб на Synchronization.Mutex без обращения к UserDefaults или сети.
// CONTEXT: Тестовый сьют DesignSystemTests пакета AgenticFactoryKit.

@testable import DesignSystem
import Domain
import Foundation
import Observation
import Synchronization
import Testing

private final class InMemoryProfileStoreStub: AppProfileStoring {
    private struct State {
        var themeMode: AppThemeMode = .system
        var languageCode: AppLanguageCode = .system
        var engineeringMode: AgentEngineeringMode = .loop
        var contextGraphMode: AgentContextGraphMode = .enabled
        var apiRateLimitMode: AgentAPIRateLimitMode = .unlimited
        var sandboxRoutingPolicy: SandboxRoutingPolicy = .autoHybrid
        var lastActiveSessionID: UUID?
        var autoCleanEmptyScratchSessions = true
        var externalIDE: ExternalIDESelection?
    }

    private let state = Mutex(State())

    nonisolated init(initialLanguage: AppLanguageCode = .system) {
        state.withLock { $0.languageCode = initialLanguage }
    }

    nonisolated var themeMode: AppThemeMode {
        get { state.withLock { $0.themeMode } }
        set { state.withLock { $0.themeMode = newValue } }
    }

    nonisolated var languageCode: AppLanguageCode {
        get { state.withLock { $0.languageCode } }
        set { state.withLock { $0.languageCode = newValue } }
    }

    nonisolated var engineeringMode: AgentEngineeringMode {
        get { state.withLock { $0.engineeringMode } }
        set { state.withLock { $0.engineeringMode = newValue } }
    }

    nonisolated var contextGraphMode: AgentContextGraphMode {
        get { state.withLock { $0.contextGraphMode } }
        set { state.withLock { $0.contextGraphMode = newValue } }
    }

    nonisolated var apiRateLimitMode: AgentAPIRateLimitMode {
        get { state.withLock { $0.apiRateLimitMode } }
        set { state.withLock { $0.apiRateLimitMode = newValue } }
    }

    nonisolated var sandboxRoutingPolicy: SandboxRoutingPolicy {
        get { state.withLock { $0.sandboxRoutingPolicy } }
        set { state.withLock { $0.sandboxRoutingPolicy = newValue } }
    }

    nonisolated var lastActiveSessionID: UUID? {
        get { state.withLock { $0.lastActiveSessionID } }
        set { state.withLock { $0.lastActiveSessionID = newValue } }
    }

    nonisolated var autoCleanEmptyScratchSessions: Bool {
        get { state.withLock { $0.autoCleanEmptyScratchSessions } }
        set { state.withLock { $0.autoCleanEmptyScratchSessions = newValue } }
    }

    nonisolated var externalIDE: ExternalIDESelection? {
        get { state.withLock { $0.externalIDE } }
        set { state.withLock { $0.externalIDE = newValue } }
    }
}

@Suite("LanguageManager Reactivity & Domain Localization Coverage")
struct LanguageManagerAndDiagnosticsLocalizationTests {
    private static let cyrillicRegex = "\\p{Cyrillic}"

    private func assertBilingualDistinct(
        _ render: (LanguageManager) -> String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let en = LanguageManager(defaultLanguage: .english)
        let ru = LanguageManager(defaultLanguage: .russian)
        let enValue = render(en)
        let ruValue = render(ru)

        #expect(!enValue.isEmpty, sourceLocation: sourceLocation)
        #expect(!ruValue.isEmpty, sourceLocation: sourceLocation)
        #expect(
            enValue != ruValue,
            "Expected distinct EN and RU strings, got: \(enValue)",
            sourceLocation: sourceLocation
        )
        #expect(
            ruValue.range(of: Self.cyrillicRegex, options: .regularExpression) != nil,
            "Expected Cyrillic characters in RU string: \(ruValue)",
            sourceLocation: sourceLocation
        )
    }

    @Test
    func `LanguageManager switches reactively across english, russian, and system with profile persistence`() {
        let profile = InMemoryProfileStoreStub(initialLanguage: .system)
        let manager = LanguageManager(
            profileStore: profile,
            preferredLanguages: ["fr-CA", "ru-RU", "en-US"]
        )

        #expect(manager.currentLanguage == .system)
        #expect(manager.resolvedLanguageCode == "ru")
        #expect(manager.activeLocale.identifier == "ru")

        let observedInvalidation = Mutex(false)
        withObservationTracking {
            _ = AppStrings.Modal.closeButton(manager: manager)
        } onChange: {
            observedInvalidation.withLock { $0 = true }
        }

        manager.currentLanguage = .english
        #expect(observedInvalidation.withLock { $0 })
        #expect(profile.languageCode == .english)
        #expect(manager.resolvedLanguageCode == "en")
        #expect(manager.activeLocale.identifier == "en")
        let englishTitle = AppStrings.Modal.closeButton(manager: manager)
        #expect(!englishTitle.isEmpty)

        manager.currentLanguage = .russian
        #expect(profile.languageCode == .russian)
        #expect(manager.resolvedLanguageCode == "ru")
        #expect(manager.activeLocale.identifier == "ru")
        let russianTitle = AppStrings.Modal.closeButton(manager: manager)
        #expect(!russianTitle.isEmpty)
        #expect(russianTitle != englishTitle)

        let fallbackSystemManager = LanguageManager(
            defaultLanguage: .system,
            preferredLanguages: ["ja-JP", "de-DE"]
        )
        #expect(fallbackSystemManager.resolvedLanguageCode == "en")
    }

    @Test
    func `All 20 RuntimeDiagnosticCode cases localize into distinct EN and RU messages`() {
        let codes: [RuntimeDiagnosticCode] = [
            .llmNoModelConfigured,
            .llmRateLimitChainRotated(throttledModel: "Model-A", readyModel: "Model-B"),
            .llmRateLimitPacingWait(modelTitle: "Model-A", seconds: 4),
            .llmRequestStarted(modelTitle: "Sonnet", provider: "Anthropic", modelID: "claude-sonnet"),
            .llmRequestSucceeded(modelTitle: "Sonnet"),
            .llmRequestFailed(modelTitle: "Sonnet", reason: "502"),
            .llmRateLimitCooldownRetry(modelTitle: "Gemini", waitSeconds: 12, attempt: 1, maxAttempts: 3),
            .llmDailyQuotaExhausted(modelTitle: "Gemini", limit: 100),
            .llmFallbackTriggered(failedModel: "Primary", nextModel: "Backup", reason: "timeout"),
            .externalHookBlockedDigest,
            .sessionStartScratchVerified,
            .sessionStartProjectVerified,
            .worktreeIsolationActivated(path: "/tmp/wt"),
            .directCheckoutRestored(path: "/tmp/repo"),
            .offlinePromptAcknowledged,
            .defaultUntitledSessionTitle,
            .gitPushSucceeded(branch: "main"),
            .gitPushFailed(reason: "rejected"),
            .changesFileReverted(relativePath: "Sources/App.swift"),
            .changesAllFilesReverted(count: 5)
        ]

        #expect(codes.count == 20)
        for code in codes {
            assertBilingualDistinct { manager in
                AppStrings.diagnosticMessage(code, manager: manager)
            }
        }
        assertBilingualDistinct { manager in
            AppStrings.activityLogTitle(
                for: .llmDailyQuotaExhausted(modelTitle: "Gemini", limit: 100),
                manager: manager
            )
        }

        let enFallback = AppStrings.diagnosticMessage(
            .llmFallbackTriggered(failedModel: "Alpha", nextModel: "Beta", reason: "429"),
            manager: LanguageManager(defaultLanguage: .english)
        )
        #expect(enFallback.contains("Alpha"))
        #expect(enFallback.contains("Beta"))
        #expect(enFallback.contains("429"))
    }

    @Test
    func `All Domain/Errors types localize exhaustively across EN and RU`() {
        let handoffState = BrowserHumanHandoffState(
            reason: .botDetectionOrCaptcha,
            origin: "https://example.com",
            detectedSignal: "turnstile"
        )
        let errors: [any Error] = [
            LLMRuntimeError.noModelConfigured(module: .thinking),
            LLMRuntimeError.missingAPIKey(modelTitle: "Claude"),
            LLMRuntimeError.invalidEndpoint(provider: "Custom"),
            LLMRuntimeError.authenticationFailed(modelTitle: "Claude", message: "401"),
            LLMRuntimeError.rateLimitedOrQuotaExhausted(statusCode: 429, message: "quota"),
            LLMRuntimeError.serverError(statusCode: 503, message: "unavailable"),
            LLMRuntimeError.networkFailure(message: "offline"),
            SandboxExecutionError.pathOutsideBoundary(path: "/etc/passwd", rootPath: "/tmp/ws"),
            SandboxExecutionError.symlinkEscapeDetected(symlinkPath: "link", resolvedTarget: "/etc"),
            SandboxExecutionError.protectedPathMutationAttempt(relativePath: ".git/hooks/pre-commit"),
            SandboxExecutionError.capabilityDenied(required: WorkspaceCapability(rawValue: 0x04)),
            SandboxExecutionError.scratchDirectoryCreationFailed(reason: "EACCES"),
            SandboxExecutionError.snapshotCreationFailed(reason: "worktree error"),
            SandboxExecutionError.executableNotFound(path: "/usr/bin/missing"),
            SandboxExecutionError.untrustedHookScriptDigest(scriptPath: "hook.sh", actualSHA256: "deadbeef"),
            SandboxExecutionError.timedOut(milliseconds: 5000),
            SandboxExecutionError.processLaunchFailed(reason: "posix_spawn"),
            SandboxExecutionError.microVMRuntimeUnavailable(reason: "image missing"),
            AgentToolValidationError("missing path"),
            BrowserSandboxError.blockedScheme("file"),
            BrowserSandboxError.blockedHorizonOrigin("http://127.0.0.1:8080"),
            BrowserSandboxError.downloadExceedsSizeLimit(20_000_000),
            BrowserSandboxError.invalidElementReference(99),
            BrowserSandboxError.navigationFailed("SSL error"),
            BrowserSandboxError.humanHandoffRequired(handoffState),
            SystemHarnessDatasetLoaderError.missingResource("agents.json"),
            SystemHarnessDatasetLoaderError.invalidJSON("unexpected token"),
            VoiceInputFailureReason.microphonePermissionDenied,
            VoiceInputFailureReason.speechModelUnavailable,
            VoiceInputFailureReason.audioCaptureFailed,
            AgentArtifactSecurityWarning.symlinkRejected(path: "bad-link"),
            AgentArtifactSecurityWarning.protectedOrSecretFileBlocked(path: ".env"),
            AgentArtifactSecurityWarning.fileTooLarge(path: "dump.bin", byteCount: 20000, maxBytes: 10000),
            AgentArtifactSecurityWarning.invalidFileType(path: "fifo.pipe")
        ]

        for error in errors {
            assertBilingualDistinct { manager in
                AppStrings.domainErrorMessage(error, manager: manager)
            }
        }
    }

    @Test
    func `Subagents, Sandbox, Browser, and Cognitive localizers produce distinct EN and RU output`() {
        for actor in [AgentActorTag.mainAgent, .subAgent(index: 2)] {
            #expect(!AppStrings.actorBadge(actor).isEmpty)
            assertBilingualDistinct { AppStrings.actorRoleTitle(actor, manager: $0) }
            assertBilingualDistinct { AppStrings.actorRoleDescription(actor, manager: $0) }
        }

        for state in SubagentLifecycleState.allCases {
            assertBilingualDistinct { AppStrings.subagentStateTitle(state, manager: $0) }
            assertBilingualDistinct { AppStrings.subagentStateDescription(state, manager: $0) }
        }

        for tier in SandboxExecutionTier.allCases {
            assertBilingualDistinct { AppStrings.sandboxTierTitle(tier, manager: $0) }
            assertBilingualDistinct { AppStrings.sandboxTierBadge(tier, manager: $0) }
            assertBilingualDistinct { AppStrings.sandboxTierDescription(tier, manager: $0) }
        }

        for policy in [SandboxRoutingPolicy.autoHybrid, .seatbeltOnly, .preferMicroVM] {
            assertBilingualDistinct { AppStrings.sandboxRoutingTitle(policy, manager: $0) }
            assertBilingualDistinct { AppStrings.sandboxRoutingDescription(policy, manager: $0) }
        }

        for mode in AgentLocalPermissionMode.allCases {
            assertBilingualDistinct { AppStrings.permissionModeBadge(mode, manager: $0) }
            assertBilingualDistinct { AppStrings.permissionModeTitle(mode, manager: $0) }
            assertBilingualDistinct { AppStrings.permissionModeDescription(mode, manager: $0) }
        }

        for horizon in [BrowserNetworkHorizonMode.externalWeb, .localDevPreview(port: 3000)] {
            assertBilingualDistinct { AppStrings.browserHorizonBadge(horizon, manager: $0) }
            assertBilingualDistinct { AppStrings.browserHorizonDescription(horizon, manager: $0) }
        }

        for reason in BrowserHumanHandoffReason.allCases {
            assertBilingualDistinct { AppStrings.browserHandoffReasonTitle(reason, manager: $0) }
            assertBilingualDistinct { AppStrings.browserHandoffReasonDescription(reason, manager: $0) }
        }

        for node in AgentCognitiveNodeKind.allCases {
            #expect(AppStrings.cognitiveNodeBadge(node) == node.bracketedBadge)
            assertBilingualDistinct { AppStrings.cognitiveNodeTitle(node, manager: $0) }
            assertBilingualDistinct { AppStrings.cognitiveNodeDescription(node, manager: $0) }
        }
    }

    @Test
    func `Zero-Trust Sandbox v2 localizers produce distinct EN and RU output`() {
        for policy in BrowserDownloadPolicy.allCases {
            assertBilingualDistinct { AppStrings.ZeroTrust.browserDownloadPolicyTitle(policy, manager: $0) }
            assertBilingualDistinct { AppStrings.ZeroTrust.browserDownloadPolicyDescription(policy, manager: $0) }
        }

        for kind in SecurityAuditEventKind.allCases {
            assertBilingualDistinct { AppStrings.ZeroTrust.securityAuditEventKindTitle(kind, manager: $0) }
        }

        let ociStatuses: [OCIImageStatusSnapshot] = [
            .notInstalled,
            .pulling(progress: 0.42),
            .ready(reference: "alpine:3.20", digest: "sha256:abc", totalBytes: 1024),
            .unavailable(reason: "Virtualization disabled"),
            .failed(message: "Network timeout")
        ]
        for status in ociStatuses {
            assertBilingualDistinct { AppStrings.ZeroTrust.ociStatusTitle(status, manager: $0) }
        }

        assertBilingualDistinct { AppStrings.ZeroTrust.contourBadgeTitle(.initial, manager: $0) }
        assertBilingualDistinct {
            AppStrings.ZeroTrust.contourBadgeTitle(
                ActiveSandboxContourBadge(tier: .seatbeltProcess, isShadowDryRunActive: true),
                manager: $0
            )
        }
        assertBilingualDistinct { AppStrings.ZeroTrust.contourThreatsBlocked(3, manager: $0) }
        assertBilingualDistinct { AppStrings.ZeroTrust.formattedMemoryMB(1024, manager: $0) }
        assertBilingualDistinct { AppStrings.ZeroTrust.formattedOutputBytes(524_288, manager: $0) }
    }

    @Test
    func `Models, MCP, Slash, and @-Mention localizers produce distinct EN and RU output`() {
        for mode in AgentEngineeringMode.allCases {
            assertBilingualDistinct { AppStrings.engineeringModeTitle(mode, manager: $0) }
            assertBilingualDistinct { AppStrings.engineeringModeDescription(mode, manager: $0) }
        }

        for mode in AgentAPIRateLimitMode.allCases {
            assertBilingualDistinct { AppStrings.rateLimitModeTitle(mode, manager: $0) }
            assertBilingualDistinct { AppStrings.rateLimitModeDescription(mode, manager: $0) }
        }

        let mcpStatuses: [MCPServerConnectionStatus] = [
            .disconnected,
            .connecting,
            .connected(toolsCount: 4, resourcesCount: 2, promptsCount: 1),
            .authRequired(reason: "OAuth"),
            .error(message: "EOF")
        ]
        for status in mcpStatuses {
            assertBilingualDistinct { AppStrings.mcpStatusBadge(status, manager: $0) }
            assertBilingualDistinct { AppStrings.mcpStatusDetail(status, manager: $0) }
        }

        let transports: [MCPTransportKind] = [
            .stdio(command: "npx", args: ["-y", "server"]),
            .streamableHTTP(url: "https://mcp.example.com")
        ]
        for transport in transports {
            assertBilingualDistinct { AppStrings.mcpTransportTitle(transport, manager: $0) }
            assertBilingualDistinct { AppStrings.mcpTransportBadge(transport, manager: $0) }
            assertBilingualDistinct { AppStrings.mcpTransportDescription(transport, manager: $0) }
        }

        verifySlashAndAtMentionLocalizers()
    }

    private func verifySlashAndAtMentionLocalizers() {
        let slashCategories: [SlashCommandCategory] = [
            .systemHarness(.plan),
            .skill(skillEntityID: "swift", scope: .local, canonicalFilePath: "/p/SKILL.md"),
            .skill(skillEntityID: "macos", scope: .global, canonicalFilePath: "/g/SKILL.md")
        ]
        for category in slashCategories {
            assertBilingualDistinct { AppStrings.slashCategoryTitle(category, manager: $0) }
            assertBilingualDistinct { AppStrings.slashCategoryBadge(category, manager: $0) }
        }

        for kind in BuiltInSlashCommandKind.allCases {
            assertBilingualDistinct { AppStrings.builtInSlashCommandTitle(kind, manager: $0) }
            assertBilingualDistinct { AppStrings.builtInSlashCommandSummary(kind, manager: $0) }
        }

        for behavior in [SlashCommandExecutionBehavior.kernelAction, .workflowDirective] {
            assertBilingualDistinct { AppStrings.slashExecutionBehaviorTitle(behavior, manager: $0) }
        }

        for lifecycle in [SlashCommandLifecycleMode.oneShot, .stickyReadOnly] {
            assertBilingualDistinct { AppStrings.slashLifecycleModeTitle(lifecycle, manager: $0) }
        }
        assertBilingualDistinct { AppStrings.slashStickyModeBadge(commandSlug: "plan", manager: $0) }

        for contour in AtMentionContour.allCases {
            assertBilingualDistinct { AppStrings.atMentionContourTitle(contour, manager: $0) }
            assertBilingualDistinct { AppStrings.atMentionContourSummary(contour, manager: $0) }
        }

        for badge in AtMentionBadgeKind.allCases {
            assertBilingualDistinct { AppStrings.atMentionBadgeLabel(badge, manager: $0) }
        }

        let mentionWarnings: [AtMentionSecurityWarningKind] = [
            .symlinkEscapeRejected(path: "bad"),
            .protectedPathBlocked(path: ".env"),
            .nonexistentTarget(token: "missing.swift"),
            .readFailed(path: "file.swift", reason: "EIO"),
            .tokenBudgetExceeded(token: "huge.swift", estimatedTokens: 64000)
        ]
        for warning in mentionWarnings {
            assertBilingualDistinct { AppStrings.atMentionWarningMessage(warning, manager: $0) }
        }
    }

    @Test
    func `Workspace and settings core domain enums localize across EN and RU`() {
        for theme in [AppThemeMode.system, .light, .dark] {
            assertBilingualDistinct { AppStrings.themeTitle(theme, manager: $0) }
        }

        for isolation in [WorkspaceIsolationMode.directCheckout, .isolatedSnapshot] {
            assertBilingualDistinct { AppStrings.isolationModeTitle(isolation, manager: $0) }
            assertBilingualDistinct { AppStrings.isolationModeBadge(isolation, manager: $0) }
            assertBilingualDistinct { AppStrings.isolationModeDescription(isolation, manager: $0) }
        }

        for dockMode in [WorkspaceBottomInputMode.prompt, .terminal] {
            assertBilingualDistinct { AppStrings.bottomInputModeTitle(dockMode, manager: $0) }
        }

        for attachmentMode in [PromptContextAttachmentMode.files, .images, .connectors] {
            assertBilingualDistinct { AppStrings.attachmentModeTitle(attachmentMode, manager: $0) }
        }

        for artifactKind in [AgentArtifactKind.plan, .walkthrough, .image, .attachment] {
            assertBilingualDistinct { AppStrings.artifactKindTitle(artifactKind, manager: $0) }
        }

        for logLevel in [AgentLogLevel.success, .info, .warning, .error] {
            assertBilingualDistinct { AppStrings.logLevelTitle(logLevel, manager: $0) }
        }

        let en = LanguageManager(defaultLanguage: .english)
        let ru = LanguageManager(defaultLanguage: .russian)
        for ide in [KnownExternalIDE.xcode, .cursor, .vsCode, .windsurf, .zed, .antigravity] {
            #expect(!AppStrings.externalIDETitle(ide, manager: en).isEmpty)
            #expect(!AppStrings.externalIDETitle(ide, manager: ru).isEmpty)
        }
        assertBilingualDistinct { AppStrings.customExternalIDELabel(manager: $0) }
        verifyModelAccordionAndMetadataSettingsLocalizers()
    }

    private func verifyModelAccordionAndMetadataSettingsLocalizers() {
        assertBilingualDistinct { AppStrings.Settings.modelsEmpty(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelsAddButton(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelAdvancedSectionTitle(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelQuotasLabel(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelPricingLabel(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelMetadataValidationError(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldRPM(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldRPMPlaceholder(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldTPM(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldTPMPlaceholder(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldRPD(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldRPDPlaceholder(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldContextWindow(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldContextWindowPlaceholder(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldPriceInput(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldPriceOutput(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldPriceCacheRead(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldPriceCacheWrite(manager: $0) }
        assertBilingualDistinct { AppStrings.Settings.modelFieldPricePlaceholder(manager: $0) }
    }
}
