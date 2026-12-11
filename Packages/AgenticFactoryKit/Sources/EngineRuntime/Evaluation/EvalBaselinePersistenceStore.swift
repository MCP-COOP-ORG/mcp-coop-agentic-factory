// ABOUTME: EngineRuntime/Evaluation/EvalBaselinePersistenceStore.swift
// ROLE: Потокобезопасный актор хранения эталонного baseline-отчёта EvalRunReport в профиле пользователя.
// BOUNDARIES: Nonisolated actor; запись строго в ~/.mcp-coop/evals/<hash>/baseline.json с правами 0o700/0o600, 0 файлов в проекте.
// CONTEXT: Обеспечивает персистентное хранение baseline для локального A/B-сравнения в HarnessRegressionGuardService.

package import Domain
package import Foundation
import CommonFoundation
import EngineSandbox

/// Актор персистентного хранения `EvalRunReport` baseline в `~/.mcp-coop/evals/<project-hash>/baseline.json`.
package actor EvalBaselinePersistenceStore {
    private enum Tokens {
        static let mcpCoopDirectoryName = ".mcp-coop"
        static let evalsDirectoryName = "evals"
        static let baselineFileName = "baseline.json"
        static let globalProjectKey = "global"
    }

    private let evalsRootURL: URL

    /// Возвращает базовую директорию `<home>/.mcp-coop/evals` без создания папок внутри репозитория.
    private static func defaultEvalsRootURL(homeDirectoryURL: URL) -> URL {
        homeDirectoryURL
            .standardizedFileURL
            .appendingPathComponent(Tokens.mcpCoopDirectoryName, isDirectory: true)
            .appendingPathComponent(Tokens.evalsDirectoryName, isDirectory: true)
    }

    package init(homeDirectoryURL: URL) {
        self.evalsRootURL = Self.defaultEvalsRootURL(homeDirectoryURL: homeDirectoryURL)
    }

    /// Вычисляет канонический путь `baseline.json` для проекта или `"global"` при отсутствии корня проекта.
    package nonisolated func storageURL(for projectRootURL: URL?) -> URL {
        let projectKey: String = if let projectRootURL {
            SHA256Digest.hex(for: projectRootURL.resolvingSymlinksInPath().standardizedFileURL.path)
        } else {
            Tokens.globalProjectKey
        }
        return evalsRootURL
            .appendingPathComponent(projectKey, isDirectory: true)
            .appendingPathComponent(Tokens.baselineFileName, isDirectory: false)
    }

    /// Загружает сохранённый эталонный `EvalRunReport` для указанного проекта, если файл существует и валиден.
    package func loadBaseline(for projectRootURL: URL?) -> EvalRunReport? {
        let targetURL = storageURL(for: projectRootURL)
        guard let data = try? Data(contentsOf: targetURL) else {
            return nil
        }
        return try? Self.makeDecoder().decode(EvalRunReport.self, from: data)
    }

    /// Атомарно сохраняет `EvalRunReport` как baseline с POSIX-правами `0o700` для директории и `0o600` для файла.
    package func saveBaseline(_ report: EvalRunReport, for projectRootURL: URL?) throws {
        let targetURL = storageURL(for: projectRootURL)
        let directoryURL = targetURL.deletingLastPathComponent()
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions]
        )
        try? fileManager.setAttributes(
            [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions],
            ofItemAtPath: directoryURL.path
        )
        let data = try Self.makeEncoder().encode(report)
        try data.write(to: targetURL, options: .atomic)
        try fileManager.setAttributes(
            [.posixPermissions: SandboxTokens.ownerOnlyFilePermissions],
            ofItemAtPath: targetURL.path
        )
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
