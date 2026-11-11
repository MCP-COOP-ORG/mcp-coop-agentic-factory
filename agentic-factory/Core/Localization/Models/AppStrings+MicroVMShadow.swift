//
//  AppStrings+MicroVMShadow.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Локализуемые строки (`en`/`ru` 100% паритет) для карточки «Sandbox & Micro-VM Runtime» в GeneralSettingsView и баннера ревью теневого прогона WorkspaceShadowRunReviewBannerView (SDD con-runtime-microvm-shadow AC-7, AC-8 / Zero Magic Strings)
//

import Foundation

public extension AppStrings {
    private static let bytesPerMegabyte: Double = 1024.0 * 1024.0

    // MARK: - Настройки Sandbox & Micro-VM Runtime в GeneralSettingsView (AC-7)

    static var settingsSandboxRuntimeCardTitle: String {
        LanguageManager.shared.localized(
            "settings.sandbox.cardTitle",
            defaultValue: "Sandbox & Micro-VM Runtime",
            comment: "Section card header for Sandbox & Micro-VM Runtime in General Settings"
        )
    }

    static var settingsSandboxRuntimeCardSubtitle: String {
        LanguageManager.shared.localized(
            "settings.sandbox.cardSubtitle",
            defaultValue: "Hybrid command isolation across native macOS Seatbelt and hardware-isolated Linux Micro-VM with APFS Copy-on-Write shadow dry-runs.",
            comment: "Explanatory subtitle inside the Sandbox & Micro-VM Runtime card in General Settings"
        )
    }

    static var settingsSandboxRoutingPolicyLabel: String {
        LanguageManager.shared.localized(
            "settings.sandbox.routingPolicy.label",
            defaultValue: "Routing Policy",
            comment: "Row label for the Sandbox Routing Policy picker in General Settings"
        )
    }

    static func settingsSandboxRoutingTitle(for policy: SandboxRoutingPolicy) -> String {
        switch policy {
        case .autoHybrid:
            return LanguageManager.shared.localized(
                "settings.sandbox.routingPolicy.autoHybrid.title",
                defaultValue: "Auto Hybrid",
                comment: "Title for Auto Hybrid sandbox routing policy"
            )
        case .seatbeltOnly:
            return LanguageManager.shared.localized(
                "settings.sandbox.routingPolicy.seatbeltOnly.title",
                defaultValue: "Seatbelt Only",
                comment: "Title for Seatbelt Only sandbox routing policy"
            )
        case .preferMicroVM:
            return LanguageManager.shared.localized(
                "settings.sandbox.routingPolicy.preferMicroVM.title",
                defaultValue: "Prefer Micro-VM",
                comment: "Title for Prefer Micro-VM sandbox routing policy"
            )
        }
    }

    static func settingsSandboxRoutingDescription(for policy: SandboxRoutingPolicy) -> String {
        switch policy {
        case .autoHybrid:
            return LanguageManager.shared.localized(
                "settings.sandbox.routingPolicy.autoHybrid.description",
                defaultValue: "Runs native macOS SDK toolchains in Seatbelt and isolates Python, Node, and shell scripts in Micro-VM when installed.",
                comment: "Short description for Auto Hybrid sandbox routing policy"
            )
        case .seatbeltOnly:
            return LanguageManager.shared.localized(
                "settings.sandbox.routingPolicy.seatbeltOnly.description",
                defaultValue: "Executes all terminal commands inside the native macOS Seatbelt sandbox without booting Micro-VM.",
                comment: "Short description for Seatbelt Only sandbox routing policy"
            )
        case .preferMicroVM:
            return LanguageManager.shared.localized(
                "settings.sandbox.routingPolicy.preferMicroVM.description",
                defaultValue: "Routes commands to Micro-VM (except macOS SDK toolchains) and fails closed if the guest image is not installed.",
                comment: "Short description for Prefer Micro-VM sandbox routing policy"
            )
        }
    }

