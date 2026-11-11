//
//  SandboxEgressProxyServiceTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты анти-SSRF фильтра PrivateIPRangeGuard, живого loopback-прокси SandboxEgressProxyService (407/403/200 CONNECT) и инжекции прокси-туннеля в SeatbeltProfileBuilder и CleanEnvironmentBuilder (con-runtime-local-permissions AC-5, AC-6, AC-7)
//

import Dispatch
import Foundation
import Network
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SandboxEgressProxyService & PrivateIPRangeGuard SDD Tests (AC-5, AC-6, AC-7)")
struct SandboxEgressProxyServiceTests {
    @Test("AC-6: PrivateIPRangeGuard blocks loopback, RFC1918, CGNAT, link-local metadata, IPv6 private/mapped ranges, and permits explicit allowedLoopbackPorts and public IPs")
    func validatesPrivateLoopbackAndPublicIPRanges() throws {
        let blockedIPs = [
            "127.0.0.1",
            "0.0.0.0",
            "10.0.0.1",
            "172.16.5.4",
            "192.168.1.1",
            "100.64.0.1",
            "169.254.169.254",
            "::1",
            "::",
            "fc00::1",
            "fe80::1",
            "ff02::1",
            "::ffff:127.0.0.1",
            "::ffff:169.254.169.254"
        ]

        for ip in blockedIPs {
            #expect(
                !PrivateIPRangeGuard.isAddressAllowed(ip, port: 443),
                "Expected '\(ip)' to be blocked when allowedLoopbackPorts is empty"
            )
        }

        // Разрешение loopback строго для порта из allowedLoopbackPorts (задел Local Dev Preview)
        #expect(PrivateIPRangeGuard.isAddressAllowed("127.0.0.1", port: 3000, allowedLoopbackPorts: [3000]))
        #expect(PrivateIPRangeGuard.isAddressAllowed("::1", port: 3000, allowedLoopbackPorts: [3000]))
        #expect(PrivateIPRangeGuard.isAddressAllowed("::ffff:127.0.0.1", port: 3000, allowedLoopbackPorts: [3000]))
        #expect(!PrivateIPRangeGuard.isAddressAllowed("127.0.0.1", port: 8080, allowedLoopbackPorts: [3000]))
        #expect(!PrivateIPRangeGuard.isAddressAllowed("127.0.0.2", port: 3000, allowedLoopbackPorts: [3000]))

        // Публичные IPv4/IPv6 адреса проходят проверку
        #expect(PrivateIPRangeGuard.isAddressAllowed("93.184.216.34", port: 443))
        #expect(PrivateIPRangeGuard.isAddressAllowed("2606:2800:220:1:248:1893:25c8:1946", port: 443))

