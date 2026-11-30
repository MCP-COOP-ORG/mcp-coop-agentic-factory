// ABOUTME: EngineContext/TechStack/BundledTechStackCatalogLoader.swift
// ROLE: Загрузчик бандлированного JSON-каталога сигнатур технологического стека строго из Bundle.module.
// BOUNDARIES: nonisolated; запрещены обращения к Bundle.main, хаки с #filePath и зависимости от UI-фреймворков.
// CONTEXT: Предоставляет правила TechStackSignatureRule для WorkspaceTechStackScanner при инвентаризации стека рабочей области.

package import Domain
package import Foundation

private enum TechStackCatalogLoaderTokens {
    static let resourcesSubdirectoryName = "Resources"
    static let missingResourcePrefix = "Bundled tech-stack catalog resource not found: "
    static let unreadableResourcePrefix = "Failed to read tech-stack catalog at "
    static let malformedCatalogPrefix = "Failed to decode tech-stack catalog JSON at "
    static let emptyCatalogPrefix = "Decoded tech-stack catalog contains zero signatures at "
    static let detailSeparator = ": "
}

/// Типизированные ошибки загрузки и декодирования датасета сигнатур технологического стека.
package enum TechStackCatalogLoaderError: Error, LocalizedError, Sendable, Equatable {
    case bundledResourceNotFound(resourceName: String)
    case unreadableResourceData(path: String, reason: String)
    case malformedCatalogJSON(path: String, reason: String)
    case emptyCatalog(path: String)

    package var errorDescription: String? {
        switch self {
        case let .bundledResourceNotFound(resourceName):
            "\(TechStackCatalogLoaderTokens.missingResourcePrefix)\(resourceName)"
        case let .unreadableResourceData(path, reason):
            "\(TechStackCatalogLoaderTokens.unreadableResourcePrefix)\(path)\(TechStackCatalogLoaderTokens.detailSeparator)\(reason)"
        case let .malformedCatalogJSON(path, reason):
            "\(TechStackCatalogLoaderTokens.malformedCatalogPrefix)\(path)\(TechStackCatalogLoaderTokens.detailSeparator)\(reason)"
        case let .emptyCatalog(path):
            "\(TechStackCatalogLoaderTokens.emptyCatalogPrefix)\(path)"
        }
    }
}

/// Загрузчик декларативного каталога правил детекта технологического стека (`tech-stack-signatures.json`) из
/// `Bundle.module`.
package enum BundledTechStackCatalogLoader: Sendable {
    /// Кэшированный дефолтный набор сигнатур технологий из ресурсов `EngineContext`.
    package static let defaultSignatures: [TechStackSignatureRule] = (try? loadDefaultSignatures()) ?? []

    /// Загружает и валидирует правила сигнатур из указанного JSON-файла.
    package static func loadSignatures(from fileURL: URL) throws(TechStackCatalogLoaderError)
        -> [TechStackSignatureRule] {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw .unreadableResourceData(path: fileURL.path, reason: error.localizedDescription)
        }

        let dto: TechStackCatalogDTO
        do {
            dto = try JSONDecoder().decode(TechStackCatalogDTO.self, from: data)
        } catch {
            throw .malformedCatalogJSON(path: fileURL.path, reason: error.localizedDescription)
        }

        guard !dto.signatures.isEmpty else {
            throw .emptyCatalog(path: fileURL.path)
        }
        return dto.signatures
    }

    /// Загружает встроенный каталог сигнатур из `Bundle.module` без обращения к `Bundle.main`.
    package static func loadDefaultSignatures(
        from bundle: Bundle = .module
    ) throws(TechStackCatalogLoaderError) -> [TechStackSignatureRule] {
        let resourceName = TechStackTokens.signaturesResourceName
        let resourceExt = TechStackTokens.jsonExtension

        var candidateURLs: [URL] = []
        if let directURL = bundle.url(forResource: resourceName, withExtension: resourceExt) {
            candidateURLs.append(directURL)
        }
        if let resourcesSubdirURL = bundle.url(
            forResource: resourceName,
            withExtension: resourceExt,
            subdirectory: TechStackCatalogLoaderTokens.resourcesSubdirectoryName
        ) {
            candidateURLs.append(resourcesSubdirURL)
        }
        if let datasetSubdirURL = bundle.url(
            forResource: resourceName,
            withExtension: resourceExt,
            subdirectory: TechStackTokens.datasetSubdirectoryName
        ) {
            candidateURLs.append(datasetSubdirURL)
        }

        guard let resolvedURL = candidateURLs.first else {
            throw .bundledResourceNotFound(resourceName: "\(resourceName).\(resourceExt)")
        }
        return try loadSignatures(from: resolvedURL)
    }
}
