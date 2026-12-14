// ABOUTME: PresentationStateTests/SessionSwitchingAndLRUCacheTests.swift
// ROLE: Тесты двухуровневого LRU-кэша и мгновенного Frame-0 переключения сессий во всех сторах PresentationState.
// BOUNDARIES: @MainActor Swift Testing тесты над PresentationState и Domain без файловой системы и сети.
// CONTEXT: Гарантирует отсутствие хвостов старой сессии при miss и мгновенное восстановление кэша при hit.

import Domain
import Foundation
import PresentationState
import Testing

@Suite("PresentationState — Instant Session Switching & LRU Cache")
@MainActor
struct SessionSwitchingAndLRUCacheTests {
    @Test
    func `BoundedLRUCache соблюдает порядок вытеснения и флаг dirty`() {
        var cache = BoundedLRUCache<String, Int>(capacity: 2)
        cache.set(1, for: "a")
        cache.set(2, for: "b")
        #expect(cache.get("a") == 1) // "b" становится самым старым

        cache.set(3, for: "c")
        #expect(cache.peek("b") == nil)
        #expect(cache.peek("a") == 1)
        #expect(cache.peek("c") == 3)

        #expect(!cache.isDirty("a"))
        cache.markDirty("a")
        #expect(cache.isDirty("a"))
        cache.set(10, for: "a")
        #expect(!cache.isDirty("a"))

        cache.markDirty("c")
        cache.remove("c")
        #expect(cache.peek("c") == nil)
        #expect(cache.isDirty("c"))
    }