    static var settingsMicroVMRuntimeRowTitle: String {
        LanguageManager.shared.localized(
            "settings.sandbox.microVM.rowTitle",
            defaultValue: "Linux Micro-VM Guest Image",
            comment: "Row label for the Linux Micro-VM guest image lifecycle controls"
        )
    }

    static func settingsMicroVMStatusBadgeText(for status: MicroVMRuntimeStatus) -> String {
        switch status {
        case .notInstalled:
            return LanguageManager.shared.localized(
                "settings.sandbox.microVM.status.notInstalled",
                defaultValue: "Not Installed",
                comment: "Status badge when Micro-VM guest image is not installed"
            )
        case let .downloading(progress):
            let clampedPercent = Int((min(max(progress, 0.0), 1.0) * 100.0).rounded())
            let format = LanguageManager.shared.localized(
                "settings.sandbox.microVM.status.downloadingFormat",
                defaultValue: "Downloading %d%%",
                comment: "Status badge showing Micro-VM download progress percentage"
            )
            return String(format: format, clampedPercent)
        case let .ready(totalBytes):
            let megabytes = max(1, Int((Double(totalBytes) / bytesPerMegabyte).rounded()))
            let format = LanguageManager.shared.localized(
                "settings.sandbox.microVM.status.readyFormat",
                defaultValue: "Ready (%d MB)",
                comment: "Status badge when Micro-VM image is verified and ready with size in MB"
            )
            return String(format: format, megabytes)
        case .failed:
            return LanguageManager.shared.localized(
                "settings.sandbox.microVM.status.error",
                defaultValue: "Error",
                comment: "Status badge when Micro-VM image download or verification failed"
            )
        }
    }

    static var settingsMicroVMDownloadButton: String {
        LanguageManager.shared.localized(
            "settings.sandbox.microVM.downloadButton",
            defaultValue: "Download Runtime",
            comment: "Button initiating on-demand download of the Micro-VM runtime image"
        )
    }

    static var settingsMicroVMRemoveButton: String {
        LanguageManager.shared.localized(
            "settings.sandbox.microVM.removeButton",
            defaultValue: "Remove Image",
            comment: "Button deleting the installed Micro-VM guest image from disk"
        )
    }

    // MARK: - Баннер ревью теневого прогона WorkspaceShadowRunReviewBannerView (AC-8)

    static var workspaceShadowRunBannerTitle: String {
        LanguageManager.shared.localized(
            "workspace.shadowRun.bannerTitle",
            defaultValue: "Shadow Dry-Run Review",
            comment: "Header title for the APFS Copy-on-Write shadow dry-run review banner in Workspace"
        )
    }

    static func workspaceShadowRunDeltaSummary(created: Int, modified: Int, deleted: Int) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.shadowRun.deltaSummaryFormat",
            defaultValue: "+%d created, ~%d modified, -%d deleted",
            comment: "Formatted file delta counter (+created, ~modified, -deleted) in the shadow dry-run review banner"
        )
        return String(format: format, created, modified, deleted)
    }

    static var workspaceShadowRunInspectDiffButton: String {
        LanguageManager.shared.localized(
            "workspace.shadowRun.inspectDiffButton",
            defaultValue: "Inspect Diff",
            comment: "Button opening the multi-file diff viewer for staged shadow dry-run changes"
        )
    }

    static var workspaceShadowRunDiscardButton: String {
        LanguageManager.shared.localized(
            "workspace.shadowRun.discardButton",
            defaultValue: "Discard",
            comment: "Button discarding staged shadow dry-run workspace without modifying live files"
        )
    }

    static var workspaceShadowRunApplyButton: String {
        LanguageManager.shared.localized(
            "workspace.shadowRun.applyButton",
            defaultValue: "Apply Changes",
            comment: "Primary button committing staged shadow dry-run changes into the live workspace"
        )
    }
}
