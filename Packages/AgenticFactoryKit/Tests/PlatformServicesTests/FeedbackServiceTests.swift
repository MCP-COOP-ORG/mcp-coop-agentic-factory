// ABOUTME: PlatformServicesTests/FeedbackServiceTests.swift
// ROLE: Модульные тесты валидации FeedbackDraft, хранения контакта и сетевого протокола FeedbackService.
// BOUNDARIES: Hostless Swift Testing с изолированным mock URLProtocol без реальных сетевых вызовов.
// CONTEXT: Гарантирует корректность сериализации payload, вложения скриншотов и маппинга HTTP-ошибок.

import Domain
import Foundation
import PlatformServices
import Synchronization
import Testing

private final class MockFeedbackURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    private static let handlerLock = Mutex<Handler?>(nil)

    static func install(_ handler: @escaping Handler) {
        handlerLock.withLock { $0 = handler }
    }

    static func reset() {
        handlerLock.withLock { $0 = nil }
    }

    private static let streamBufferCapacity = 4096

    static func readBody(from request: URLRequest) -> Data? {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var collected = Data()
        var buffer = [UInt8](repeating: 0, count: streamBufferCapacity)
        while stream.hasBytesAvailable {
            let readCount = unsafe stream.read(&buffer, maxLength: buffer.count)
            guard readCount > 0 else { break }
            collected.append(contentsOf: buffer.prefix(readCount))
        }
        return collected
    }

    override class func canInit(with _: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let currentHandler = Self.handlerLock.withLock { $0 }
        guard let currentHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try currentHandler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private struct CapturedWireBody: Decodable {
    struct Screenshot: Decodable {
        let filename: String
        let mimeType: String
        let base64Data: String
    }

    let category: String
    let message: String
    let contact: String
    let diagnostics: FeedbackDiagnostics?
    let screenshot: Screenshot?
}

@Suite("FeedbackService", .serialized)
struct FeedbackServiceTests {
    private func makeEndpointURL() throws -> URL {
        try #require(URL(string: "https://feedback.example.test/api/feedback"))
    }

    private func makeHTTPResponse(url: URL, statusCode: Int) throws -> HTTPURLResponse {
        try #require(
            HTTPURLResponse(
                url: url,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: nil
            )
        )
    }

    private func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockFeedbackURLProtocol.self]
        return URLSession(configuration: config)
    }

    private func makeSampleDiagnostics() -> FeedbackDiagnostics {
        FeedbackDiagnostics(
            appVersion: "0.9.1-beta",
            buildNumber: "240",
            osVersion: "macOS 26.0.0",
            architecture: "arm64",
            locale: "ru",
            theme: "dark"
        )
    }

    @Test
    func `Валидация черновика отклоняет пустой текст, превышение длины и скриншот > 3 МБ`() {
        let emptyDraft = FeedbackDraft(category: .bug, message: "   \n  ")
        #expect(throws: FeedbackSubmissionError.emptyMessage) {
            try emptyDraft.validate()
        }

        let longMessage = String(repeating: "a", count: FeedbackLimits.maxMessageLength + 1)
        let longDraft = FeedbackDraft(category: .feature, message: longMessage)
        #expect(throws: FeedbackSubmissionError.messageTooLong) {
            try longDraft.validate()
        }

        let oversizedShot = FeedbackScreenshot(
            filename: "huge.png",
            mimeType: "image/png",
            data: Data(repeating: 0xFF, count: FeedbackLimits.maxScreenshotBytes + 1)
        )
        let oversizedDraft = FeedbackDraft(category: .ux, message: "Too big", screenshot: oversizedShot)
        #expect(throws: FeedbackSubmissionError.screenshotTooLarge) {
            try oversizedDraft.validate()
        }
    }

    @Test
    func `Успешная отправка сериализует категорию, диагностику, скриншот и X-App-Client`() async throws {
        defer { MockFeedbackURLProtocol.reset() }
        let capturedHeader = Mutex<String?>(nil)
        let capturedBody = Mutex<Data?>(nil)

        let endpoint = try makeEndpointURL()
        let okResponse = try makeHTTPResponse(url: endpoint, statusCode: 200)

        MockFeedbackURLProtocol.install { request in
            capturedHeader.withLock { $0 = request.value(forHTTPHeaderField: "X-App-Client") }
            capturedBody.withLock { $0 = MockFeedbackURLProtocol.readBody(from: request) }
            return (okResponse, Data("{\"ok\":true}".utf8))
        }

        let service = FeedbackService(endpointURL: endpoint, session: makeSession())
        let imageBytes = Data([0x89, 0x50, 0x4E, 0x47])
        let draft = FeedbackDraft(
            category: .bug,
            message: "  Test crash report  ",
            contact: " user@example.com ",
            includeDiagnostics: true,
            diagnostics: makeSampleDiagnostics(),
            screenshot: FeedbackScreenshot(filename: "shot.png", mimeType: "image/png", data: imageBytes)
        )

        try await service.submit(draft)

        #expect(capturedHeader.withLock { $0 } == "mcp-coop-macos")
        let rawData = try #require(capturedBody.withLock { $0 })
        let decoded = try JSONDecoder().decode(CapturedWireBody.self, from: rawData)
        #expect(decoded.category == "bug")
        #expect(decoded.message == "Test crash report")
        #expect(decoded.contact == "user@example.com")
        #expect(decoded.diagnostics?.appVersion == "0.9.1-beta")
        #expect(decoded.screenshot?.filename == "shot.png")
        #expect(decoded.screenshot?.base64Data == imageBytes.base64EncodedString())
    }

    @Test
    func `HTTP 429 и 502 маппятся в .rateLimited и .serverRejected`() async throws {
        defer { MockFeedbackURLProtocol.reset() }
        let endpoint = try makeEndpointURL()
        let service = FeedbackService(endpointURL: endpoint, session: makeSession())
        let draft = FeedbackDraft(category: .ux, message: "Rate limit check", includeDiagnostics: false)

        let rateLimitResponse = try makeHTTPResponse(url: endpoint, statusCode: 429)
        MockFeedbackURLProtocol.install { _ in
            (rateLimitResponse, Data())
        }
        await #expect(throws: FeedbackSubmissionError.rateLimited) {
            try await service.submit(draft)
        }

        let badGatewayResponse = try makeHTTPResponse(url: endpoint, statusCode: 502)
        MockFeedbackURLProtocol.install { _ in
            (badGatewayResponse, Data())
        }
        await #expect(throws: FeedbackSubmissionError.serverRejected(statusCode: 502)) {
            try await service.submit(draft)
        }
    }

    @Test
    func `collectDiagnostics заполняет локаль, тему и архитектуру`() throws {
        let service = try FeedbackService(endpointURL: makeEndpointURL(), session: makeSession())
        let diag = service.collectDiagnostics(localeCode: "ru", themeLabel: "dark")
        #expect(diag.locale == "ru")
        #expect(diag.theme == "dark")
        #expect(diag.osVersion.hasPrefix("macOS "))
        #expect(!diag.architecture.isEmpty)
    }

    @Test
    func `saveContact и loadSavedContact сохраняют и очищают контакт в изолированном UserDefaults`() throws {
        let suiteName = "org.mcp-coop.tests.feedback.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = try FeedbackService(
            endpointURL: makeEndpointURL(),
            session: makeSession(),
            userDefaults: defaults
        )
        #expect(service.loadSavedContact().isEmpty)

        service.saveContact("  dev@mcpcoop.org  ")
        #expect(service.loadSavedContact() == "dev@mcpcoop.org")

        service.saveContact("   ")
        #expect(service.loadSavedContact().isEmpty)
    }
}