    @Test
    func `OrchestrationStore мгновенно сбрасывает старый харнес при miss и восстанавливает из Session и Workspace LRU`() {
        let sessionA = UUID()
        let sessionB = UUID()
        let sessionC = UUID()
        let projectPath = "/tmp/project-alpha"

        let descriptor = HarnessEntityDescriptor(
            id: HarnessEntityDescriptor.makeMCPServerID(scope: .local, serverKey: "harness"),
            kind: .mcpServer,
            scope: .local,
            title: "harness",
            sourceDisplayPath: ".mcp.json",
            canonicalFilePath: "\(projectPath)/.mcp.json",
            payload: .mcpServer(transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp"), envKeys: [])
        )
        let catalogA = HarnessCatalogSnapshot(items: [descriptor])
        let snapA = OrchestrationSnapshot(
            harnessCatalog: catalogA,
            mcpSnapshotsByServerID: [
                descriptor.id: MCPServerSessionSnapshot(
                    serverID: descriptor.id,
                    serverTitle: "harness",
                    scope: .local,
                    transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp"),
                    status: .connected(toolsCount: 2, resourcesCount: 0, promptsCount: 0)
                )
            ]
        )

        let store = OrchestrationStore()
        store.prepareForSessionSwitch(sessionA, workspaceRootPath: projectPath)
        store.applyOrchestrationSnapshot(snapA)
        #expect(store.harnessCatalog?.mcpServers.count == 1)
        #expect(store.mcpSnapshotsByServerID.count == 1)

        // Переключение в scratch-сессию (Full MISS): 0 хвостов от project-alpha
        store.prepareForSessionSwitch(sessionB, workspaceRootPath: nil)
        #expect(store.harnessCatalog == nil)
        #expect(store.mcpSnapshotsByServerID.isEmpty)

        // Переключение в новый чат того же project-alpha (Workspace HIT): харнес сразу на месте
        store.prepareForSessionSwitch(sessionC, workspaceRootPath: projectPath)
        #expect(store.harnessCatalog?.mcpServers.count == 1)
        #expect(store.mcpSnapshotsByServerID.isEmpty)

        // Возврат в sessionA (Session HIT): мгновенно возвращаются и харнес, и MCP-снимки
        store.prepareForSessionSwitch(sessionA, workspaceRootPath: projectPath)
        #expect(store.harnessCatalog?.mcpServers.count == 1)
        #expect(store.mcpSnapshotsByServerID[descriptor.id]?.status.isConnected == true)
    }

    @Test
    func `ChatSessionStore, DiagnosticsStore и SourceControlStore восстанавливают кэш и сбрасываются при miss`() {
        let sessionA = UUID()
        let sessionB = UUID()
        let projectPath = "/tmp/repo-alpha"

        // ChatSessionStore
        let chatStore = ChatSessionStore()
        let manifestA = AgentSessionManifest(
            sessionID: sessionA,
            title: "Session A",
            authority: WorkspaceAuthority(
                mode: .projectFolder(bookmarkData: nil, displayPath: projectPath),
                rootDirectoryURL: URL(fileURLWithPath: projectPath, isDirectory: true),
                isWorkspaceTrusted: true
            )
        )
        let msgA = ConversationMessage(role: .user, text: "Hello from A")
        chatStore.applyTimelineSnapshot(ChatTimelineSnapshot(manifest: manifestA, messages: [msgA], events: []))
        chatStore.prepareForSessionSwitch(sessionB)
        #expect(chatStore.messages.isEmpty)
        chatStore.prepareForSessionSwitch(sessionA)
        #expect(chatStore.messages.count == 1)
        #expect(chatStore.messages.first?.text == "Hello from A")

        // DiagnosticsStore
        let diagStore = DiagnosticsStore(activeSessionID: sessionA)
        diagStore.applySnapshot(DiagnosticsSnapshot(artifacts: PresentationPreviewSeeds.sampleArtifacts))
        let expectedArtifactsCount = diagStore.artifacts.count
        #expect(expectedArtifactsCount > 0)
        diagStore.prepareForSessionSwitch(sessionB)
        #expect(diagStore.artifacts.isEmpty)
        diagStore.prepareForSessionSwitch(sessionA)
        #expect(diagStore.artifacts.count == expectedArtifactsCount)

        // SourceControlStore
        let scStore = SourceControlStore(activeSessionID: sessionA)
        scStore.prepareForSessionSwitch(sessionA, workspaceRootPath: projectPath)
        scStore.applySnapshot(SourceControlSnapshot(branchName: "main", isGitRepository: true))
        scStore.prepareForSessionSwitch(sessionB, workspaceRootPath: nil)
        #expect(scStore.branchName == nil)
        scStore.prepareForSessionSwitch(sessionA, workspaceRootPath: projectPath)
        #expect(scStore.branchName == "main")
    }

    @Test
    func `Мутации DiagnosticsStore и SourceControlStore поддерживают консистентность LRU-кэша`() async {
        let sessionA = UUID()
        let sessionB = UUID()
        let projectPath = "/tmp/repo-mutations"

        let diagStore = DiagnosticsStore(
            activeSessionID: sessionA,
            initialSnapshot: DiagnosticsSnapshot(
                logs: [AgentRuntimeLogRecord(level: .info, actorTag: .defaultRoot, message: "Initial log")],
                artifacts: PresentationPreviewSeeds.sampleArtifacts
            )
        )
        let firstArtifact = diagStore.artifacts[0]
        await diagStore.clearLogsPersisting()
        diagStore.removeArtifact(fileName: firstArtifact.fileName, kind: firstArtifact.kind)
        let remainingCount = diagStore.artifacts.count

        diagStore.prepareForSessionSwitch(sessionB)
        #expect(diagStore.logs.isEmpty)
        diagStore.prepareForSessionSwitch(sessionA)
        #expect(diagStore.logs.isEmpty)
        #expect(diagStore.artifacts.count == remainingCount)

        diagStore.evictSession(sessionA)
        diagStore.prepareForSessionSwitch(sessionB)
        diagStore.prepareForSessionSwitch(sessionA)
        #expect(diagStore.artifacts.isEmpty)

        let changedFile = AgentChangedFileItem(
            directoryPath: "Sources",
            fileName: "App.swift",
            kind: .modified,
            addedLines: 4,
            deletedLines: 1
        )
        let scPort = SourceControlActionPort(
            revertFile: { _, _ in SourceControlSnapshot(changedFiles: [], branchName: "main", isGitRepository: true) },
            revertAllChanges: { _ in
                SourceControlSnapshot(changedFiles: [], branchName: "main", isGitRepository: true)
            }
        )
        let scStore = SourceControlStore(activeSessionID: sessionA, port: scPort)
        scStore.prepareForSessionSwitch(sessionA, workspaceRootPath: projectPath)
        scStore.applySnapshot(
            SourceControlSnapshot(changedFiles: [changedFile], branchName: "main", isGitRepository: true)
        )
        await scStore.revertFile(changedFile)
        #expect(scStore.changedFiles.isEmpty)

        scStore.prepareForSessionSwitch(sessionB, workspaceRootPath: nil)
        scStore.prepareForSessionSwitch(sessionA, workspaceRootPath: projectPath)
        #expect(scStore.changedFiles.isEmpty)
        #expect(scStore.branchName == "main")
    }

    @Test
    func `OrchestrationStore синхронизирует кэш при MCP-мутациях, evictSession и не кэширует пустой MISS`() {
        let sessionA = UUID()
        let sessionB = UUID()
        let projectPath = "/tmp/project-mcp"
        let serverID = HarnessEntityDescriptor.makeMCPServerID(scope: .local, serverKey: "context")
        let connectedSnapshot = MCPServerSessionSnapshot(
            serverID: serverID,
            serverTitle: "context",
            scope: .local,
            transport: .streamableHTTP(url: "http://127.0.0.1:9000/mcp"),
            status: .connected(toolsCount: 3, resourcesCount: 0, promptsCount: 0)
        )

        let store = OrchestrationStore()
        store.prepareForSessionSwitch(sessionA, workspaceRootPath: projectPath)
        store.applyActiveSessionMCPUpdate(catalog: nil, snapshotsByServerID: [serverID: connectedSnapshot])

        // Быстрый визит в негидратированную MISS-сессию B и возврат в A не должен кэшировать пустой снимок для B
        store.prepareForSessionSwitch(sessionB, workspaceRootPath: nil)
        #expect(store.mcpSnapshotsByServerID.isEmpty)

        store.prepareForSessionSwitch(sessionA, workspaceRootPath: projectPath)
        #expect(store.mcpSnapshotsByServerID[serverID]?.status.isConnected == true)

        // После evictSession кэш sessionA очищен
        store.evictSession(sessionA)
        store.prepareForSessionSwitch(sessionB, workspaceRootPath: nil)
        store.prepareForSessionSwitch(sessionA, workspaceRootPath: projectPath)
        #expect(store.mcpSnapshotsByServerID.isEmpty)
    }
}
