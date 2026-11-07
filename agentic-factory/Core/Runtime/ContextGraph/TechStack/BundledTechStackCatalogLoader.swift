//
//  BundledTechStackCatalogLoader.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/ContextGraph/TechStack
//  Загрузчик бандлированного JSON-каталога сигнатур технологий (@specfy/stack-analyser + linguist) с fallback по #filePath (OCP / SRP / Sendable / Zero Magic)
//

import Foundation

/// Загрузчик декларативного каталога правил детекта технологического стека (`tech-stack-signatures.json`).
nonisolated public enum BundledTechStackCatalogLoader: Sendable {
    /// Кэшированный дефолтный набор сигнатур технологий из бандла или исходного дерева.
    public static let defaultSignatures: [TechStackSignatureRule] = loadDefaultSignatures()

    /// Загружает правила сигнатур из указанного JSON-файла.
    public static func loadSignatures(from fileURL: URL) throws -> [TechStackSignatureRule] {
        let data = try Data(contentsOf: fileURL)
        let dto = try JSONDecoder().decode(TechStackCatalogDTO.self, from: data)
        return dto.signatures
    }

    /// Ищет `tech-stack-signatures.json` в `Bundle.main`, а при запуске из юнит-тестов — относительно `#filePath`.
    public static func loadDefaultSignatures(from bundle: Bundle = .main) -> [TechStackSignatureRule] {
        var candidateURLs: [URL] = []

        if let directURL = bundle.url(
            forResource: TechStackTokens.signaturesResourceName,
            withExtension: TechStackTokens.jsonExtension
        ) {
            candidateURLs.append(directURL)
        }
        if let subdirURL = bundle.url(
            forResource: TechStackTokens.signaturesResourceName,
            withExtension: TechStackTokens.jsonExtension,
            subdirectory: TechStackTokens.datasetSubdirectoryName
        ) {
            candidateURLs.append(subdirURL)
        }
        if let resourceRoot = bundle.resourceURL {
            candidateURLs.append(
                resourceRoot
                    .appendingPathComponent(TechStackTokens.datasetSubdirectoryName, isDirectory: true)
                    .appendingPathComponent(TechStackTokens.signaturesResourceName)
                    .appendingPathExtension(TechStackTokens.jsonExtension)
            )
        }

        let sourceFallbackURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent(TechStackTokens.datasetSubdirectoryName, isDirectory: true)
            .appendingPathComponent(TechStackTokens.signaturesResourceName)
            .appendingPathExtension(TechStackTokens.jsonExtension)
        candidateURLs.append(sourceFallbackURL)

        for url in candidateURLs {
            if let rules = try? loadSignatures(from: url), !rules.isEmpty {
                return rules
            }
        }
        return []
    }
}
