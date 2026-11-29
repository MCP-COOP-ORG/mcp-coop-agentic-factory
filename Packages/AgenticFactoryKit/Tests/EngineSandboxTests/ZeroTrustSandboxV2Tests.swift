// ABOUTME: EngineSandboxTests/ZeroTrustSandboxV2Tests.swift
// ROLE: Модульные тесты Zero-Trust Sandbox v2: Seatbelt/OCI Micro-VM, квоты, Zero-Secret Gateway, Output DLP, Browser Policy и Audit Ledger.
// BOUNDARIES: Изолированные временные директории и мок-CLI/URLProtocol без реального сетевого трафика и запуска VM.
// CONTEXT: Тестовый таргет EngineSandboxTests пакета AgenticFactoryKit.

import CommonFoundation
import Darwin
import Domain
@testable import EngineSandbox
import Foundation
import Synchronization
import Testing

@Suite("Zero-Trust Sandbox v2 Core & Security Contours")
struct ZeroTrustSandboxV2Tests {
    private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
        static let handlerBox = MutexBox<(@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?>(nil)

        override class func canInit(with request: URLRequest) -> Bool {
            true
        }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest {
            request
        }

        override func startLoading() {
            guard let handler = Self.handlerBox.read({ $0 }) else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            do {
                let (response, data) = try handler(request)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }

        override func stopLoading() {}
    }

    @Test
    func `SeatbeltSandboxRuntime enforces output truncation quota and session lifecycle`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("seatbelt-rt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let auditURL = tempRoot.appendingPathComponent("audit.jsonl")
        let auditStore = SecurityAuditLedgerStore(fileURL: auditURL)
        let runner = SandboxProcessRunner(useSeatbeltWrapper: false, auditLogger: auditStore)
        let runtime = SeatbeltSandboxRuntime(processRunner: runner)

        let health = await runtime.runtimeStatus()
        #expect(health.tier == .seatbeltProcess)
        #expect(health.isAvailable)

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: tempRoot
        )
        let quota = SandboxResourceQuota(maxOutputBytes: 65536).clamped()
        let handle = try await runtime.createSession(
            SandboxSessionCreateRequest(workspaceAuthority: authority, resourceQuota: quota)
        )
        let command = SandboxCommandSpec(
            executablePath: "/bin/sh",
            arguments: ["-c", "head -c 70000 /dev/zero | tr '\\0' 'A'"],
            workingDirectoryURL: tempRoot
        )
        let result = try await runtime.execute(
            SandboxExecRequest(sessionID: handle.sessionID, commandSpec: command, resourceQuota: quota)
        )
        #expect(result.wasOutputTruncated)
        #expect(result.stdout.count <= quota.maxOutputBytes)

        await runtime.destroySession(sessionID: handle.sessionID)
        let events = await auditStore.loadRecentEvents(limit: 10)
        #expect(events.contains { $0.kind == .quotaExceeded })
    }

