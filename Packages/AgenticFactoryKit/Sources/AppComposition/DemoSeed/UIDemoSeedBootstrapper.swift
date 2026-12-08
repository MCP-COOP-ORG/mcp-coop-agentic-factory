// ABOUTME: AppComposition/DemoSeed/UIDemoSeedBootstrapper.swift
// ROLE: Детерминированный загрузчик демо-данных для UI-автотестов и интерактивных демонстраций MCP COOP.
// BOUNDARIES: Активируется только при MCP_COOP_UI_DEMO_SEED=1; компилируется только в DEBUG; не блокирует @MainActor дисковым I/O.
// CONTEXT: Заполняет изолированный профиль реалистичными данными проектов, сессий, телеметрии, аудита и диффов.

#if DEBUG
    import CommonFoundation
    import Domain
    import EngineSandbox
    import Foundation
    import PlatformServices
    import PresentationState

    /// Изолированный загрузчик детерминированных демонстрационных данных.
    enum UIDemoSeedBootstrapper {
        static var isDemoSeedEnabled: Bool {
            let env = ProcessInfo.processInfo.environment
            let flag = env[UIDemoSeedTokens.envKeyUIDemoSeed]?.trimmingCharacters(in: .whitespacesAndNewlines)
            return flag == "1" || flag?.lowercased() == "true"
        }

        static var isIsolatedRun: Bool {
            let env = ProcessInfo.processInfo.environment
            let hasProfileRoot = !(env[SandboxSecurityTokens.envKeyProfileRootOverride]?.isEmpty ?? true)
            return isDemoSeedEnabled || hasProfileRoot
        }

        static var requestedLocale: String {
            let env = ProcessInfo.processInfo.environment
            return env[UIDemoSeedTokens.envKeyUILocale]?.trimmingCharacters(in: .whitespacesAndNewlines)
                ?? UIDemoSeedTokens.defaultDemoLocale
        }

        static func resolveUserDefaults(fallback: UserDefaults = .standard) -> UserDefaults {
            guard isIsolatedRun else { return fallback }
            return UserDefaults(suiteName: "org.mcp-coop.uitest.\(UUID().uuidString)") ?? fallback
        }

        /// Выполняет первичное наполнение изолированного временного профиля демо-сущностями.
        static func seedEnvironmentIfNeeded(services: RuntimeServiceGraph) async {
            guard isDemoSeedEnabled else { return }

            let locale = AppLanguageCode(rawValue: requestedLocale) ?? .english
            services.profileStore.languageCode = locale
            services.languageManager.currentLanguage = locale
            services.profileStore.lastActiveSessionID = UIDemoSeedTokens.sessionOneID

            let paths = await UIDemoSeedWorkspaceIO.prepareDemoFilesystemOffMainActor(
                homeDirectoryURL: services.homeDirectoryURL,
                projectConfigStore: services.projectConfigStore,
                modelCatalogStore: services.modelCatalogStore,
                artifactStore: services.artifactStore,
                dailyQuotaStore: services.dailyQuotaStore
            )

            await seedSessionManifests(services: services, paths: paths)
            await seedSessionOneHistory(services: services, sessionID: UIDemoSeedTokens.sessionOneID)
            await seedTelemetryRecords(services: services)
            await seedSecurityAudit(services: services, sessionID: UIDemoSeedTokens.sessionOneID)
        }

        /// Применяет триггер модального окна, если задана переменная окружения `MCP_COOP_UI_DEMO_MODAL`.
        @MainActor
        static func triggerLaunchModalIfRequested(modalRouter: ModalRouter) {
            guard isDemoSeedEnabled else { return }
            let env = ProcessInfo.processInfo.environment
            guard let rawModal = env[UIDemoSeedTokens.envKeyDemoModal]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawModal.isEmpty else {
                return
            }
            UIDemoSeedZeroTrustHooks.triggerByKey(rawModal, on: modalRouter, sessionID: UIDemoSeedTokens.sessionOneID)
        }

        private static func seedSessionManifests(services: RuntimeServiceGraph, paths: DemoWorkspacePaths) async {
            let scratchURL = services.homeDirectoryURL.appendingPathComponent(
                "scratch/\(UIDemoSeedTokens.sessionThreeID)",
                isDirectory: true
            )
            let manifests = [
                AgentSessionManifest(
                    sessionID: UIDemoSeedTokens.sessionOneID,
                    title: UIDemoSeedTokens.sessionOneTitle,
                    authority: WorkspaceAuthority(
                        sessionID: UIDemoSeedTokens.sessionOneID,
                        mode: .projectFolder(bookmarkData: nil, displayPath: paths.projectOneDir.path),
                        rootDirectoryURL: paths.projectOneDir,
                        capabilities: .defaultProjectCapabilities,
                        isWorkspaceTrusted: true
                    ),
                    projectID: UIDemoSeedTokens.projectOneID,
                    isPinned: true
                ),
                AgentSessionManifest(
                    sessionID: UIDemoSeedTokens.sessionTwoID,
                    title: UIDemoSeedTokens.sessionTwoTitle,
                    authority: WorkspaceAuthority(
                        sessionID: UIDemoSeedTokens.sessionTwoID,
                        mode: .projectFolder(bookmarkData: nil, displayPath: paths.projectTwoDir.path),
                        rootDirectoryURL: paths.projectTwoDir,
                        capabilities: .defaultProjectCapabilities,
                        isWorkspaceTrusted: true
                    ),
                    projectID: UIDemoSeedTokens.projectTwoID,
                    isPinned: false
                ),
                AgentSessionManifest(
                    sessionID: UIDemoSeedTokens.sessionThreeID,
                    title: UIDemoSeedTokens.sessionThreeTitle,
                    authority: WorkspaceAuthority(
                        sessionID: UIDemoSeedTokens.sessionThreeID,
                        mode: .scratch(sessionID: UIDemoSeedTokens.sessionThreeID),
                        rootDirectoryURL: scratchURL,
                        capabilities: .defaultProjectCapabilities,
                        isWorkspaceTrusted: true
                    ),
                    projectID: nil,
                    isPinned: false
                )
            ]

            for manifest in manifests {
                try? await services.sessionEventStore.saveManifest(manifest)
            }
        }

        private enum SeedMetrics {
            static let userPromptOffsetSeconds: TimeInterval = -120
            static let agentReplyOffsetSeconds: TimeInterval = -60
            static let logEventOffsetSeconds: TimeInterval = -30
            static let inputTokens = 2400
            static let outputTokens = 640
            static let cacheReadInputTokens = 1800
            static let reasoningOutputTokens = 220
            static let systemPromptTokens = 520
            static let declaredToolCount = 8
            static let ttftMilliseconds = 310
            static let durationMilliseconds = 1420
        }

        private static func seedSessionOneHistory(services: RuntimeServiceGraph, sessionID: UUID) async {
            let userEvent = AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                timestamp: Date().addingTimeInterval(SeedMetrics.userPromptOffsetSeconds),
                payload: .userPromptSubmitted(promptPreview: UIDemoSeedTokens.welcomeUserPrompt, blobReference: nil)
            )
            let agentEvent = AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                timestamp: Date().addingTimeInterval(SeedMetrics.agentReplyOffsetSeconds),
                payload: .agentResponseEmitted(
                    responsePreview: UIDemoSeedTokens.welcomeAgentReply,
                    blobReference: nil,
                    steps: [
                        ConversationAgentStepItem(
                            kind: .thinking,
                            title: "Read Project Topology",
                            status: .succeeded,
                            actorTag: .defaultRoot
                        ),
                        ConversationAgentStepItem(
                            kind: .custom("Zero-Trust"),
                            title: "Verify Zero-Trust Boundaries",
                            status: .succeeded,
                            actorTag: .defaultRoot
                        )
                    ]
                )
            )
            let logEvent = AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                timestamp: Date().addingTimeInterval(SeedMetrics.logEventOffsetSeconds),
                payload: .logEmitted(
                    record: AgentRuntimeLogRecord(
                        level: .info,
                        actorTag: .defaultRoot,
                        message: "Deterministic demo seed loaded successfully."
                    )
                )
            )

            try? await services.sessionEventStore.appendEvent(userEvent)
            try? await services.sessionEventStore.appendEvent(agentEvent)
            try? await services.sessionEventStore.appendEvent(logEvent)
        }

        private static func seedTelemetryRecords(services: RuntimeServiceGraph) async {
            let telemetryStore = JSONLTelemetryStore(
                sessionsRootURL: services.sessionEventStore.sessionsRootURL,
                telemetryRootURL: SandboxTokens.telemetryRootURL(homeDirectoryURL: services.homeDirectoryURL)
            )
            let record = AgentTelemetryStepRecord(
                id: UIDemoSeedTokens.demoStepOneID,
                timestamp: Date().addingTimeInterval(SeedMetrics.agentReplyOffsetSeconds),
                projectID: UIDemoSeedTokens.projectOneID,
                projectName: UIDemoSeedTokens.projectOneName,
                sessionID: UIDemoSeedTokens.sessionOneID,
                turnID: UIDemoSeedTokens.demoTurnID,
                turnIndex: 1,
                promptPreview: UIDemoSeedTokens.welcomeUserPrompt,
                stepIndex: 1,
                agentActor: .defaultRoot,
                engineeringMode: .loop,
                moduleKind: .thinking,
                providerKind: "Anthropic",
                modelID: UIDemoSeedTokens.demoModelOneIdentifier,
                modelDisplayName: UIDemoSeedTokens.demoModelOneTitle,
                usage: LLMTokenUsage(
                    inputTokens: SeedMetrics.inputTokens,
                    outputTokens: SeedMetrics.outputTokens,
                    cacheReadInputTokens: SeedMetrics.cacheReadInputTokens,
                    cacheCreationInputTokens: 0,
                    reasoningOutputTokens: SeedMetrics.reasoningOutputTokens
                ),
                systemPromptTokens: SeedMetrics.systemPromptTokens,
                declaredToolCount: SeedMetrics.declaredToolCount,
                toolCallsEmittedCount: 2,
                ttftMilliseconds: SeedMetrics.ttftMilliseconds,
                durationMilliseconds: SeedMetrics.durationMilliseconds,
                finishStatus: .completed
            )
            try? await telemetryStore.appendStepRecord(record)
        }

        private static func seedSecurityAudit(services: RuntimeServiceGraph, sessionID: UUID) async {
            let auditEvent = SecurityAuditEvent(
                sessionID: sessionID,
                kind: .egressDomainBlocked,
                summary: "Blocked outbound network connection to untrusted host",
                target: "untrusted-telemetry.example.com:443",
                tier: .seatbeltProcess,
                metadata: ["reason": "Domain not in project whitelist"]
            )
            await services.auditLogger.record(auditEvent)
        }
    }
#endif
