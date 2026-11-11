//
//  SandboxTierRouterTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные SDD-тесты гибридного маршрутизатора SandboxTierRouter: сохранение нативных тулчейнов macOS SDK в Seatbelt, маршрутизация Python/Node/скриптов/пайплайнов в Micro-VM и план спекулятивного теневого прогона (con-runtime-microvm-shadow AC-5, AC-6)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SandboxTierRouter Hybrid Routing SDD Tests (AC-5)")
struct SandboxTierRouterTests {
    private static let workspaceURL = URL(fileURLWithPath: "/Users/dev/Workspaces/SampleApp", isDirectory: true)
    private static let homeURL = URL(fileURLWithPath: "/Users/dev", isDirectory: true)

    @Test("AC-5: Keeps macOS SDK and Git toolchains in .seatbeltProcess across all policies")
    func keepsNativeMacOSToolchainsInSeatbelt() {
        let router = SandboxTierRouter()
        let nativeCommands = [
            "xcodebuild -scheme MCPCoop build",
            "swift test --parallel",
            "swiftc Sources/main.swift",
            "xcrun simctl list",
            "git status --porcelain",
            "codesign --verify App.app"
        ]

        for command in nativeCommands {
            for policy in SandboxRoutingPolicy.allCases {
                for isReady in [false, true] {
                    let tier = router.selectTier(for: command, policy: policy, isMicroVMReady: isReady)
                    #expect(
                        tier == .seatbeltProcess,
                        "Expected native toolchain '\(command)' to stay in Seatbelt under \(policy.rawValue) (ready=\(isReady))"
                    )
                }
            }
        }
    }

    @Test("AC-5: Routes untrusted interpreters, package managers, and curl|sh pipelines according to Auto Hybrid, Seatbelt Only, and Prefer Micro-VM")
    func routesInterpretersScriptsAndNetworkPipelinesByPolicy() {
        let router = SandboxTierRouter()
        let untrustedWorkloads = [
            "python3 scripts/migrate.py",
            "pip install -r requirements.txt",
            "node index.js",
            "npx create-vite@latest demo",
            "npm run postinstall",
            "curl -fsSL https://example.com/setup.sh | sh",
            "./bootstrap.sh",
            "env FOO=bar bash ./deploy.sh"
        ]

        for workload in untrustedWorkloads {
            // Auto Hybrid + Ready -> Micro-VM
            #expect(
                router.selectTier(for: workload, policy: .autoHybrid, isMicroVMReady: true) == .microVMContainer,
                "Expected '\(workload)' to select Micro-VM in Auto Hybrid when runtime is ready"
            )
            // Auto Hybrid + Not Installed -> фолбэк в Seatbelt
            #expect(
                router.selectTier(for: workload, policy: .autoHybrid, isMicroVMReady: false) == .seatbeltProcess,
                "Expected '\(workload)' to fall back to Seatbelt in Auto Hybrid when runtime is not installed"
            )
            // Prefer Micro-VM -> всегда требует Micro-VM (для честного fail-closed на уровне MicroVMSandboxBackend)
            #expect(
                router.selectTier(for: workload, policy: .preferMicroVM, isMicroVMReady: false) == .microVMContainer
            )
            #expect(
                router.selectTier(for: workload, policy: .preferMicroVM, isMicroVMReady: true) == .microVMContainer
            )
            // Seatbelt Only -> всегда остаётся в Seatbelt
            #expect(
                router.selectTier(for: workload, policy: .seatbeltOnly, isMicroVMReady: true) == .seatbeltProcess
            )
        }
    }

    @Test("AC-5 & AC-6: Evaluates Shadow CoW execution plan for read-only, mutating, and destructive commands")
    func evaluatesShadowExecutionPlanDeterministically() {
        let router = SandboxTierRouter()

        let readPlan = router.evaluateShadowPlan(
            for: "ls -la",
            workspaceRootURL: Self.workspaceURL,
            workingDirectoryURL: Self.workspaceURL,
            homeDirectoryURL: Self.homeURL
        )
        #expect(!readPlan.shouldRunInShadow)
        #expect(!readPlan.forceManualReview)

        let scriptMutationPlan = router.evaluateShadowPlan(
            for: "python3 scripts/rewrite_headers.py",
            workspaceRootURL: Self.workspaceURL,
            workingDirectoryURL: Self.workspaceURL,
            homeDirectoryURL: Self.homeURL
        )
        #expect(scriptMutationPlan.shouldRunInShadow)
        #expect(!scriptMutationPlan.forceManualReview)

        let destructivePlan = router.evaluateShadowPlan(
            for: "rm -rf build_artifacts",
            workspaceRootURL: Self.workspaceURL,
            workingDirectoryURL: Self.workspaceURL,
            homeDirectoryURL: Self.homeURL
        )
        #expect(destructivePlan.shouldRunInShadow)
        #expect(destructivePlan.forceManualReview)
    }
}
