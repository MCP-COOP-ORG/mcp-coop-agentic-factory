// ABOUTME: EngineSandboxTests/SandboxTestHelpers.swift
// ROLE: Переиспользуемые хелперы временных директорий и POSIX-прав для тестов EngineSandboxTests.
// BOUNDARIES: Только для тестового таргета EngineSandboxTests; без UI и глобального состояния.
// CONTEXT: Общие тестовые утилиты для проверки файловой изоляции и прав доступа.

import Foundation

enum SandboxTestHelpers {
    static func makeTempDir(prefix: String) throws -> URL {
        let rawURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rawURL, withIntermediateDirectories: true)
        return rawURL.resolvingSymlinksInPath()
    }

    static func posixMode(of url: URL) throws -> Int {
        let permissionMask = 0o777
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        return ((attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0) & permissionMask
    }
}
