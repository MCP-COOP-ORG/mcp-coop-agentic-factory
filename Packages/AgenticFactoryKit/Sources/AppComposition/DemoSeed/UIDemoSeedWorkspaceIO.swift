// ABOUTME: AppComposition/DemoSeed/UIDemoSeedWorkspaceIO.swift
// ROLE: Фоновый (@concurrent) инициализатор файлов, git-репозитория, контекст-графа и конфигов демо-профиля.
// BOUNDARIES: Строго @concurrent / nonisolated без @MainActor I/O; компилируется только в DEBUG.
// CONTEXT: Подготавливает изолированную файловую структуру проектов и диффов для UI-тестов.

#if DEBUG
    import Domain
    import EngineSandbox
    import Foundation

    nonisolated struct DemoWorkspacePaths: Sendable {
        let projectOneDir: URL
        let projectTwoDir: URL
    }

    nonisolated enum UIDemoSeedWorkspaceIO {
        @concurrent
        static func prepareDemoFilesystemOffMainActor(
            homeDirectoryURL: URL,
            projectConfigStore: ProjectConfigStore,
            modelCatalogStore: ModelCatalogStore,
            artifactStore: any SessionArtifactStoring,
            dailyQuotaStore: ModelDailyQuotaStore
        ) async -> DemoWorkspacePaths {
            let paths = createProjectDirectories(homeURL: homeDirectoryURL)
            saveDemoProjectConfigs(paths: paths, store: projectConfigStore)
            initializeDemoGitDiffs(in: paths.projectOneDir)
            seedContextGraphAndHarnessFiles(in: paths.projectOneDir, homeURL: homeDirectoryURL)
            seedModelCatalogAndQuota(
                modelCatalogStore: modelCatalogStore,
                dailyQuotaStore: dailyQuotaStore
            )
            seedDemoArtifact(artifactStore: artifactStore, sessionID: UIDemoSeedTokens.sessionOneID)
            return paths
        }

        private static func createProjectDirectories(homeURL: URL) -> DemoWorkspacePaths {
            let demoProjectsDir = homeURL.appendingPathComponent("DemoProjects", isDirectory: true)
            let projectOneDir = demoProjectsDir.appendingPathComponent("AgenticFactoryDemo", isDirectory: true)
            let projectTwoDir = demoProjectsDir.appendingPathComponent("SandboxPlayground", isDirectory: true)
            try? FileManager.default.createDirectory(at: projectOneDir, withIntermediateDirectories: true)
            try? FileManager.default.createDirectory(at: projectTwoDir, withIntermediateDirectories: true)
            return DemoWorkspacePaths(projectOneDir: projectOneDir, projectTwoDir: projectTwoDir)
        }

        private static func saveDemoProjectConfigs(paths: DemoWorkspacePaths, store: ProjectConfigStore) {
            let projectOne = ProjectResourceConfig(
                id: UIDemoSeedTokens.projectOneID,
                name: UIDemoSeedTokens.projectOneName,
                rootDirectoryURL: paths.projectOneDir,
                isTrusted: true,
                allowedNetworkDomains: ["api.anthropic.com", "github.com"]
            )
            let projectTwo = ProjectResourceConfig(
                id: UIDemoSeedTokens.projectTwoID,
                name: UIDemoSeedTokens.projectTwoName,
                rootDirectoryURL: paths.projectTwoDir,
                isTrusted: true,
                allowedNetworkDomains: ["generativelanguage.googleapis.com"]
            )
            try? store.saveProjectConfig(projectOne)
            try? store.saveProjectConfig(projectTwo)
        }

        private static func initializeDemoGitDiffs(in projectDir: URL) {
            let fileOneURL = projectDir.appendingPathComponent("Package.swift", isDirectory: false)
            let fileTwoURL = projectDir.appendingPathComponent("README.md", isDirectory: false)

            let initialPackage = "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"AgenticFactoryDemo\")\n"
            let initialReadme = "# AgenticFactory Demo\nInitial workspace state.\n"
            try? initialPackage.write(to: fileOneURL, atomically: true, encoding: .utf8)
            try? initialReadme.write(to: fileTwoURL, atomically: true, encoding: .utf8)

            runGit(["init"], in: projectDir)
            runGit(["config", "user.name", "Demo Agent"], in: projectDir)
            runGit(["config", "user.email", "demo@mcp-coop.local"], in: projectDir)
            runGit(["add", "."], in: projectDir)
            runGit(["commit", "-m", "chore: initial demo seed"], in: projectDir)

            let modifiedPackage = """
            // swift-tools-version: 6.0
            import PackageDescription

            let package = Package(
                name: "AgenticFactoryDemo",
                platforms: [.macOS(.v26)]
            )
            """
            let modifiedReadme = "# AgenticFactory Demo\nDeterministic seed workspace with verified Zero-Trust diffs.\n"
            try? modifiedPackage.write(to: fileOneURL, atomically: true, encoding: .utf8)
            try? modifiedReadme.write(to: fileTwoURL, atomically: true, encoding: .utf8)
        }

        private static func runGit(_ arguments: [String], in directory: URL) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = arguments
            process.currentDirectoryURL = directory
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
            process.waitUntilExit()
        }

        private static func seedContextGraphAndHarnessFiles(in projectDir: URL, homeURL: URL) {
            seedDemoContextGraphFiles(in: projectDir)

            let agentsContent = "# AGENTS.md\n\n## Demo Rules\n- Enforce Zero-Trust boundaries.\n"
            try? agentsContent.write(
                to: projectDir.appendingPathComponent("AGENTS.md", isDirectory: false),
                atomically: true,
                encoding: .utf8
            )

            let mcpJSON = """
            {
              "mcpServers": {
                "filesystem-mcp": {
                  "command": "/bin/cat",
                  "args": []
                }
              }
            }
            """
            try? mcpJSON.write(
                to: projectDir.appendingPathComponent(".mcp.json", isDirectory: false),
                atomically: true,
                encoding: .utf8
            )
            let globalMCPURL = SandboxTokens.mcpConfigFileURL(homeDirectoryURL: homeURL)
            try? FileManager.default.createDirectory(
                at: globalMCPURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? mcpJSON.write(to: globalMCPURL, atomically: true, encoding: .utf8)
        }

        private static let demoGraphIndexMarkdown = """
        ---
        id: "graph:index"
        entityType: "GraphIndex"
        title: "AgenticFactory Demo Index"
        summary: "Deterministic context graph root for UI testing."
        layer: "CrossCutting"
        status: "active"
        tags: ["demo-graph"]
        relations:
          - type: "CONTAINS"
            target: "[[sys-demo]]"
        ---
        # AgenticFactory Demo Context Graph
        Root architectural map for demo verification.
        """

        private static let demoGraphSystemMarkdown = """
        ---
        id: "sys:demo"
        entityType: "System"
        title: "Demo Core System"
        summary: "Deterministic demo system branch."
        layer: "Domain"
        status: "active"
        tags: ["demo-core"]
        relations:
          - type: "CONTAINS"
            target: "[[mod-demo-core]]"
        ---
        # Demo Core System
        System node for interactive graph inspection.
        """

        private static let demoGraphModuleMarkdown = """
        ---
        id: "mod:demo-core"
        entityType: "Module"
        title: "Demo Core Module"
        summary: "Leaf module node for depth and lens verification."
        layer: "Domain"
        status: "active"
        tags: ["demo-module"]
        source_files: ["Package.swift"]
        ---
        # Demo Core Module
        Leaf module node in demo workspace.
        """

        private static func seedDemoContextGraphFiles(in projectDir: URL) {
            let contextDir = projectDir.appendingPathComponent(".context", isDirectory: true)
            let systemsDir = contextDir.appendingPathComponent("entities/systems", isDirectory: true)
            let modulesDir = contextDir.appendingPathComponent("entities/modules", isDirectory: true)
            try? FileManager.default.createDirectory(at: systemsDir, withIntermediateDirectories: true)
            try? FileManager.default.createDirectory(at: modulesDir, withIntermediateDirectories: true)

            try? demoGraphIndexMarkdown.write(
                to: contextDir.appendingPathComponent("index.md"),
                atomically: true,
                encoding: .utf8
            )
            try? demoGraphSystemMarkdown.write(
                to: systemsDir.appendingPathComponent("sys-demo.md"),
                atomically: true,
                encoding: .utf8
            )
            try? demoGraphModuleMarkdown.write(
                to: modulesDir.appendingPathComponent("mod-demo-core.md"),
                atomically: true,
                encoding: .utf8
            )
        }

        private static func seedModelCatalogAndQuota(
            modelCatalogStore: ModelCatalogStore,
            dailyQuotaStore: ModelDailyQuotaStore
        ) {
            let modelOne = LLMModelDescriptor(
                id: UIDemoSeedTokens.demoModelOneID,
                title: UIDemoSeedTokens.demoModelOneTitle,
                provider: "Anthropic",
                modelIdentifier: UIDemoSeedTokens.demoModelOneIdentifier,
                recommendedTag: .thinking,
                isDefault: true
            )
            let modelTwo = LLMModelDescriptor(
                id: UIDemoSeedTokens.demoModelTwoID,
                title: UIDemoSeedTokens.demoModelTwoTitle,
                provider: "Google",
                modelIdentifier: UIDemoSeedTokens.demoModelTwoIdentifier,
                recommendedTag: .decision,
                isDefault: false
            )
            let config = LLMModelCatalogConfiguration(
                models: [modelOne, modelTwo],
                moduleChainsByAgent: [
                    AgentActorTag.defaultRoot.code: [
                        AgentModelModuleKind.thinking.rawValue: [modelOne.id],
                        AgentModelModuleKind.decision.rawValue: [modelTwo.id]
                    ]
                ]
            )
            try? modelCatalogStore.saveCatalogConfiguration(config)
            dailyQuotaStore.incrementDailyUsage(for: UIDemoSeedTokens.demoModelOneIdentifier)
        }

        private static func seedDemoArtifact(artifactStore: any SessionArtifactStoring, sessionID: UUID) {
            let planData = Data("# Architectural Plan\nVerification plan for UI tour.".utf8)
            _ = try? artifactStore.storeGeneratedArtifact(
                fileName: "plan.md",
                kind: .plan,
                data: planData,
                sessionID: sessionID,
                actorTag: .defaultRoot
            )
        }
    }
#endif
