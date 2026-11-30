// ABOUTME: EngineSandbox/NetworkGuard/ZeroSecretGatewayService+HTTPCodec.swift
// ROLE: Строгий HTTP/1.1-кодек, RedirectBlockingDelegate и санитайзер заголовков для защиты от HTTP Request Smuggling.
// BOUNDARIES: nonisolated; без хранения состояния актора и сетевых сокетов; отклоняет bare CR/LF/NUL и hop-by-hop заголовки.
// CONTEXT: Предоставляет SandboxHTTPWireSanitizer и валидацию HTTP-заголовков для ZeroSecretGatewayService и SandboxEgressProxyService.

import Domain
import Foundation

/// Строгий валидатор строк HTTP/1.1 и заголовков против Request Smuggling и CRLF/NUL-инъекций.
enum SandboxHTTPWireSanitizer: Sendable {
    private static let allowedTokenPunctuation: Set<Character> = Set("!#$%&'*+-.^_`|~")
    private static let hopByHopHeadersLower: Set<String> = [
        "connection",
        "proxy-connection",
        "keep-alive",
        "te",
        "trailer",
        "transfer-encoding",
        "upgrade"
    ]

    static func containsDisallowedLineBytes(_ text: String) -> Bool {
        text.contains("\r") || text.contains("\n") || text.contains("\0")
    }

    static func isValidHTTPMethodToken(_ token: String) -> Bool {
        guard !token.isEmpty else { return false }
        return token.allSatisfy { char in
            guard char.isASCII else { return false }
            return char.isLetter || char.isNumber || allowedTokenPunctuation.contains(char)
        }
    }

    static func isValidRequestTarget(_ target: String) -> Bool {
        guard !target.isEmpty, !containsDisallowedLineBytes(target) else { return false }
        return target.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && !CharacterSet.controlCharacters.contains(scalar) && !CharacterSet.whitespaces
                .contains(scalar)
        }
    }

    static func isValidHTTPVersion(_ version: String) -> Bool {
        guard version.hasPrefix("HTTP/") else { return false }
        return isValidRequestTarget(version)
    }

    static func isCleanHeaderLine(name: String, value: String) -> Bool {
        guard isValidHTTPMethodToken(name), !containsDisallowedLineBytes(value) else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            if scalar == "\t" {
                return true
            }
            return !CharacterSet.controlCharacters.contains(scalar)
        }
    }

    static func isHopByHopOrManagedHeader(_ lowercasedName: String) -> Bool {
        hopByHopHeadersLower.contains(lowercasedName)
            || lowercasedName == "host"
            || lowercasedName == "content-length"
            || lowercasedName == "accept-encoding"
    }
}