        let resolvedPublic = try PrivateIPRangeGuard.resolveAndValidateHost("93.184.216.34", port: 443)
        #expect(resolvedPublic == "93.184.216.34")
    }

    @Test("AC-5, AC-6 & AC-7: SandboxEgressProxyService enforces 407 Proxy-Authorization, 403 domain/SSRF policy, and relays 200 CONNECT tunnel traffic to an authorized loopback target")
    func enforcesProxyAuthDomainPolicyAndRelaysConnectTunnel() async throws {
        let proxy = SandboxEgressProxyService(
            domainAuthorizationHandler: { @Sendable domain, _ in
                domain == "allowed.example.test"
            }
        )
        let endpoint = try await proxy.start()
        defer {
            Task { await proxy.stop() }
        }

        #expect(endpoint.host == "127.0.0.1")
        #expect(endpoint.port > 0)
        #expect(!endpoint.authToken.isEmpty)

        // 1. Запрос без Proxy-Authorization -> 407 Proxy Authentication Required
        let noAuthResponse = try await LoopbackTCPTestHarness.sendRawRequest(
            "CONNECT example.com:443 HTTP/1.1\r\nHost: example.com:443\r\n\r\n",
            toPort: endpoint.port
        )
        #expect(noAuthResponse.contains("407 Proxy Authentication Required"))

        // 2. Запрос с неверным токеном -> 407 Proxy Authentication Required
        let wrongBasic = Data("coop:wrong-token".utf8).base64EncodedString()
        let badAuthResponse = try await LoopbackTCPTestHarness.sendRawRequest(
            "CONNECT example.com:443 HTTP/1.1\r\nHost: example.com:443\r\nProxy-Authorization: Basic \(wrongBasic)\r\n\r\n",
            toPort: endpoint.port
        )
        #expect(badAuthResponse.contains("407 Proxy Authentication Required"))

        let validBasic = Data("\(endpoint.authUsername):\(endpoint.authToken)".utf8).base64EncodedString()

        // 3. Отказ делегата авторизации домена -> 403 Forbidden
        let deniedDomainResponse = try await LoopbackTCPTestHarness.sendRawRequest(
            "CONNECT denied.example.com:443 HTTP/1.1\r\nHost: denied.example.com:443\r\nProxy-Authorization: Basic \(validBasic)\r\n\r\n",
            toPort: endpoint.port
        )
        #expect(deniedDomainResponse.contains("403 Forbidden"))

        // 4. Попытка CONNECT к приватному адресу 127.0.0.1:8080 без белого списка порта -> 403 Forbidden (даже если домен разрешён в сессии)
        await proxy.allowDomainForSession("127.0.0.1")
        let blockedLoopbackResponse = try await LoopbackTCPTestHarness.sendRawRequest(
            "CONNECT 127.0.0.1:8080 HTTP/1.1\r\nHost: 127.0.0.1:8080\r\nProxy-Authorization: Basic \(validBasic)\r\n\r\n",
            toPort: endpoint.port
        )
        #expect(blockedLoopbackResponse.contains("403 Forbidden"))

        // 5. Успешный CONNECT и двунаправленный проброс байт к локальному тестовому серверу при разрешённом loopback-порте
        let echoServer = try await LoopbackTCPTestHarness.startSingleShotEchoServer()
        defer { echoServer.cancel() }

        await proxy.updateAllowedLoopbackPorts([echoServer.port])
        let echoedTunnelOutput = try await LoopbackTCPTestHarness.openConnectTunnelAndExchange(
            proxyPort: endpoint.port,
            targetHostPort: "127.0.0.1:\(echoServer.port)",
            basicCredentials: validBasic,
            payload: "PING_THROUGH_PROXY\n"
        )
        #expect(echoedTunnelOutput.statusHeader.contains("200 Connection Established"))
        #expect(echoedTunnelOutput.echoedPayload == "ECHO:PING_THROUGH_PROXY\n")

        await proxy.stop()
    }

    @Test("AC-7: SeatbeltProfileBuilder restricts outbound traffic to localhost:<proxyPort> and CleanEnvironmentBuilder injects HTTP_PROXY/HTTPS_PROXY/ALL_PROXY with empty NO_PROXY")
    func configuresSeatbeltLocalhostProxyRuleAndCleanEnvironmentVariables() {
        let workspaceURL = URL(fileURLWithPath: "/Users/developer/Workspaces/ProxyRepo", isDirectory: true)
        let tempURL = URL(fileURLWithPath: "/tmp/mcp-coop-proxy-test", isDirectory: true)
        let homeURL = URL(fileURLWithPath: "/Users/developer", isDirectory: true)
        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let endpoint = SandboxEgressProxyEndpoint(port: 54_321, authToken: "secret-session-token")

        let sbplBuilder = SeatbeltProfileBuilder()
        for policy in [
            SandboxExecutionPolicyKind.standardCommand,
            SandboxExecutionPolicyKind.mcpStdioServer(allowedOutboundHostnames: ["api.github.com"])
        ] {
            let profile = sbplBuilder.buildProfile(
                for: authority,
                sessionTempDirectoryURL: tempURL,
                policy: policy,
                homeDirectoryURL: homeURL,
                egressProxyEndpoint: endpoint
            )
            #expect(profile.contains("(allow network-outbound (remote ip \"localhost:54321\"))"))
            #expect(!profile.contains("(allow network-outbound)\n"))
            #expect(!profile.contains("(deny network*)"))
        }

        let envBuilder = CleanEnvironmentBuilder(userHomeDirectoryURL: homeURL)
        let env = envBuilder.buildEnvironment(
            for: authority,
            sessionTempDirectoryURL: tempURL,
            egressProxyEndpoint: endpoint
        )

        let expectedProxyURL = "http://coop:secret-session-token@127.0.0.1:54321"
        #expect(env["HTTP_PROXY"] == expectedProxyURL)
        #expect(env["HTTPS_PROXY"] == expectedProxyURL)
        #expect(env["ALL_PROXY"] == expectedProxyURL)
        #expect(env["http_proxy"] == expectedProxyURL)
        #expect(env["https_proxy"] == expectedProxyURL)
        #expect(env["all_proxy"] == expectedProxyURL)
        #expect(env["NO_PROXY"] == "")
        #expect(env["no_proxy"] == "")
    }
}

