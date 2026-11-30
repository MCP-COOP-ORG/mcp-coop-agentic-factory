// ABOUTME: EngineSandbox/Boundary/OutputDLPScrubber.swift
// ROLE: Линейный regex-free скраббер секретов (Output DLP) для stdout/stderr, MCP-ответов и DOM-снимков с записью в аудит.
// BOUNDARIES: nonisolated; запрещены регулярные выражения, сохранение перехваченных секретов в аудите и зависимости от UI.
// CONTEXT: Реализует OutputDLPScrubbing для фильтрации исходящих данных перед возвратом в EngineRuntime и логирует инциденты в SecurityAuditLedgerStore.

package import Domain
package import Foundation

/// Результат прохода Output DLP по текстовому или бинарному выходу.
package struct OutputDLPScrubResult: Sendable, Equatable {
    package let text: String
    package let redactedCount: Int
    package let redactedKinds: [String]

    package var didRedact: Bool {
        redactedCount > 0
    }

    package init(text: String, redactedCount: Int, redactedKinds: [String]) {
        self.text = text
        self.redactedCount = redactedCount
        self.redactedKinds = redactedKinds
    }
}

/// Узкий контракт детерминированной очистки выходов от секретов.
package protocol OutputDLPScrubbing: Sendable {
    func scrubAndAudit(
        _ text: String,
        sessionSecrets: [String],
        sessionID: UUID?,
        source: String,
        tier: SandboxTier?
    ) async -> OutputDLPScrubResult
}

/// Каталог правил префиксного сопоставления DLP без regex-DoS.
private enum DLPScannerTokens {
    struct PrefixRule: Sendable {
        let prefix: String
        let kind: String
        let minimumBodyLength: Int
    }

    static let pemBeginPrefix = "-----BEGIN "
    static let pemPrivateKeyMarker = "PRIVATE KEY-----"
    static let pemPGPPrivateKeyMarker = "PGP PRIVATE KEY BLOCK-----"
    static let pemEndPrefix = "-----END "
    static let jwtPrefix = "eyJ"
    static let urlSchemeSeparator = "://"
    static let urlCredentialsKind = "url-credentials"
    static let dotCharacter: Character = "."
    static let atCharacter: Character = "@"
    static let colonCharacter: Character = ":"

    static let prefixRules: [PrefixRule] = [
        PrefixRule(prefix: "github_pat_", kind: "github-pat", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "ghp_", kind: "github-token", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "gho_", kind: "github-oauth", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "ghu_", kind: "github-token", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "ghs_", kind: "github-token", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "ghr_", kind: "github-token", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "glpat-", kind: "gitlab-pat", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "npm_", kind: "npm-token", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "pypi-", kind: "pypi-token", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "sk-ant-", kind: "anthropic-key", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "sk-", kind: "openai-key", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "AKIA", kind: "aws-access-key", minimumBodyLength: SandboxTokens.dlpMinimumAWSBodyLength),
        PrefixRule(prefix: "ASIA", kind: "aws-sts-key", minimumBodyLength: SandboxTokens.dlpMinimumAWSBodyLength),
        PrefixRule(prefix: "AIza", kind: "google-api-key", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "xoxb-", kind: "slack-token", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "xoxp-", kind: "slack-token", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength),
        PrefixRule(prefix: "xoxa-", kind: "slack-token", minimumBodyLength: SandboxTokens.dlpMinimumTokenLength)
    ]

    static func marker(for kind: String) -> String {
        "\(SandboxTokens.dlpRedactedPrefix)\(kind)\(SandboxTokens.dlpRedactedSuffix)"
    }
}

