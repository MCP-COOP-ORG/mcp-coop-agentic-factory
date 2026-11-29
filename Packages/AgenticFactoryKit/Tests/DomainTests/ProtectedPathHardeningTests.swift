// ABOUTME: DomainTests/ProtectedPathHardeningTests.swift
// ROLE: Модульные тесты защиты вложенных путей, регистронезависимого APFS/NFC сопоставления и конфигов харнеса в ProtectedPathPolicy.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI, XCTest и файловые/сетевые вызовы.
// CONTEXT: Тестовый таргет DomainTests пакета AgenticFactoryKit.

import Domain
import Foundation
import Testing

@Suite("ProtectedPathPolicy Case, Unicode & Nested Depth Hardening")
struct ProtectedPathHardeningTests {
    @Test(arguments: [
        ".GIT/hooks/pre-commit",
        ".Git/Config",
        ".git/credentials",
        ".git/info/exclude",
        ".git/modules/sub/hooks/post-checkout",
        "subrepo/.git/hooks/pre-commit",
        "subrepo/.GIT/config",
        ".AGENTS/rules.md",
        ".agent/skills/skill.md",
        ".CLAUDE/hooks.json",
        ".claude/mcp_config.json",
        ".claude-plugin/plugin.json",
        ".mcp.json",
        "nested/.mcp.json",
        "mcp_config.json",
        "hooks.json",
        ".ENV",
        ".envrc",
        "backend/.env",
        "backend/.ENV.production",
        "backend/.envrc"
    ])
    func `Блокирует запись в защищённые пути независимо от регистра и глубины вложенности`(subpath: String) {
        #expect(ProtectedPathPolicy.isWriteProtected(relativePath: subpath))
    }

    @Test
    func `Нормализует Unicode NFD и NFC для защищённых сегментов`() {
        let decomposedPath = "caf\u{0065}\u{0301}/.GIT/hooks/pre-commit"
        #expect(ProtectedPathPolicy.isWriteProtected(relativePath: decomposedPath))

        let url = URL(fileURLWithPath: "/tmp/ws/.ENVRC")
        #expect(ProtectedPathPolicy.isSecretOrProtectedAttachment(url: url))

        let upperPemURL = URL(fileURLWithPath: "/tmp/ws/cert.PEM")
        #expect(ProtectedPathPolicy.isSecretOrProtectedAttachment(url: upperPemURL))
    }

    @Test(arguments: [
        "Sources/App/AppMain.swift",
        "Tests/AppTests/SampleTests.swift",
        ".gitignore",
        ".github/workflows/ci.yml"
    ])
    func `Разрешает запись в легитимные файлы репозитория`(subpath: String) {
        #expect(!ProtectedPathPolicy.isWriteProtected(relativePath: subpath))
    }
}