// MARK: - Изолированный loopback TCP тестовый стенд на Network.framework

nonisolated private enum LoopbackTCPTestHarness {
    struct EchoServerHandle: Sendable {
        let port: UInt16
        let cancel: @Sendable () -> Void
    }

    private static let ioQueue = DispatchQueue(label: "com.mcp-coop.tests.egress-proxy-harness")

    static func startSingleShotEchoServer() async throws -> EchoServerHandle {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: params)
        listener.newConnectionHandler = { connection in
            connection.start(queue: ioQueue)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, _, _ in
                let incoming = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                let reply = Data("ECHO:\(incoming)".utf8)
                connection.send(content: reply, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
                    connection.cancel()
                })
            }
        }
        let assignedPort: UInt16 = try await withCheckedThrowingContinuation { continuation in
            let box = Mutex<CheckedContinuation<UInt16, any Error>?>(continuation)
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let port: UInt16 = listener.port?.rawValue ?? 0
                    box.withLock { defer { $0 = nil }; return $0 }?.resume(returning: port)
                case let .failed(error):
                    box.withLock { defer { $0 = nil }; return $0 }?.resume(throwing: error)
                default:
                    break
                }
            }
            listener.start(queue: ioQueue)
        }
        return EchoServerHandle(port: assignedPort, cancel: { listener.cancel() })
    }

    static func sendRawRequest(_ rawHTTP: String, toPort port: UInt16) async throws -> String {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return "" }
        let connection = NWConnection(host: "127.0.0.1", port: nwPort, using: .tcp)
        defer { connection.cancel() }
        try await waitReady(connection)
        try await send(Data(rawHTTP.utf8), on: connection)
        let data = try await receiveOnce(on: connection)
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func openConnectTunnelAndExchange(
        proxyPort: UInt16,
        targetHostPort: String,
        basicCredentials: String,
        payload: String
    ) async throws -> (statusHeader: String, echoedPayload: String) {
        let nwPort = try #require(NWEndpoint.Port(rawValue: proxyPort))
        let connection = NWConnection(host: "127.0.0.1", port: nwPort, using: .tcp)
        defer { connection.cancel() }
        try await waitReady(connection)

        let connectReq = "CONNECT \(targetHostPort) HTTP/1.1\r\nHost: \(targetHostPort)\r\nProxy-Authorization: Basic \(basicCredentials)\r\n\r\n"
        try await send(Data(connectReq.utf8), on: connection)
        let statusData = try await receiveOnce(on: connection)
        let statusHeader = String(data: statusData, encoding: .utf8) ?? ""

        try await send(Data(payload.utf8), on: connection)
        let echoedData = try await receiveOnce(on: connection)
        let echoedPayload = String(data: echoedData, encoding: .utf8) ?? ""
        return (statusHeader, echoedPayload)
    }

    private static func waitReady(_ connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let box = Mutex<CheckedContinuation<Void, any Error>?>(continuation)
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    box.withLock { defer { $0 = nil }; return $0 }?.resume()
                case let .failed(error):
                    box.withLock { defer { $0 = nil }; return $0 }?.resume(throwing: error)
                default:
                    break
                }
            }
            connection.start(queue: ioQueue)
        }
    }

    private static func send(_ data: Data, on connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }

    private static func receiveOnce(on connection: NWConnection) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: data ?? Data()) }
            }
        }
    }
}
