// ABOUTME: PresentationStateTests/ZeroTrustSandboxStoresTests.swift
// ROLE: Unit-тесты Zero-Trust Sandbox v2 состояний в SettingsStore, DiagnosticsStore и ChatSessionStore.
// BOUNDARIES: Pure Swift Testing поверх PresentationState и Domain; без Engine* и без реального I/O.
// CONTEXT: Модуль PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@MainActor
@Suite("Zero-Trust Sandbox v2 PresentationState Stores")
struct ZeroTrustSandboxStoresTests {
    private enum TestTokens {
        static let pullProgress = 0.5
        static let readyBytes: Int64 = 12_345_678
        static let excessiveCPU = 99
        static let lowMemoryMB = 64
        static let excessiveTimeoutSeconds = 9999
        static let excessiveOutputBytes = 99_999_999
        static let excessiveConcurrent = 16
        static let clampedOutputBytes = 4_194_304
        static let clampedMemoryMB = 256
    }

    private struct StubFailure: LocalizedError {
        let errorDescription: String?
    }

    @Test
    func `SettingsStore pullOCIImage tracks progress and settles to ready`() async {
        let expectedStatus = OCIImageStatusSnapshot.ready(
            reference: "ghcr.io/mcp-coop/sandbox:latest",
            digest: "sha256:abcdef123456",
            totalBytes: TestTokens.readyBytes
        )
        let store = SettingsStore(
            port: SettingsActionPort(
                pullOCIImage: { onProgress in
                    onProgress(TestTokens.pullProgress)
                    return expectedStatus
                }
            )
        )

        await store.pullOCIImage()

        #expect(store.ociImageStatus == expectedStatus)
        #expect(!store.isOCIOperationInFlight)
        #expect(store.lastErrorMessage == nil)
    }

    @Test
    func `SettingsStore pullOCIImage ignores late progress callbacks after settling to ready`() async {
        let expectedStatus = OCIImageStatusSnapshot.ready(
            reference: "ghcr.io/mcp-coop-org/mcp-coop-sandbox:latest",
            digest: "sha256:abcdef123456",
            totalBytes: TestTokens.readyBytes
        )
        let store = SettingsStore(
            port: SettingsActionPort(
                pullOCIImage: { onProgress in
                    // Имитируем отложенный @MainActor Task с 100% прогрессом, приходящий уже после возврата .ready.
                    Task { @MainActor in
                        onProgress(1.0)
                    }
                    return expectedStatus
                }
            )
        )

        await store.pullOCIImage()
        await Task.yield()

        #expect(store.ociImageStatus == expectedStatus)
        #expect(!store.isOCIOperationInFlight)
    }

    @Test
    func `SettingsStore pullOCIImage sets failed status and error on throw`() async {
        let store = SettingsStore(
            port: SettingsActionPort(
                pullOCIImage: { _ in
                    throw StubFailure(errorDescription: "network timeout")
                }
            )
        )

        await store.pullOCIImage()

        #expect(store.ociImageStatus == .failed(message: "network timeout"))
        #expect(store.lastErrorMessage == "network timeout")
        #expect(!store.isOCIOperationInFlight)
    }

    @Test
    func `SettingsStore removeOCIImage resets ready image to notInstalled`() async {
        let initial = SettingsSnapshot(
            ociImageStatus: .ready(
                reference: "ghcr.io/mcp-coop/sandbox:latest",
                digest: "sha256:abcdef123456",
                totalBytes: TestTokens.readyBytes
            )
        )
        let store = SettingsStore(
            initialSnapshot: initial,
            port: SettingsActionPort(removeOCIImage: { .notInstalled })
        )

        await store.removeOCIImage()

        #expect(store.ociImageStatus == .notInstalled)
        #expect(!store.isOCIOperationInFlight)
    }

    @Test
    func `SettingsStore blocks preferMicroVM without ready image and downgrades on remove`() async {
        final class CaptureBox {
            var savedPolicies: [SandboxRoutingPolicy] = []
        }
        let box = CaptureBox()
        let notReadyStore = SettingsStore(
            initialSnapshot: SettingsSnapshot(
                sandboxRoutingPolicy: .autoHybrid,
                ociImageStatus: .notInstalled
            ),
            port: SettingsActionPort(
                saveSandboxRoutingPolicy: { policy in
                    box.savedPolicies.append(policy)
                }
            )
        )

        await notReadyStore.setSandboxRoutingPolicy(.preferMicroVM)
        #expect(notReadyStore.sandboxRoutingPolicy == .autoHybrid)
        #expect(box.savedPolicies.isEmpty)

        let readyStore = SettingsStore(
            initialSnapshot: SettingsSnapshot(
                sandboxRoutingPolicy: .preferMicroVM,
                ociImageStatus: .ready(
                    reference: "ghcr.io/mcp-coop-org/mcp-coop-sandbox:latest",
                    digest: "sha256:abcdef123456",
                    totalBytes: TestTokens.readyBytes
                )
            ),
            port: SettingsActionPort(
                saveSandboxRoutingPolicy: { policy in
                    box.savedPolicies.append(policy)
                },
                removeOCIImage: { .notInstalled }
            )
        )

        await readyStore.removeOCIImage()
        #expect(readyStore.ociImageStatus == .notInstalled)
        #expect(readyStore.sandboxRoutingPolicy == .autoHybrid)
        #expect(box.savedPolicies == [.autoHybrid])
    }

