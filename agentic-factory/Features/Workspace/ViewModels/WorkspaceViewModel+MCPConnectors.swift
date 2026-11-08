//
//  WorkspaceViewModel+MCPConnectors.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Расширение WorkspaceViewModel для оркестрации живых MCP-сессий, поповеров быстрой авторизации, пикера ресурсов и баннера эскалации (AC-9, AC-11, AC-12 / SRP / Zero Magic)
//

import Foundation

// MARK: - Синонимы доменных типов для совместимости тестов и API (Zero Breaking Changes)

public typealias MCPServerRuntimeSnapshot = MCPServerSessionSnapshot
public typealias MCPUserEscalationEvent = MCPUserEscalationRequest

nonisolated public enum MCPAccessoryKind: Equatable, Sendable {
    case connected, needsAuth, starting, error, unknown
}

nonisolated extension InfoTileTopAccessory {
    public var mcpAccessoryKind: MCPAccessoryKind {
        switch self {
        case let .status(kind):
            switch kind {
            case .error: return .error
            case .warning: return .needsAuth
            }
        case let .activityRing(_, isSpinning):
            return isSpinning ? .starting : .connected
        default:
            return .unknown
        }
    }
}

nonisolated extension InfoTileEntity {
    public var isEnabled: Bool {
        if case let .icon(systemName) = topAccessory { return systemName == AppSymbols.checkmark }
        return true
    }
    public var statusAccessory: MCPAccessoryKind {
        let direct = topAccessory.mcpAccessoryKind
        if direct != .unknown { return direct }
        if let statusTag = tags.first(where: { $0.label == MCPDomainTokens.statusTagLabel }) {
            switch statusTag.valueText {
            case MCPDomainTokens.statusConnectedBadge: return .connected
            case MCPDomainTokens.statusAuthRequiredBadge: return .needsAuth
            case MCPDomainTokens.statusConnectingBadge: return .starting
            case MCPDomainTokens.statusErrorBadge: return .error
            default: return .unknown
            }
        }
        return .unknown
    }
    public var tag: InfoTileTagItem? {
        tags.first { $0.label == MCPDomainTokens.statusTagLabel } ?? tags.first
    }
}

extension WorkspaceAgentSession {
    public var harnessItems: [InfoTileEntity] {
        (tileListState(for: .harness, kind: .mcp).items)
            + (tileListState(for: .harness, kind: .rulesAndSkills).items)
            + (tileListState(for: .harness, kind: .hooks).items)
    }
    public var pipelineItems: [InfoTileEntity] {
        (tileListState(for: .pipeline, kind: .mcp).items)
            + (tileListState(for: .pipeline, kind: .hooks).items)
    }
}

nonisolated extension MCPServerSessionSnapshot {
    public static func ready(serverID: String, toolsCount: Int = 4, title: String = "TestServer") -> MCPServerSessionSnapshot {
        let tools = (1...toolsCount).map { MCPDiscoveredToolDescriptor(serverID: serverID, serverTitle: title, toolName: "tool_\($0)", description: "Mock \($0)") }
        return MCPServerSessionSnapshot(serverID: serverID, serverTitle: title, scope: .global, transport: .stdio(command: "test", args: []), status: .connected(toolsCount: toolsCount, resourcesCount: 0, promptsCount: 0), discoveredTools: tools)
    }
    public static func needsAuth(serverID: String, title: String = "TestServer") -> MCPServerSessionSnapshot {
        MCPServerSessionSnapshot(serverID: serverID, serverTitle: title, scope: .global, transport: .stdio(command: "test", args: []), status: .authRequired(reason: "Auth required"))
    }
    public static func connecting(serverID: String, title: String = "TestServer") -> MCPServerSessionSnapshot {
        MCPServerSessionSnapshot(serverID: serverID, serverTitle: title, scope: .global, transport: .stdio(command: "test", args: []), status: .connecting)
    }
    public static func failed(serverID: String, title: String = "TestServer", message: String = "Process failed") -> MCPServerSessionSnapshot {
        MCPServerSessionSnapshot(serverID: serverID, serverTitle: title, scope: .global, transport: .stdio(command: "test", args: []), status: .error(message: message))
    }
}

// MARK: - Расширение WorkspaceViewModel

extension WorkspaceViewModel {
    public var activeMCPPopoverTileID: String? {
        get { activeMCPPopoverServerID }
        set { activeMCPPopoverServerID = newValue }
    }

    public var pendingMCPEscalations: [MCPUserEscalationRequest] {
        get { [activeMCPEscalationRequest].compactMap { $0 } }
        set { activeMCPEscalationRequest = newValue.first }
    }

    public func dismissPendingMCPEscalation() {
        resolveEscalation(approved: false)
    }

    public func toggleMCPTileEnabled(id: String) {
        toggleHarnessEntityBinding(id: id, for: selectedAgent)
    }

    public func handleHarnessTileSingleClick(_ tile: InfoTileEntity, in column: WorkspaceTopColumnDescriptor? = nil) {
        if tile.kind == .mcp || column?.kind == .mcp {
            activeMCPPopoverServerID = tile.id
        } else {
            activeMCPPopoverServerID = nil
            toggleHarnessEntityBinding(id: tile.id, for: selectedAgent)
        }
    }

    public func applyMCPServerSnapshots(_ snapshots: [String: MCPServerSessionSnapshot]) {
        mcpServerSnapshots = snapshots
        applyHarnessCatalog(harnessCatalog)
    }

    public func applyMCPEscalationRequest(_ request: MCPUserEscalationRequest?) {
        activeMCPEscalationRequest = request
    }

    public var activeMCPPopoverServerDescriptor: HarnessEntityDescriptor? {
        guard let serverID = activeMCPPopoverServerID else { return nil }
        return harnessCatalog.mcpServers.first { $0.id == serverID }
    }

    public var activeMCPPopoverSnapshot: MCPServerSessionSnapshot? {
        guard let serverID = activeMCPPopoverServerID else { return nil }
        return mcpServerSnapshots[serverID]
    }

    public var availableMCPResources: [MCPDiscoveredResourceDescriptor] {
        mcpServerSnapshots.values
            .flatMap(\.discoveredResources)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func handleQuickAuthSave(for descriptor: HarnessEntityDescriptor, secrets: [String: String]) {
        onQuickAuthSaveAndReconnect?(descriptor, secrets)
    }

    public func handleTestMCPServer(_ descriptor: HarnessEntityDescriptor) {
        onTestMCPServerRequested?(descriptor)
    }

    public func requestOpenConnectorsSettings() {
        activeMCPPopoverServerID = nil
        onOpenConnectorsSettingsRequested?()
    }

    public func resolveEscalation(approved: Bool) {
        activeMCPEscalationRequest = nil
        onResolveMCPEscalation?(approved)
    }

    public func attachMCPResource(serverID: String, uri: String) {
        isMCPResourcePickerPresented = false
        onAttachMCPResourceRequested?(serverID, uri)
    }
}