extension ZeroSecretGatewayService {
    static func parseRawHTTPRequest(_ data: Data) -> ParsedHTTPRequest? {
        guard let rawText = String(data: data, encoding: .utf8),
              let separatorRange = rawText.range(of: Wire.headerBodySeparator) else {
            return nil
        }
        let headerSection = String(rawText[..<separatorRange.lowerBound])
        let bodyText = String(rawText[separatorRange.upperBound...])
        let lines = headerSection.components(separatedBy: Wire.lineSeparator)
        guard let requestLine = lines.first,
              !SandboxHTTPWireSanitizer.containsDisallowedLineBytes(requestLine) else {
            return nil
        }
        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: false)
        let isFullRequestLine = parts.count == SandboxTokens.zeroSecretRequestLineFullPartsCount
            && SandboxHTTPWireSanitizer.isValidHTTPVersion(String(parts[2]))
        guard parts.count == 2 || isFullRequestLine else {
            return nil
        }
        let method = String(parts[0])
        let path = String(parts[1])
        guard SandboxHTTPWireSanitizer.isValidHTTPMethodToken(method),
              SandboxHTTPWireSanitizer.isValidRequestTarget(path) else {
            return nil
        }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard !SandboxHTTPWireSanitizer.containsDisallowedLineBytes(line),
                  let colonIndex = line.firstIndex(of: ":") else {
                return nil
            }
            let key = line[..<colonIndex].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: colonIndex)...].trimmingCharacters(in: .whitespaces)
            guard SandboxHTTPWireSanitizer.isCleanHeaderLine(name: key, value: value) else {
                return nil
            }
            headers[key] = value
        }
        return ParsedHTTPRequest(
            method: method,
            path: path,
            headers: headers,
            body: Data(bodyText.utf8)
        )
    }

    static func serializeUpstreamHTTPRequest(
        request: URLRequest,
        targetURL: URL,
        targetHost: String,
        targetPort: UInt16
    ) throws -> Data {
        let method = request.httpMethod ?? "GET"
        let components = URLComponents(url: targetURL, resolvingAgainstBaseURL: false)
        let rawPath = components?.percentEncodedPath ?? ""
        let normalizedPath = rawPath.isEmpty ? "/" : rawPath
        let querySuffix = components?.percentEncodedQuery.map { "?\($0)" } ?? ""
        let requestTarget = "\(normalizedPath)\(querySuffix)"
        guard SandboxHTTPWireSanitizer.isValidHTTPMethodToken(method),
              SandboxHTTPWireSanitizer.isValidRequestTarget(requestTarget) else {
            throw URLError(.badURL)
        }

        let formattedHost = targetHost.contains(":") ? "[\(targetHost)]" : targetHost
        let hostValue = targetPort == SandboxTokens.zeroSecretDefaultHTTPSPort
            ? formattedHost
            : "\(formattedHost):\(targetPort)"

        var lines = [
            "\(method) \(requestTarget) HTTP/1.1",
            "Host: \(hostValue)",
            Wire.connectionCloseHeader,
            "Accept-Encoding: identity"
        ]
        for (key, value) in (request.allHTTPHeaderFields ?? [:]).sorted(by: { $0.key < $1.key }) {
            let lowerKey = key.lowercased()
            guard !SandboxHTTPWireSanitizer.isHopByHopOrManagedHeader(lowerKey),
                  SandboxHTTPWireSanitizer.isCleanHeaderLine(name: key, value: value) else {
                continue
            }
            lines.append("\(key): \(value)")
        }
        let body = request.httpBody ?? Data()
        if !body.isEmpty {
            lines.append("\(Wire.contentLengthHeader): \(body.count)")
        }
        var data = Data("\(lines.joined(separator: Wire.lineSeparator))\(Wire.headerBodySeparator)".utf8)
        data.append(body)
        return data
    }

    static func parseUpstreamHTTPResponse(_ data: Data) -> ZeroSecretHTTPResponse {
        let separator = Data(Wire.headerBodySeparator.utf8)
        guard let range = data.range(of: separator) else {
            return ZeroSecretHTTPResponse(
                statusCode: SandboxTokens.zeroSecretHTTPStatusBadGateway,
                body: Data("Malformed upstream HTTP response".utf8)
            )
        }
        let headerData = data.subdata(in: 0 ..< range.lowerBound)
        let rawBody = data.subdata(in: range.upperBound ..< data.count)
        let headerText = String(data: headerData, encoding: .utf8) ?? ""
        let lines = headerText.components(separatedBy: Wire.lineSeparator)
        let statusParts = (lines.first ?? "").split(separator: " ")
        let statusCode = statusParts.count >= 2
            ? (Int(statusParts[1]) ?? SandboxTokens.zeroSecretHTTPStatusOK)
            : SandboxTokens.zeroSecretHTTPStatusOK

        var headers: [String: String] = [:]
        var isChunked = false
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespacesAndNewlines)
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
            let lowerKey = key.lowercased()
            if lowerKey == "transfer-encoding", value.lowercased().contains("chunked") {
                isChunked = true
            }
            if lowerKey == Wire.contentTypeHeader.lowercased() {
                headers[Wire.contentTypeHeader] = value
            }
        }
        let decodedBody = isChunked ? decodeChunkedBody(rawBody) : rawBody
        return ZeroSecretHTTPResponse(statusCode: statusCode, headers: headers, body: decodedBody)
    }

    private static func decodeChunkedBody(_ data: Data) -> Data {
        var result = Data()
        var index = data.startIndex
        let crlf = Data(Wire.lineSeparator.utf8)
        while index < data.endIndex {
            guard let sizeLineEnd = data.range(of: crlf, in: index ..< data.endIndex),
                  let sizeText = String(data: data[index ..< sizeLineEnd.lowerBound], encoding: .utf8) else {
                break
            }
            let hexPart = sizeText.split(separator: ";", maxSplits: 1).first?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let chunkSize = Int(hexPart, radix: SandboxTokens.zeroSecretHexRadix), chunkSize > 0 else {
                break
            }
            let chunkStart = sizeLineEnd.upperBound
            let chunkEnd = min(chunkStart + chunkSize, data.endIndex)
            result.append(data[chunkStart ..< chunkEnd])
            if let nextCRLF = data.range(of: crlf, in: chunkEnd ..< data.endIndex) {
                index = nextCRLF.upperBound
            } else {
                break
            }
        }
        return result
    }
}

final class RedirectBlockingDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _: URLSession,
        task _: URLSessionTask,
        willPerformHTTPRedirection _: HTTPURLResponse,
        newRequest _: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