    @Test
    func `ChatSessionStore and PromptComposerStore gate turbo mode when Micro-VM is not ready`() {
        let chatStore = ChatSessionStore()
        let composerStore = PromptComposerStore()
        composerStore.syncLocalPermissionMode(.turbo)

        #expect(!chatStore.isMicroVMImageReady)
        #expect(chatStore.effectivePermissionMode(.turbo) == .defaultMode)

        composerStore.enforceMicroVMGating(isMicroVMReady: chatStore.isMicroVMImageReady)
        #expect(composerStore.localPermissionMode == .defaultMode)

        chatStore.updateMicroVMImageReady(true)
        #expect(chatStore.effectivePermissionMode(.turbo) == .turbo)
    }

    @Test
    func `SettingsStore setSandboxResourceQuota clamps out-of-range values`() async {
        final class CaptureBox {
            var savedQuota: SandboxResourceQuota?
        }
        let box = CaptureBox()
        let store = SettingsStore(
            port: SettingsActionPort(
                saveSandboxResourceQuota: { quota in
                    box.savedQuota = quota
                }
            )
        )

        let extreme = SandboxResourceQuota(
            maxCPUCount: TestTokens.excessiveCPU,
            maxMemoryMB: TestTokens.lowMemoryMB,
            commandTimeoutSeconds: TestTokens.excessiveTimeoutSeconds,
            maxOutputBytes: TestTokens.excessiveOutputBytes,
            maxConcurrentSandboxes: TestTokens.excessiveConcurrent
        )
        await store.setSandboxResourceQuota(extreme)

        let expected = SandboxResourceQuota(
            maxCPUCount: SandboxSecurityTokens.maxCPUCountLimit,
            maxMemoryMB: TestTokens.clampedMemoryMB,
            commandTimeoutSeconds: SandboxSecurityTokens.maxTimeoutSecondsLimit,
            maxOutputBytes: TestTokens.clampedOutputBytes,
            maxConcurrentSandboxes: SandboxSecurityTokens.maxConcurrentSandboxesLimit
        )
        #expect(store.sandboxResourceQuota == expected)
        #expect(box.savedQuota == expected)
    }

    @Test
    func `SettingsStore revokeEgressDomain and setBrowserPolicy update policy`() async {
        let initialPolicy = ProjectSecurityPolicy(
            allowedEgressDomains: ["api.github.com", "registry.npmjs.org"],
            browserAllowedDomains: ["docs.swift.org"],
            browserBlockedDomains: ["evil.example"],
            browserDownloadPolicy: .denyAll
        )
        let store = SettingsStore(
            initialSnapshot: SettingsSnapshot(projectSecurityPolicy: initialPolicy),
            port: .noop
        )

        await store.revokeEgressDomain("API.GITHUB.COM.")
        #expect(store.projectSecurityPolicy.allowedEgressDomains == ["registry.npmjs.org"])

        await store.setBrowserPolicy(
            allowedDomains: ["developer.apple.com", "DOCS.SWIFT.ORG"],
            blockedDomains: ["bad.example"],
            downloadPolicy: .quarantineWithApproval
        )
        #expect(store.projectSecurityPolicy.browserAllowedDomains == ["developer.apple.com", "docs.swift.org"])
        #expect(store.projectSecurityPolicy.browserBlockedDomains == ["bad.example"])
        #expect(store.projectSecurityPolicy.browserDownloadPolicy == .quarantineWithApproval)
    }

    @Test
    func `DiagnosticsStore buffers and filters securityAuditEvents newest-first`() async {
        let older = SecurityAuditEvent(
            timestamp: Date(timeIntervalSince1970: 100),
            kind: .ssrfBlocked,
            summary: "Blocked 127.0.0.1",
            target: "http://127.0.0.1:8080"
        )
        let newer = SecurityAuditEvent(
            timestamp: Date(timeIntervalSince1970: 200),
            kind: .dlpSecretRedacted,
            summary: "Redacted GitHub token",
            tier: .seatbeltProcess
        )
        let store = DiagnosticsStore(
            port: DiagnosticsActionPort(
                loadSecurityAuditEvents: { _ in [older, newer] }
            )
        )

        await store.loadSecurityAuditEvents()
        #expect(store.securityAuditEvents.map(\.id) == [newer.id, older.id])
        #expect(store.blockedSecurityEventsCount == 2)

        store.setLogFilter(.security)
        #expect(store.filteredLogFeedItems.count == 2)
        #expect(store.filteredLogFeedItems.allSatisfy { $0.filterKind == .security })
    }

    @Test
    func `ChatSessionStore tracks activeSandboxContourBadge and blockedSecurityEventsCount`() {
        let store = ChatSessionStore()
        #expect(store.activeSandboxContourBadge == .initial)
        #expect(store.blockedSecurityEventsCount == 0)

        store.updateActiveSandboxTier(.microVMContainer, isShadowDryRunActive: true)
        store.recordBlockedSecurityEvent(kind: .secretExfiltrationAttempt)

        #expect(store.activeSandboxContourBadge.tier == .microVMContainer)
        #expect(store.activeSandboxContourBadge.isShadowDryRunActive)
        #expect(store.activeSandboxContourBadge.latestEventKind == .secretExfiltrationAttempt)
        #expect(store.blockedSecurityEventsCount == 1)

        store.clearActiveSession()
        #expect(store.activeSandboxContourBadge == .initial)
        #expect(store.blockedSecurityEventsCount == 0)
    }
}
