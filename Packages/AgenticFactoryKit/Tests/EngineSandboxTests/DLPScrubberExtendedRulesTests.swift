// ABOUTME: EngineSandboxTests/DLPScrubberExtendedRulesTests.swift
// ROLE: Модульные тесты расширенных правил OutputDLPScrubber (усечённый PEM, PGP, провайдерские токены, URL credentials).
// BOUNDARIES: Проверяет исключительно детерминированное редактирование строк в OutputDLPScrubber без сетевого I/O.
// CONTEXT: Тестовый сьют EngineSandboxTests пакета AgenticFactoryKit.

import Domain
import EngineSandbox
import Foundation
import Testing

@Suite("OutputDLPScrubber Extended Rules")
struct DLPScrubberExtendedRulesTests {
    @Test
    func `OutputDLPScrubber redacts truncated PEM, PGP block, extended provider tokens, and URL credentials`() async {
        let scrubber = OutputDLPScrubber(auditLogger: nil)
        let payload = """
        google=AIzaSyDummyGoogleKey1234567890abcdef
        sts=ASIAIOSFODNN7EXAMPLE12
        ghu=ghu_1234567890abcdef1234
        ghs=ghs_1234567890abcdef1234
        ghr=ghr_1234567890abcdef1234
        slack1=xoxp-1234567890-abcdef
        slack2=xoxa-1234567890-abcdef
        gitlab=glpat-1234567890abcdef1234
        npm=npm_1234567890abcdef1234567890
        pypi=pypi-AgEIcHlwaS5vcmc1234567890
        url=https://alice:topsecret@api.example.com/v1
        -----BEGIN PGP PRIVATE KEY BLOCK-----
        lQOYBGPTestPGPKeyBodyWithoutEndMarker
        -----BEGIN RSA PRIVATE KEY-----
        MIIEpAIBAAKCAQEA0Z3TruncatedPEMBody
        """

        let result = await scrubber.scrubAndAudit(payload, source: "unit.dlp")
        #expect(result.didRedact)
        #expect(!result.text.contains("AIzaSyDummyGoogleKey"))
        #expect(!result.text.contains("ASIAIOSFODNN7EXAMPLE12"))
        #expect(!result.text.contains("ghu_1234567890"))
        #expect(!result.text.contains("ghs_1234567890"))
        #expect(!result.text.contains("ghr_1234567890"))
        #expect(!result.text.contains("xoxp-1234567890"))
        #expect(!result.text.contains("xoxa-1234567890"))
        #expect(!result.text.contains("glpat-1234567890"))
        #expect(!result.text.contains("npm_1234567890"))
        #expect(!result.text.contains("pypi-AgEIcHlwaS"))
        #expect(!result.text.contains("alice:topsecret"))
        #expect(result.text.contains("https://[REDACTED:url-credentials]@api.example.com/v1"))
        #expect(!result.text.contains("lQOYBGPTestPGPKeyBody"))
        #expect(!result.text.contains("MIIEpAIBAAKCAQEA0Z3Truncated"))
        #expect(result.text.contains("[REDACTED:pem-private-key]"))
        #expect(result.text.contains("[REDACTED:google-api-key]"))
        #expect(result.text.contains("[REDACTED:aws-sts-key]"))
        #expect(result.text.contains("[REDACTED:gitlab-pat]"))
        #expect(result.text.contains("[REDACTED:npm-token]"))
        #expect(result.text.contains("[REDACTED:pypi-token]"))
    }
}