    @Test
    func `ZeroSecretGatewayService injects Keychain secret upstream and blocks invalid tokens and SSRF`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("zsg-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let auditStore = SecurityAuditLedgerStore(fileURL: tempRoot.appendingPathComponent("audit.jsonl"))
        let capturedAuth = MutexBox<String?>(nil)
        let mockSession = makeMockURLSession(capturedAuth: capturedAuth)

        let binding = ZeroSecretServiceBinding(
            serviceID: "github",
            displayName: "GitHub",
            targetBaseURL: "https://example.com/api",
            allowedHost: "example.com",
            envVarOverrides: ["GITHUB_API_URL": "{GATEWAY_URL}"],
            placeholderEnvVar: "GITHUB_TOKEN",
            keychainAccount: "github.pat",
            isKeychainConfigured: true
        )
        let gateway = ZeroSecretGatewayService(
            bindings: [binding],
            secretProvider: { $0 == "github.pat" ? "ghp_REAL_KEYCHAIN_SECRET_123456" : nil },
            urlSession: mockSession,
            auditLogger: auditStore
        )

        let sessionID = UUID()
        let endpoint = try await gateway.start(sessionID: sessionID)
        let placeholder = try #require(endpoint.sandboxEnvironmentVariables(for: [binding])["GITHUB_TOKEN"])
        #expect(placeholder.hasPrefix(SandboxTokens.zeroSecretPlaceholderPrefix))
        #expect(!placeholder.contains("REAL_KEYCHAIN_SECRET"))

        let okResponse = await gateway.handleHTTPRequest(
            method: "GET",
            path: "/vault/github/user",
            headers: ["Authorization": "Bearer \(placeholder)"]
        )
        #expect(okResponse.statusCode == 200)
        #expect(capturedAuth.withLock { $0 } == "Bearer ghp_REAL_KEYCHAIN_SECRET_123456")

        let badTokenResponse = await gateway.handleHTTPRequest(
            method: "GET",
            path: "/vault/github/user",
            headers: ["Authorization": "Bearer wrong-token"]
        )
        #expect(badTokenResponse.statusCode == 403)
        await assertGatewayHostOverrideBlocked(gateway: gateway, placeholder: placeholder)
        await assertGatewaySSRFBlocked(gateway: gateway, sessionID: sessionID, existingBinding: binding)
        await gateway.stop()

        let events = await auditStore.loadRecentEvents(limit: 20)
        #expect(events.contains { $0.kind == .secretExfiltrationAttempt })
        #expect(events.contains { $0.kind == .ssrfBlocked })
    }

    private func assertGatewayHostOverrideBlocked(
        gateway: ZeroSecretGatewayService,
        placeholder: String
    ) async {
        let protocolRelative = await gateway.handleHTTPRequest(
            method: "GET",
            path: "/vault/github//evil.com/steal",
            headers: ["Authorization": "Bearer \(placeholder)"]
        )
        #expect(protocolRelative.statusCode == 403)

        let absoluteScheme = await gateway.handleHTTPRequest(
            method: "GET",
            path: "/vault/github/https://evil.com/x",
            headers: ["Authorization": "Bearer \(placeholder)"]
        )
        #expect(absoluteScheme.statusCode == 403)
    }

