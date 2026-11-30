// ABOUTME: DesignSystem/Localization/AppStrings+ZeroTrustSandbox.swift
// ROLE: Типизированная локализация OCI Micro-VM, квот ресурсов, Zero-Secret, политик браузера, аудита и бейджа контура.
// BOUNDARIES: Чистые обёртки над AppStrings.tr/trFormat без логики рантайма и без UI-компонентов.
// CONTEXT: Обеспечивает локализованные описания режимов безопасности Zero-Trust и настроек виртуализации.

package import Domain
import Foundation

package extension AppStrings {
    private enum ZeroTrustTokens {
        static let percentScale = SharedUnitTokens.percentageScale
        static let megabytesPerGigabyte = SharedUnitTokens.byteUnitKibiInt
        static let kilobyteUnit = SharedUnitTokens.byteUnitKibiInt
        static let initfsStageThreshold = 0.30
        static let imageStageThreshold = 0.50
        static let finalizingStageThreshold = 0.99
    }

    enum ZeroTrust {
        // MARK: - OCI Micro-VM

        package static func ociSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.oci.sectionTitle", manager: manager)
        }

        package static func ociPullButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.oci.pullButton", manager: manager)
        }

        package static func ociRemoveButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.oci.removeButton", manager: manager)
        }

        package static func preferMicroVMRequiresImageHint(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.routingPolicy.preferMicroVM.requiresImageHint", manager: manager)
        }

        package static func turboRequiresMicroVMHint(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("promptComposer.permissions.turbo.requiresMicroVMHint", manager: manager)
        }

        package static func ociStatusTitle(_ status: OCIImageStatusSnapshot,
                                           manager: LanguageManager? = nil) -> String {
            switch status {
            case .notInstalled:
                AppStrings.tr("settings.sandbox.oci.status.notInstalled", manager: manager)
            case let .pulling(progress):
                AppStrings.trFormat(
                    "settings.sandbox.oci.status.pullingFormat",
                    manager: manager,
                    Int((progress * ZeroTrustTokens.percentScale).rounded())
                )
            case let .ready(reference, _, _):
                AppStrings.trFormat("settings.sandbox.oci.status.readyFormat", manager: manager, reference)
            case let .unavailable(reason):
                AppStrings.trFormat("settings.sandbox.oci.status.unavailableFormat", manager: manager, reason)
            case let .failed(message):
                AppStrings.trFormat("settings.sandbox.oci.status.failedFormat", manager: manager, message)
            }
        }

        package static func ociPullStageSubtitle(progress: Double, manager: LanguageManager? = nil) -> String {
            if progress < ZeroTrustTokens.initfsStageThreshold {
                return AppStrings.tr("settings.sandbox.oci.stage.kernel", manager: manager)
            }
            if progress < ZeroTrustTokens.imageStageThreshold {
                return AppStrings.tr("settings.sandbox.oci.stage.initfs", manager: manager)
            }
            if progress < ZeroTrustTokens.finalizingStageThreshold {
                return AppStrings.tr("settings.sandbox.oci.stage.image", manager: manager)
            }
            return AppStrings.tr("settings.sandbox.oci.stage.finalizing", manager: manager)
        }

        // MARK: - Resource Quotas

        package static func quotasSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.quotas.sectionTitle", manager: manager)
        }

        package static func quotasCPULabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.quotas.cpuLabel", manager: manager)
        }

        package static func quotasMemoryLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.quotas.memoryLabel", manager: manager)
        }

        package static func quotasTimeoutLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.quotas.timeoutLabel", manager: manager)
        }

        package static func quotasOutputLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.quotas.outputLabel", manager: manager)
        }

        package static func quotasConcurrentLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.quotas.concurrentLabel", manager: manager)
        }

        package static func formattedMemoryMB(_ megabytes: Int, manager: LanguageManager? = nil) -> String {
            if megabytes >= ZeroTrustTokens.megabytesPerGigabyte,
               megabytes.isMultiple(of: ZeroTrustTokens.megabytesPerGigabyte) {
                return AppStrings.trFormat(
                    "settings.sandbox.quotas.memoryGBFormat",
                    manager: manager,
                    megabytes / ZeroTrustTokens.megabytesPerGigabyte
                )
            }
            return AppStrings.trFormat("settings.sandbox.quotas.memoryMBFormat", manager: manager, megabytes)
        }

        package static func formattedOutputBytes(_ bytes: Int, manager: LanguageManager? = nil) -> String {
            let kilobytes = bytes / ZeroTrustTokens.kilobyteUnit
            if kilobytes >= ZeroTrustTokens.kilobyteUnit, kilobytes.isMultiple(of: ZeroTrustTokens.kilobyteUnit) {
                return AppStrings.trFormat(
                    "settings.sandbox.quotas.outputMBFormat",
                    manager: manager,
                    kilobytes / ZeroTrustTokens.kilobyteUnit
                )
            }
            return AppStrings.trFormat("settings.sandbox.quotas.outputKBFormat", manager: manager, kilobytes)
        }

        // MARK: - Zero-Secret Gateway

        package static func zeroSecretSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.zeroSecret.sectionTitle", manager: manager)
        }

        package static func zeroSecretConfiguredBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.zeroSecret.configuredBadge", manager: manager)
        }

        package static func zeroSecretMissingBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.zeroSecret.missingBadge", manager: manager)
        }

        package static func zeroSecretEmptyState(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.sandbox.zeroSecret.emptyState", manager: manager)
        }

        // MARK: - Browser URL & Download Policy

        package static func browserPolicySectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.project.browser.sectionTitle", manager: manager)
        }

        package static func browserAllowedDomainsLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.project.browser.allowedDomainsLabel", manager: manager)
        }

        package static func browserBlockedDomainsLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.project.browser.blockedDomainsLabel", manager: manager)
        }

        package static func browserDownloadPolicyLabel(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("settings.project.browser.downloadPolicyLabel", manager: manager)
        }

        package static func browserDownloadPolicyTitle(
            _ policy: BrowserDownloadPolicy,
            manager: LanguageManager? = nil
        ) -> String {
            switch policy {
            case .denyAll:
                AppStrings.tr("settings.project.browser.download.denyAll.title", manager: manager)
            case .quarantineWithApproval:
                AppStrings.tr("settings.project.browser.download.quarantineApproval.title", manager: manager)
            case .quarantineAuto:
                AppStrings.tr("settings.project.browser.download.quarantineAuto.title", manager: manager)
            }
        }

        package static func browserDownloadPolicyDescription(
            _ policy: BrowserDownloadPolicy,
            manager: LanguageManager? = nil
        ) -> String {
            switch policy {
            case .denyAll:
                AppStrings.tr("settings.project.browser.download.denyAll.description", manager: manager)
            case .quarantineWithApproval:
                AppStrings.tr("settings.project.browser.download.quarantineApproval.description", manager: manager)
            case .quarantineAuto:
                AppStrings.tr("settings.project.browser.download.quarantineAuto.description", manager: manager)
            }
        }

        // MARK: - Security Audit Log

        package static func securityAuditTabTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diagnostics.securityAudit.tabTitle", manager: manager)
        }

        package static func securityAuditEmptyState(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diagnostics.securityAudit.emptyState", manager: manager)
        }

        package static func securityAuditClearButton(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("diagnostics.securityAudit.clearButton", manager: manager)
        }

        package static func securityAuditEventKindTitle(
            _ kind: SecurityAuditEventKind,
            manager: LanguageManager? = nil
        ) -> String {
            switch kind {
            case .pathBoundaryBlocked:
                AppStrings.tr("diagnostics.securityAudit.kind.pathBoundaryBlocked", manager: manager)
            case .protectedPathBlocked:
                AppStrings.tr("diagnostics.securityAudit.kind.protectedPathBlocked", manager: manager)
            case .egressDomainBlocked:
                AppStrings.tr("diagnostics.securityAudit.kind.egressDomainBlocked", manager: manager)
            case .ssrfBlocked:
                AppStrings.tr("diagnostics.securityAudit.kind.ssrfBlocked", manager: manager)
            case .secretExfiltrationAttempt:
                AppStrings.tr("diagnostics.securityAudit.kind.secretExfiltrationAttempt", manager: manager)
            case .dlpSecretRedacted:
                AppStrings.tr("diagnostics.securityAudit.kind.dlpSecretRedacted", manager: manager)
            case .quotaExceeded:
                AppStrings.tr("diagnostics.securityAudit.kind.quotaExceeded", manager: manager)
            case .tierFallback:
                AppStrings.tr("diagnostics.securityAudit.kind.tierFallback", manager: manager)
            case .browserPolicyBlocked:
                AppStrings.tr("diagnostics.securityAudit.kind.browserPolicyBlocked", manager: manager)
            case .browserPromptInjectionStripped:
                AppStrings.tr("diagnostics.securityAudit.kind.browserPromptInjectionStripped", manager: manager)
            case .microVMFailClosed:
                AppStrings.tr("diagnostics.securityAudit.kind.microVMFailClosed", manager: manager)
            }
        }

        // MARK: - Live Contour Badge

        package static func contourBadgeTitle(
            _ badge: ActiveSandboxContourBadge,
            manager: LanguageManager? = nil
        ) -> String {
            if badge.isShadowDryRunActive {
                return AppStrings.tr("shell.contourBadge.shadowDryRun", manager: manager)
            }
            return AppStrings.sandboxTierBadge(badge.tier, manager: manager)
        }

        package static func contourThreatsBlocked(_ count: Int, manager: LanguageManager? = nil) -> String {
            AppStrings.trFormat("shell.contourBadge.threatsBlockedFormat", manager: manager, count)
        }
    }
}
