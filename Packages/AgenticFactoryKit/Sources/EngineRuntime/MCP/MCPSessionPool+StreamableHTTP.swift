// ABOUTME: EngineRuntime/MCP/MCPSessionPool+StreamableHTTP.swift
// ROLE: Политика доверенного loopback и SSRF/egress-валидация Streamable HTTP MCP-транспортов в MCPSessionPool.
// BOUNDARIES: Строгий internal import MCP; локальный loopback разрешается только для global или trusted workspace.
// CONTEXT: Расширение резолвинга Streamable HTTP для MCPSessionPool в модуле EngineRuntime (MCP).

internal import MCP
import Domain
import EngineSandbox
import Foundation

struct StreamableResolutionRequest {
    let urlString: String
    let workspaceAuthority: WorkspaceAuthority?
    let failureContext: StreamableFailureContext
}

struct StreamableFailureContext {
    let server: HarnessEntityDescriptor
    let transportKind: HarnessMCPTransportKind
    let envKeys: [String]
    let poolKey: MCPSessionPoolKey
}

private struct ParsedStreamableHTTPTarget {
    let url: URL
    let scheme: String
    let host: String
    let port: UInt16
}

extension MCPSessionPool {
    func resolveStreamableHTTPTransport(_ request: StreamableResolutionRequest) async -> TransportResolutionOutcome {
        guard let target = Self.parseStreamableHTTPURL(request.urlString) else {
            return failStreamableHTTPTransport(
                request.failureContext,
                message: "\(MCPSessionPoolTokens.insecureTransportErrorPrefix)\(request.urlString)"
            )
        }
        if PrivateIPRangeGuard.isExactLoopbackHostName(target.host) {
            return await resolveTrustedLoopbackTransport(
                target: target,
                context: request.failureContext,
                workspaceAuthority: request.workspaceAuthority
            )
        }
        return await resolvePublicHTTPSTransport(
            target: target,
            context: request.failureContext,
            sessionID: request.workspaceAuthority?.sessionID
        )
    }

    private func resolveTrustedLoopbackTransport(
        target: ParsedStreamableHTTPTarget,
        context: StreamableFailureContext,
        workspaceAuthority: WorkspaceAuthority?
    ) async -> TransportResolutionOutcome {
        let isTrustedOrigin = context.server.scope == .global || workspaceAuthority?.isWorkspaceTrusted == true
        guard isTrustedOrigin else {
            return failStreamableHTTPTransport(
                context,
                message: "\(MCPSessionPoolTokens.untrustedLoopbackErrorPrefix)\(target.url.absoluteString)"
            )
        }
        do {
            _ = try await Self.validateLoopbackStreamableHTTPHost(target.host, port: target.port)
        } catch {
            return failStreamableHTTPTransport(
                context,
                message: "\(MCPSessionPoolTokens.insecureTransportErrorPrefix)\(error.localizedDescription)"
            )
        }
        return .success(
            MCPHTTPTransportFactory.makeTransport(
                endpoint: target.url,
                serverID: context.server.id,
                keychain: keychain,
                requiredEnvKeys: context.envKeys,
                proxyRouting: .directLoopback
            )
        )
    }

    private func resolvePublicHTTPSTransport(
        target: ParsedStreamableHTTPTarget,
        context: StreamableFailureContext,
        sessionID: UUID?
    ) async -> TransportResolutionOutcome {
        guard target.scheme == MCPSessionPoolTokens.httpsSchemeLower else {
            return failStreamableHTTPTransport(
                context,
                message: "\(MCPSessionPoolTokens.insecureTransportErrorPrefix)\(target.url.absoluteString)"
            )
        }
        do {
            _ = try await Self.validateStreamableHTTPHost(target.host, port: target.port)
        } catch {
            return failStreamableHTTPTransport(
                context,
                message: "\(MCPSessionPoolTokens.insecureTransportErrorPrefix)\(error.localizedDescription)"
            )
        }
        if let domainAuthorizer, await !domainAuthorizer(target.host, target.port, sessionID) {
            return failStreamableHTTPTransport(
                context,
                message: "\(MCPSessionPoolTokens.blockedDomainErrorPrefix)\(target.host)"
            )
        }
        let hasProxyProvider = sessionScopedProxyEndpointProvider != nil || egressProxyEndpointProvider != nil
        let proxyEndpoint = await resolveProxyEndpoint(for: sessionID)
        if hasProxyProvider, proxyEndpoint == nil {
            return failStreamableHTTPTransport(
                context,
                message: "\(MCPSessionPoolTokens.blockedDomainErrorPrefix)\(target.host)"
            )
        }
        return .success(
            MCPHTTPTransportFactory.makeTransport(
                endpoint: target.url,
                serverID: context.server.id,
                keychain: keychain,
                requiredEnvKeys: context.envKeys,
                proxyRouting: .egressProxy(proxyEndpoint)
            )
        )
    }

    private func resolveProxyEndpoint(for sessionID: UUID?) async -> SandboxEgressProxyEndpoint? {
        if let sessionScopedProxyEndpointProvider {
            return await sessionScopedProxyEndpointProvider(sessionID)
        }
        return await egressProxyEndpointProvider?()
    }

    private static func parseStreamableHTTPURL(_ urlString: String) -> ParsedStreamableHTTPTarget? {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == MCPSessionPoolTokens.httpsSchemeLower || scheme == MCPSessionPoolTokens.httpSchemeLower,
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        let port: UInt16
        if let rawPort = url.port {
            guard let validatedPort = UInt16(exactly: rawPort), validatedPort > 0 else {
                return nil
            }
            port = validatedPort
        } else {
            port = scheme == MCPSessionPoolTokens.httpsSchemeLower
                ? SandboxTokens.zeroSecretDefaultHTTPSPort
                : SandboxTokens.browserDefaultHTTPPort
        }
        return ParsedStreamableHTTPTarget(url: url, scheme: scheme, host: host, port: port)
    }

    private func failStreamableHTTPTransport(
        _ context: StreamableFailureContext,
        message: String
    ) -> TransportResolutionOutcome {
        let snap = MCPServerSessionSnapshot(
            serverID: context.server.id,
            serverTitle: context.server.title,
            scope: context.server.scope,
            transport: context.transportKind,
            requiredEnvKeys: context.envKeys,
            status: .error(message: message)
        )
        snapshotsByKey[context.poolKey] = snap
        return .failure(snap)
    }

    @concurrent
    private nonisolated static func validateStreamableHTTPHost(_ host: String, port: UInt16) async throws -> String {
        try PrivateIPRangeGuard.resolveAndValidateHost(host, port: port)
    }

    @concurrent
    private nonisolated static func validateLoopbackStreamableHTTPHost(
        _ host: String,
        port: UInt16
    ) async throws -> String {
        try PrivateIPRangeGuard.resolveAndValidateLoopbackOnly(host, port: port)
    }
}