/// Линейный детерминированный скраббер секретов для stdout/stderr, MCP-выходов и DOM-снимков.
package struct OutputDLPScrubber: OutputDLPScrubbing, Sendable {
    private let auditLogger: any SecurityAuditLogging?

    package init(auditLogger: any SecurityAuditLogging? = SecurityAuditLedgerStore.shared) {
        self.auditLogger = auditLogger
    }

    private func scrub(_ text: String, sessionSecrets: [String] = []) -> OutputDLPScrubResult {
        guard !text.isEmpty else {
            return OutputDLPScrubResult(text: text, redactedCount: 0, redactedKinds: [])
        }

        var working = text
        var totalRedactions = 0
        var detectedKinds: [String] = []

        let (afterSecrets, secretCount) = redactExactSecrets(in: working, secrets: sessionSecrets)
        if secretCount > 0 {
            working = afterSecrets
            totalRedactions += secretCount
            detectedKinds.append(SandboxTokens.dlpSessionSecretKind)
        }

        let (afterPEM, pemCount) = redactPEMBlocks(in: working)
        if pemCount > 0 {
            working = afterPEM
            totalRedactions += pemCount
            detectedKinds.append(SandboxTokens.dlpPEMPrivateKeyKind)
        }

        let (afterURLCreds, urlCredCount) = redactURLCredentials(in: working)
        if urlCredCount > 0 {
            working = afterURLCreds
            totalRedactions += urlCredCount
            detectedKinds.append(DLPScannerTokens.urlCredentialsKind)
        }

        let tokenPass = redactPrefixAndJWTTokens(in: working)
        if tokenPass.redactedCount > 0 {
            working = tokenPass.text
            totalRedactions += tokenPass.redactedCount
            detectedKinds.append(contentsOf: tokenPass.redactedKinds)
        }

        return OutputDLPScrubResult(
            text: working,
            redactedCount: totalRedactions,
            redactedKinds: Array(Set(detectedKinds)).sorted()
        )
    }

    package func scrubAndAudit(
        _ text: String,
        sessionSecrets: [String] = [],
        sessionID: UUID? = nil,
        source: String,
        tier: SandboxTier? = nil
    ) async -> OutputDLPScrubResult {
        let result = scrub(text, sessionSecrets: sessionSecrets)
        if result.didRedact, let auditLogger {
            let kindsSummary = result.redactedKinds.joined(separator: ",")
            await auditLogger.record(
                SecurityAuditEvent(
                    sessionID: sessionID,
                    kind: .dlpSecretRedacted,
                    summary: "Redacted \(result.redactedCount) secret(s) from \(source) [\(kindsSummary)].",
                    target: source,
                    tier: tier,
                    metadata: [
                        SandboxTokens.dlpMetadataCountKey: String(result.redactedCount),
                        SandboxTokens.dlpMetadataKindsKey: kindsSummary
                    ]
                )
            )
        }
        return result
    }

    // MARK: - Линейные проходы маскирования

    private func redactExactSecrets(in text: String, secrets: [String]) -> (String, Int) {
        let validSecrets = secrets
            .filter { $0.count >= SandboxTokens.dlpMinimumSecretLength }
            .sorted { $0.count > $1.count }
        guard !validSecrets.isEmpty else { return (text, 0) }

        var output = text
        var count = 0
        let marker = DLPScannerTokens.marker(for: SandboxTokens.dlpSessionSecretKind)

        for secret in validSecrets {
            var searchStart = output.startIndex
            while let range = output.range(of: secret, range: searchStart ..< output.endIndex) {
                output.replaceSubrange(range, with: marker)
                count += 1
                searchStart = output.index(
                    range.lowerBound,
                    offsetBy: marker.count,
                    limitedBy: output.endIndex
                ) ?? output.endIndex
            }
        }
        return (output, count)
    }

    private func redactPEMBlocks(in text: String) -> (String, Int) {
        var output = ""
        output.reserveCapacity(text.count)
        var cursor = text.startIndex
        var count = 0
        let marker = DLPScannerTokens.marker(for: SandboxTokens.dlpPEMPrivateKeyKind)

        while let beginRange = text.range(of: DLPScannerTokens.pemBeginPrefix, range: cursor ..< text.endIndex) {
            let headerEnd = text[beginRange.upperBound...].firstIndex(of: "\n") ?? text.endIndex
            let headerLine = text[beginRange.lowerBound ..< headerEnd]
            let matchedMarker: String? = if headerLine.contains(DLPScannerTokens.pemPGPPrivateKeyMarker) {
                DLPScannerTokens.pemPGPPrivateKeyMarker
            } else if headerLine.contains(DLPScannerTokens.pemPrivateKeyMarker) {
                DLPScannerTokens.pemPrivateKeyMarker
            } else {
                nil
            }
            guard let pemMarker = matchedMarker else {
                output.append(contentsOf: text[cursor ..< beginRange.upperBound])
                cursor = beginRange.upperBound
                continue
            }

            output.append(contentsOf: text[cursor ..< beginRange.lowerBound])
            output.append(marker)
            count += 1

            if headerEnd < text.endIndex,
               let endRange = text.range(of: DLPScannerTokens.pemEndPrefix, range: headerEnd ..< text.endIndex),
               let markerLineEnd = text.range(of: pemMarker, range: endRange.upperBound ..< text.endIndex) {
                cursor = markerLineEnd.upperBound
            } else {
                cursor = text.endIndex
                break
            }
        }

        output.append(contentsOf: text[cursor ..< text.endIndex])
        return (output, count)
    }

    private func redactURLCredentials(in text: String) -> (String, Int) {
        var output = ""
        output.reserveCapacity(text.count)
        var cursor = text.startIndex
        var count = 0
        let marker = DLPScannerTokens.marker(for: DLPScannerTokens.urlCredentialsKind)

        while let schemeRange = text.range(of: DLPScannerTokens.urlSchemeSeparator, range: cursor ..< text.endIndex) {
            let authorityStart = schemeRange.upperBound
            guard let atIndex = findAuthorityCredentialsEnd(from: authorityStart, in: text) else {
                output.append(contentsOf: text[cursor ..< authorityStart])
                cursor = authorityStart
                continue
            }
            output.append(contentsOf: text[cursor ..< authorityStart])
            output.append(marker)
            count += 1
            cursor = atIndex
        }

        output.append(contentsOf: text[cursor ..< text.endIndex])
        return (output, count)
    }

    private func findAuthorityCredentialsEnd(from start: String.Index, in text: String) -> String.Index? {
        var idx = start
        var colonIndex: String.Index?
        while idx < text.endIndex {
            let ch = text[idx]
            if ch == DLPScannerTokens.atCharacter {
                guard let colon = colonIndex,
                      colon > start,
                      text.index(after: colon) < idx else {
                    return nil
                }
                return idx
            }
            if ch == DLPScannerTokens.colonCharacter, colonIndex == nil {
                colonIndex = idx
            }
            if ch.isWhitespace || ch == "/" || ch == "?" || ch == "#" || ch == "\"" || ch == "'" || ch == ">" {
                return nil
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    private func redactPrefixAndJWTTokens(in text: String) -> OutputDLPScrubResult {
        var output = ""
        output.reserveCapacity(text.count)
        var cursor = text.startIndex
        var count = 0
        var kinds: [String] = []

        while cursor < text.endIndex {
            if let match = matchTokenAt(cursor, in: text) {
                output.append(DLPScannerTokens.marker(for: match.kind))
                count += 1
                kinds.append(match.kind)
                cursor = match.endIndex
            } else {
                output.append(text[cursor])
                cursor = text.index(after: cursor)
            }
        }
        return OutputDLPScrubResult(text: output, redactedCount: count, redactedKinds: kinds)
    }

    private func matchTokenAt(
        _ index: String.Index,
        in text: String
    ) -> (kind: String, endIndex: String.Index)? {
        switch text[index] {
        case "g", "n", "p", "s", "A", "x", "e":
            break
        default:
            return nil
        }

        let slice = text[index...]
        for rule in DLPScannerTokens.prefixRules where slice.hasPrefix(rule.prefix) {
            let bodyStart = text.index(index, offsetBy: rule.prefix.count)
            let tokenEnd = scanTokenEnd(from: bodyStart, in: text, allowDots: false)
            if text.distance(from: bodyStart, to: tokenEnd) >= rule.minimumBodyLength {
                return (rule.kind, tokenEnd)
            }
        }

        if slice.hasPrefix(DLPScannerTokens.jwtPrefix) {
            let tokenEnd = scanTokenEnd(from: index, in: text, allowDots: true)
            let candidate = text[index ..< tokenEnd]
            if isValidJWTStructure(candidate) {
                return (SandboxTokens.dlpJWTKind, tokenEnd)
            }
        }

        return nil
    }

    private func scanTokenEnd(
        from start: String.Index,
        in text: String,
        allowDots: Bool
    ) -> String.Index {
        var idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            let isTokenChar = ch
                .isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "-" || (allowDots && ch == "."))
            guard isTokenChar else { break }
            idx = text.index(after: idx)
        }
        return idx
    }

    private func isValidJWTStructure(_ candidate: Substring) -> Bool {
        let parts = candidate.split(separator: DLPScannerTokens.dotCharacter, omittingEmptySubsequences: false)
        guard parts.count == SandboxTokens.dlpMinimumJWTSegments else { return false }
        return parts.allSatisfy { $0.count >= SandboxTokens.dlpMinimumJWTBodyLength }
    }
}
