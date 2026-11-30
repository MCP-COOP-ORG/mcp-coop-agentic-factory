// ABOUTME: EngineSandbox/Boundary/ShadowWorkspaceDryRunService+GC.swift
// ROLE: Фоновая уборка осиротевших директорий теневых APFS-клонов ~/.mcp-coop/sandbox/shadow/<UUID> при старте.
// BOUNDARIES: Удаляет исключительно валидные UUID-каталоги внутри shadowWorkspacesRootURL, не затрагивая живые проекты.
// CONTEXT: Расширение ShadowWorkspaceDryRunService для гигиены диска в модуле EngineSandbox (Boundary).

package import Foundation

package extension ShadowWorkspaceDryRunService {
    /// Удаляет осиротевшие UUID-каталоги из `~/.mcp-coop/sandbox/shadow/`, оставшиеся после аварийных завершений.
    @discardableResult
    func cleanupOrphanedShadowWorkspaces(excludingIDs: Set<UUID> = []) -> Int {
        let rootURL = shadowWorkspacesRootURL
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: rootURL.path),
              let entries = try? fileManager.contentsOfDirectory(
                  at: rootURL,
                  includingPropertiesForKeys: [.isDirectoryKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return 0
        }

        var removedCount = 0
        for entryURL in entries {
            guard let dirID = UUID(uuidString: entryURL.lastPathComponent),
                  !excludingIDs.contains(dirID) else {
                continue
            }
            let values = try? entryURL.resourceValues(forKeys: [.isDirectoryKey])
            guard values?.isDirectory == true else { continue }
            if (try? fileManager.removeItem(at: entryURL)) != nil {
                removedCount += 1
            }
        }
        return removedCount
    }
}