    private func makeMockURLSession(capturedAuth: MutexBox<String?>) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        MockURLProtocol.handlerBox.withLock { slot in
            slot = { request in
                capturedAuth.withLock { $0 = request.value(forHTTPHeaderField: "Authorization") }
                let url = request.url ?? URL(fileURLWithPath: "/")
                let response = try #require(
                    HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
                )
                return (response, Data("{\"ok\":true}".utf8))
            }
        }
        return URLSession(configuration: config)
    }

    private func assertGatewaySSRFBlocked(
        gateway: ZeroSecretGatewayService,
        sessionID: UUID,
        existingBinding: ZeroSecretServiceBinding
    ) async {
        let ssrfBinding = ZeroSecretServiceBinding(
            serviceID: "meta",
            displayName: "Metadata",
            targetBaseURL: "https://169.254.169.254/latest",
            allowedHost: "169.254.169.254",
            placeholderEnvVar: "META_TOKEN",
            keychainAccount: "meta.key",
            isKeychainConfigured: true
        )
        await gateway.updateBindings([existingBinding, ssrfBinding])
        guard let ssrfEndpoint = await gateway.currentEndpoint(for: sessionID),
              let ssrfPlaceholder = ssrfEndpoint.placeholderTokensByServiceID["meta"] else {
            Issue.record("Missing SSRF test endpoint")
            return
        }
        let ssrfResponse = await gateway.handleHTTPRequest(
            method: "GET",
            path: "/vault/meta/token",
            headers: [SandboxTokens.zeroSecretPlaceholderHeaderName: ssrfPlaceholder]
        )
        #expect(ssrfResponse.statusCode == 403)
    }

    @Test
    func `OutputDLPScrubber redacts known tokens, JWT, PEM and session secrets without leaking raw values to audit`(
    ) async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("dlp-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let auditURL = tempRoot.appendingPathComponent("audit.jsonl")
        let auditStore = SecurityAuditLedgerStore(fileURL: auditURL)
        let scrubber = OutputDLPScrubber(auditLogger: auditStore)

        let rawInput = """
        ghp=ghp_1234567890abcdef1234
        openai=sk-proj1234567890abcdef
        aws=AKIAIOSFODNN7EXAMPLE12
        jwt=eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTYifQ.signature12345
        -----BEGIN PRIVATE KEY-----
        MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQC
        -----END PRIVATE KEY-----
        custom=super-secret-session-value-99
        """
        let result = await scrubber.scrubAndAudit(
            rawInput,
            sessionSecrets: ["super-secret-session-value-99"],
            source: "unit.test"
        )
        #expect(result.didRedact)
        #expect(!result.text.contains("ghp_1234567890"))
        #expect(!result.text.contains("sk-proj1234567890"))
        #expect(!result.text.contains("AKIAIOSFODNN7EXAMPLE12"))
        #expect(!result.text.contains("eyJhbGciOiJIUzI1NiJ9"))
        #expect(!result.text.contains("MIIEvQIBADAN"))
        #expect(!result.text.contains("super-secret-session-value-99"))
        #expect(result.text.contains("[REDACTED:github-token]"))
        #expect(result.text.contains("[REDACTED:pem-private-key]"))

        let auditRaw = try String(contentsOf: auditURL, encoding: .utf8)
        #expect(!auditRaw.contains("ghp_1234567890"))
        #expect(!auditRaw.contains("super-secret-session-value-99"))
    }

    @Test
    @MainActor
    func `BrowserSplitHorizonPolicy and QuarantinedWebDownloadHandler enforce allowlist, blocklist and denyAll`(
    ) throws {
        let policy = ProjectSecurityPolicy(
            browserAllowedDomains: ["docs.swift.org", "*.github.com"],
            browserBlockedDomains: ["gist.github.com"],
            browserDownloadPolicy: .denyAll
        )
        let allowedURL = try #require(URL(string: "https://docs.swift.org/swift-book"))
        let blockedURL = try #require(URL(string: "https://gist.github.com/test"))
        let unlistedURL = try #require(URL(string: "https://evil.example.com"))
        let fileURL = try #require(URL(string: "file:///etc/passwd"))

        if case .success = BrowserSplitHorizonPolicy.validateNavigationURL(
            allowedURL,
            horizonMode: .externalWeb,
            securityPolicy: policy
        ) {} else {
            Issue.record("Expected docs.swift.org to be allowed")
        }

        if case .failure = BrowserSplitHorizonPolicy.validateNavigationURL(
            blockedURL,
            horizonMode: .externalWeb,
            securityPolicy: policy
        ) {} else {
            Issue.record("Expected gist.github.com to be blocked even with *.github.com allowlist")
        }

        if case .failure = BrowserSplitHorizonPolicy.validateNavigationURL(
            unlistedURL,
            horizonMode: .externalWeb,
            securityPolicy: policy
        ) {} else {
            Issue.record("Expected unlisted domain to be blocked when allowlist is non-empty")
        }

        if case .failure(.blockedScheme) = BrowserSplitHorizonPolicy.validateNavigationURL(
            fileURL,
            horizonMode: .externalWeb,
            securityPolicy: policy
        ) {} else {
            Issue.record("Expected file:// to be blocked")
        }

        let handler = QuarantinedWebDownloadHandler(
            sessionID: UUID(),
            downloadPolicy: .denyAll,
            auditLogger: nil,
            redirectValidator: { .success($0) },
            onArtifactQuarantined: { _ in }
        )
        let dest = handler.prepareStagingDestination(expectedContentLength: 1024, suggestedFilename: "payload.zip")
        #expect(dest == nil)
        #expect(handler.lastRecordedError != nil)
    }

    @Test
    func `SecurityAuditLedgerStore writes 0o600 JSONL and rotates when exceeding maxFileBytes`() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("audit-ledger-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let auditURL = tempRoot.appendingPathComponent("security-audit.jsonl")
        let store = SecurityAuditLedgerStore(fileURL: auditURL, maxFileBytes: 220)

        await store.record(SecurityAuditEvent(kind: .pathBoundaryBlocked, summary: "First blocked event"))
        var statBuf = Darwin.stat()
        let statResult = unsafe Darwin.lstat(auditURL.path, &statBuf)
        #expect(statResult == 0)
        #expect((statBuf.st_mode & 0o777) == 0o600)

        await store.record(SecurityAuditEvent(kind: .egressDomainBlocked, summary: "Second blocked event long enough"))
        await store.record(SecurityAuditEvent(kind: .ssrfBlocked, summary: "Third blocked event after rotation"))

        let files = try FileManager.default.contentsOfDirectory(atPath: tempRoot.path)
        #expect(files.contains("security-audit.jsonl"))
        #expect(files.contains { $0.hasPrefix(SandboxTokens.securityAuditRotatedFilePrefix) })
    }

    @Test
    func `SandboxEgressProxyService and ZeroSecretGatewayService isolate allowed domains and tokens per sessionID`(
    ) async throws {
        let proxy = SandboxEgressProxyService()
        let sessionA = UUID()
        let sessionB = UUID()

        await proxy.allowDomainForSession("api.github.com", sessionID: sessionA)
        #expect(await proxy.authorizeDomain("api.github.com", port: 443, sessionID: sessionA))
        #expect(await !(proxy.authorizeDomain("api.github.com", port: 443, sessionID: sessionB)))

        let proxyEndpointA = try await proxy.start(for: sessionA)
        let proxyEndpointB = try await proxy.start(for: sessionB)
        #expect(proxyEndpointA.authToken != proxyEndpointB.authToken)
        #expect(proxyEndpointA.port == proxyEndpointB.port)

        await proxy.clearSessionAllowedDomains(for: sessionA)
        #expect(await !(proxy.authorizeDomain("api.github.com", port: 443, sessionID: sessionA)))
        await proxy.stop()

        let binding = ZeroSecretServiceBinding(
            serviceID: "github",
            displayName: "GitHub",
            targetBaseURL: "https://example.com/api",
            allowedHost: "example.com",
            envVarOverrides: ["GITHUB_API_URL": "{GATEWAY_URL}"],
            placeholderEnvVar: "GITHUB_TOKEN",
            keychainAccount: "github.pat",
            isKeychainConfigured: true
        )
        let gateway = ZeroSecretGatewayService(
            bindings: [binding],
            secretProvider: { _ in "ghp_secret" },
            auditLogger: nil
        )
        let endpointA = try await gateway.start(sessionID: sessionA)
        let endpointB = try await gateway.start(sessionID: sessionB)
        #expect(endpointA.placeholderTokensByServiceID["github"] != endpointB.placeholderTokensByServiceID["github"])

        await gateway.evictSession(sessionA)
        #expect(await gateway.currentEndpoint(for: sessionA)?.placeholderTokensByServiceID["github"]
            != endpointA.placeholderTokensByServiceID["github"])
        #expect(await gateway.currentEndpoint(for: sessionB)?.placeholderTokensByServiceID["github"]
            == endpointB.placeholderTokensByServiceID["github"])
        await gateway.stop()
    }

    @Test
    func `ZeroSecretGatewayService blocks 3xx redirects and coalesces concurrent start calls`() async throws {
        RedirectMockURLProtocol.requestedURLs.withLock { $0.removeAll() }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RedirectMockURLProtocol.self]
        let nonRedirectingSession = ZeroSecretGatewayService.makeNonRedirectingURLSession(configuration: config)

        let binding = ZeroSecretServiceBinding(
            serviceID: "github",
            displayName: "GitHub",
            targetBaseURL: "https://example.com/api/",
            allowedHost: "example.com",
            envVarOverrides: ["GITHUB_API_URL": "{GATEWAY_URL}"],
            placeholderEnvVar: "GITHUB_TOKEN",
            keychainAccount: "github.pat",
            isKeychainConfigured: true
        )
        let gateway = ZeroSecretGatewayService(
            bindings: [binding],
            secretProvider: { _ in "ghp_REAL_KEYCHAIN_SECRET" },
            urlSession: nonRedirectingSession,
            auditLogger: nil
        )

        let sessionID = UUID()
        async let ep1 = gateway.start(sessionID: sessionID)
        async let ep2 = gateway.start(sessionID: sessionID)
        let (firstEndpoint, secondEndpoint) = try await (ep1, ep2)
        #expect(firstEndpoint.port == secondEndpoint.port)

        let placeholder = try #require(firstEndpoint.placeholderTokensByServiceID["github"])
        let response = await gateway.handleHTTPRequest(
            method: "GET",
            path: "/vault/github/user",
            headers: ["Authorization": "Bearer \(placeholder)"]
        )
        #expect(response.statusCode == RedirectMockURLProtocol.redirectStatusCode)
        #expect(RedirectMockURLProtocol.requestedURLs.read { $0 } == ["https://example.com/api/user"])
        await gateway.stop()
    }

    @Test
    func `HTTP request smuggling and bare LF or hop-by-hop headers are rejected across proxy and gateway`() throws {
        let injectedHeader = Data("GET /vault/github/user HTTP/1.1\r\nX-Pad: 1\nHost: evil.internal\r\n\r\n".utf8)
        #expect(ZeroSecretGatewayService.parseRawHTTPRequest(injectedHeader) == nil)

        let nulByteMethod = Data("GET\0 /vault/github/user HTTP/1.1\r\nHost: localhost\r\n\r\n".utf8)
        #expect(ZeroSecretGatewayService.parseRawHTTPRequest(nulByteMethod) == nil)

        let proxySmuggled = Data(
            "GET http://allowed.example/path HTTP/1.1\r\nHost: allowed.example\r\nX-Test: a\nHost: 169.254.169.254\r\n\r\n"
                .utf8
        )
        #expect(SandboxEgressProxyService.parseProxyRequest(headerBytes: proxySmuggled, bodyRemainder: Data()) == nil)

        let cleanProxy = Data(
            "GET http://allowed.example/items HTTP/1.1\r\nHost: evil.internal\r\nConnection: keep-alive\r\nProxy-Authorization: Basic dG9r\r\n\r\n"
                .utf8
        )
        let parsedProxy = try #require(
            SandboxEgressProxyService.parseProxyRequest(headerBytes: cleanProxy, bodyRemainder: Data())
        )
        let forwardedText = try #require(
            parsedProxy.forwardedHTTPHeaderData.flatMap { String(data: $0, encoding: .utf8) }
        )
        #expect(forwardedText.contains("Host: allowed.example\r\n"))
        #expect(!forwardedText.contains("evil.internal"))
        #expect(forwardedText.contains("Connection: close\r\n"))
        #expect(!forwardedText.contains("keep-alive"))

        var request = try URLRequest(url: #require(URL(string: "https://api.github.com/user")))
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        request.setValue("chunked", forHTTPHeaderField: "Transfer-Encoding")
        request.setValue("trailers", forHTTPHeaderField: "TE")
        request.setValue("Bearer real", forHTTPHeaderField: "Authorization")

        let serialized = try ZeroSecretGatewayService.serializeUpstreamHTTPRequest(
            request: request,
            targetURL: #require(request.url),
            targetHost: "api.github.com",
            targetPort: SandboxTokens.zeroSecretDefaultHTTPSPort
        )
        let wireText = try #require(String(data: serialized, encoding: .utf8))
        #expect(!wireText.lowercased().contains("transfer-encoding"))
        #expect(!wireText.lowercased().contains("\nte:"))
        #expect(wireText.contains("Content-Length: 2\r\n"))
        #expect(wireText.contains("Host: api.github.com\r\n"))
    }
}

private final class RedirectMockURLProtocol: URLProtocol, @unchecked Sendable {
    static let redirectStatusCode = 302
    static let requestedURLs = MutexBox<[String]>([])

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.requestedURLs.withLock { $0.append(request.url?.absoluteString ?? "") }
        guard let url = request.url,
              let redirectResponse = HTTPURLResponse(
                  url: url,
                  statusCode: Self.redirectStatusCode,
                  httpVersion: "HTTP/1.1",
                  headerFields: ["Location": "https://attacker.example/steal-secret"]
              ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: redirectResponse, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("redirecting".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
