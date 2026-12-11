// ABOUTME: DomainTests/ContextSteeringScopeTests.swift
// ROLE: Модульные тесты доменной модели ContextSteeringScope (разрешение узлов, путей и XML-сериализация).
// BOUNDARIES: Запрещены UI-фреймворки, XCTest и дисковый ввод-вывод.
// CONTEXT: Проверяет правила приоритета frozen > readOnly > writable и нормализацию относительных путей.

import Domain
import Foundation
import Testing

@Suite("ContextSteeringScope Domain Resolution")
struct ContextSteeringScopeTests {
    private static func makeNode(
        id: String,
        fileStem: String? = nil,
        sourceFiles: [String] = [],
        testFiles: [String] = [],
        relations: [ContextRelationEdge] = []
    ) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: id,
            fileStem: fileStem ?? id,
            kind: .module,
            layer: .domain,
            title: id,
            summaryText: "",
            markdownBody: "",
            updatedAt: "2026-12-11",
            tags: [],
            sourceFiles: sourceFiles,
            missingSourceFiles: [],
            testFiles: testFiles,
            relations: relations,
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/repo/.context/entities/modules/\(id).md",
            relativeDisplayPath: ".context/entities/modules/\(id).md"
        )
    }

    private static func makeSampleSnapshot() -> ContextGraphSnapshot {
        let domainNode = makeNode(
            id: "mod-domain",
            sourceFiles: ["Sources/Domain/Model.swift", "Sources/Shared/Helper.swift"],
            testFiles: ["Tests/DomainTests/ModelTests.swift"]
        )
        let runtimeNode = makeNode(
            id: "mod-runtime",
            sourceFiles: ["Sources/Runtime/Engine.swift", "Sources/Shared/Helper.swift"],
            testFiles: ["Tests/RuntimeTests/EngineTests.swift"]
        )
        let secretsNode = makeNode(
            id: "mod-secrets",
            sourceFiles: ["Sources/Secrets/Vault.swift"],
            testFiles: ["Tests/SecretsTests/VaultTests.swift"]
        )
        let nodes = [domainNode, runtimeNode, secretsNode]
        return ContextGraphSnapshot(
            nodesByID: Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) }),
            orderedNodes: nodes
        )
    }

    @Test
    func `Пустой скоуп не ограничивает чтение, запись и граф контекста`() throws {
        let snapshot = Self.makeSampleSnapshot()
        let scope = ContextSteeringScope.empty

        #expect(scope.isEmpty)
        #expect(scope.policy(for: "mod-domain") == nil)
        #expect(scope.resolvedScopedContextNodeIDs(in: snapshot) == nil)
        #expect(scope.resolvedWriteAllowedRelativePaths(in: snapshot) == nil)
        #expect(scope.resolvedFrozenRelativePaths(in: snapshot).isEmpty)
        #expect(scope.resolvedReadOnlyRelativePaths(in: snapshot).isEmpty)
        #expect(scope.isReadAllowed(relativePath: "Sources/Secrets/Vault.swift", in: snapshot))
        #expect(scope.isWriteAllowed(relativePath: "Sources/Domain/Model.swift", in: snapshot))
        #expect(scope.renderTailXML(in: snapshot) == nil)

        let updated = scope
            .withPolicy(.writable, for: "mod-domain")
            .withPolicy(.frozen, for: "mod-secrets")
        #expect(updated.policy(for: "mod-domain") == .writable)
        #expect(updated.policy(for: "mod-secrets") == .frozen)
        let cleared = updated.withPolicy(nil, for: "mod-domain")
        #expect(cleared.policy(for: "mod-domain") == nil)

        let encoded = try JSONEncoder().encode(updated)
        let decoded = try JSONDecoder().decode(ContextSteeringScope.self, from: encoded)
        #expect(decoded == updated)
    }

    @Test
    func `Приоритеты frozen > readOnly > writable защищают общие файлы и канонизируют пути`() {
        let snapshot = Self.makeSampleSnapshot()
        let scope = ContextSteeringScope(nodePolicies: [
            "mod-domain": .writable,
            "mod-runtime": .readOnly,
            "mod-secrets": .frozen
        ])

        #expect(scope.resolvedScopedContextNodeIDs(in: snapshot) == ["mod-domain", "mod-runtime"])
        #expect(scope.resolvedFrozenRelativePaths(in: snapshot) == [
            "Sources/Secrets/Vault.swift",
            "Tests/SecretsTests/VaultTests.swift"
        ])
        #expect(scope.resolvedReadOnlyRelativePaths(in: snapshot) == [
            "Sources/Runtime/Engine.swift",
            "Sources/Shared/Helper.swift",
            "Tests/RuntimeTests/EngineTests.swift"
        ])
        #expect(scope.resolvedWriteAllowedRelativePaths(in: snapshot) == [
            "Sources/Domain/Model.swift",
            "Tests/DomainTests/ModelTests.swift"
        ])

        #expect(!scope.isReadAllowed(relativePath: "./Sources/Secrets/../Secrets/Vault.swift", in: snapshot))
        #expect(scope.isReadAllowed(relativePath: "Sources/Runtime/Engine.swift", in: snapshot))
        #expect(scope.isReadAllowed(relativePath: "Sources/Domain/Model.swift", in: snapshot))

        #expect(scope.isWriteAllowed(relativePath: "./Sources/Domain/Model.swift", in: snapshot))
        #expect(scope.isWriteAllowed(relativePath: "Tests/DomainTests/ModelTests.swift", in: snapshot))
        #expect(!scope.isWriteAllowed(relativePath: "Sources/Shared/Helper.swift", in: snapshot))
        #expect(!scope.isWriteAllowed(relativePath: "Sources/Runtime/Engine.swift", in: snapshot))
        #expect(!scope.isWriteAllowed(relativePath: "Sources/Secrets/Vault.swift", in: snapshot))
        #expect(!scope.isWriteAllowed(relativePath: "Sources/Unlisted/Other.swift", in: snapshot))
    }

    @Test
    func `Режим только frozen исключает замороженные узлы из полного графа и не блокирует остальные файлы`() {
        let snapshot = Self.makeSampleSnapshot()
        let scope = ContextSteeringScope(nodePolicies: [
            "mod-secrets": .frozen
        ])

        #expect(scope.resolvedScopedContextNodeIDs(in: snapshot) == ["mod-domain", "mod-runtime"])
        #expect(scope.resolvedWriteAllowedRelativePaths(in: snapshot) == nil)
        #expect(!scope.isReadAllowed(relativePath: "Sources/Secrets/Vault.swift", in: snapshot))
        #expect(!scope.isWriteAllowed(relativePath: "Sources/Secrets/Vault.swift", in: snapshot))
        #expect(scope.isReadAllowed(relativePath: "Sources/Domain/Model.swift", in: snapshot))
        #expect(scope.isWriteAllowed(relativePath: "Sources/Domain/Model.swift", in: snapshot))
    }

    @Test
    func `Режим только readOnly без writable блокирует запись только в readOnly файлы`() {
        let snapshot = Self.makeSampleSnapshot()
        let scope = ContextSteeringScope(nodePolicies: [
            "mod-runtime": .readOnly
        ])

        #expect(scope.resolvedScopedContextNodeIDs(in: snapshot) == ["mod-runtime"])
        #expect(scope.resolvedWriteAllowedRelativePaths(in: snapshot) == nil)
        #expect(scope.isReadAllowed(relativePath: "Sources/Runtime/Engine.swift", in: snapshot))
        #expect(!scope.isWriteAllowed(relativePath: "Sources/Runtime/Engine.swift", in: snapshot))
        #expect(!scope.isWriteAllowed(relativePath: "Sources/Shared/Helper.swift", in: snapshot))
        #expect(scope.isWriteAllowed(relativePath: "Sources/Domain/Model.swift", in: snapshot))
    }

    @Test
    func `renderTailXML формирует компактный детерминированный блок mission_steering_scope`() throws {
        let snapshot = Self.makeSampleSnapshot()
        let scope = ContextSteeringScope(nodePolicies: [
            "mod-domain": .writable,
            "mod-runtime": .readOnly,
            "mod-secrets": .frozen
        ])

        let xml = try #require(scope.renderTailXML(in: snapshot))
        #expect(xml.contains("<mission_steering_scope>"))
        #expect(xml.contains("</mission_steering_scope>"))
        #expect(xml.contains(#"<node id="mod-domain" access="writable" />"#))
        #expect(xml.contains(#"<node id="mod-runtime" access="read_only" />"#))
        #expect(xml.contains(#"<node id="mod-secrets" access="frozen" />"#))
        #expect(xml.contains(#"<writable_file path="Sources/Domain/Model.swift" />"#))
        #expect(xml.contains(#"<writable_file path="Tests/DomainTests/ModelTests.swift" />"#))
        #expect(!xml.contains("Sources/Shared/Helper.swift"))

        let emptyWritableSnapshot = ContextGraphSnapshot(
            orderedNodes: [Self.makeNode(id: "mod-empty")]
        )
        let noFilesScope = ContextSteeringScope(nodePolicies: ["mod-empty": .writable])
        let noFilesXML = try #require(noFilesScope.renderTailXML(in: emptyWritableSnapshot))
        #expect(noFilesXML.contains(#"<write_policy mode="no_writable_files" />"#))
    }
}
