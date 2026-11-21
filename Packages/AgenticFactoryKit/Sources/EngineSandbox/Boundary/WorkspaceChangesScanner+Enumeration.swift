// ABOUTME: EngineSandbox/Boundary/WorkspaceChangesScanner+Enumeration.swift
// ROLE: Безопасное рекурсивное перечисление и канонизация файлов в не-Git рабочей области с защитой от symlink-побега.
// BOUNDARIES: Запрещены Git-команды и UI-зависимости; все пути проверяются через PathCanonicalizer и ProtectedPathPolicy.
// CONTEXT: Выделяет логику обхода файлового дерева и валидации символических ссылок из WorkspaceChangesScanner.

import Domain
import Foundation

extension WorkspaceChangesScanner {
    func enumerateValidatedRelativeFiles(
        in rootURL: URL,
        authority: WorkspaceAuthority
    ) -> (files: [String: URL], warnings: [WorkspaceChangeSecurityWarning]) {
        let fileManager = FileManager.default
        let resourceKeys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]
        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: resourceKeys,
            options: []
        ) else {
            return ([:], [])
        }

        var files: [String: URL] = [:]
        var warnings: [WorkspaceChangeSecurityWarning] = []
        let rootPrefix = rootURL.path.hasSuffix(SandboxTokens.pathSeparator)
            ? rootURL.path
            : "\(rootURL.path)\(SandboxTokens.pathSeparator)"

        for case let itemURL as URL in enumerator {
            let standardizedItemPath = itemURL.standardizedFileURL.path
            guard standardizedItemPath.hasPrefix(rootPrefix) else { continue }
            let relativePath = String(standardizedItemPath.dropFirst(rootPrefix.count))
            guard !relativePath.isEmpty else { continue }

            if GitStatusOutputParser.shouldSkipInternalEntry(relativePath: relativePath) {
                enumerator.skipDescendants()
                continue
            }

            guard isRegularOrSymlinkItem(itemURL, resourceKeys: resourceKeys, fileManager: fileManager) else {
                continue
            }

            if ProtectedPathPolicy.isWriteProtected(relativePath: relativePath) {
                warnings.append(.protectedPathModified(relativePath: relativePath))
            }

            if let validatedURL = validateEnumeratedFile(
                itemURL: itemURL,
                authority: authority,
                fileManager: fileManager,
                warnings: &warnings
            ) {
                files[relativePath] = validatedURL
            }
        }

        return (files, warnings)
    }

    func isRegularOrSymlinkItem(
        _ itemURL: URL,
        resourceKeys: [URLResourceKey],
        fileManager: FileManager
    ) -> Bool {
        let values = try? itemURL.resourceValues(forKeys: Set(resourceKeys))
        let isSymlink = (values?.isSymbolicLink == true)
            || ((try? fileManager.destinationOfSymbolicLink(atPath: itemURL.path)) != nil)
        let isDirectory = values?.isDirectory ?? false
        let isRegularFile = values?.isRegularFile ?? false
        if isDirectory, !isSymlink {
            return false
        }
        return isRegularFile || isSymlink
    }

    func validateEnumeratedFile(
        itemURL: URL,
        authority: WorkspaceAuthority,
        fileManager: FileManager,
        warnings: inout [WorkspaceChangeSecurityWarning]
    ) -> URL? {
        do {
            let validatedURL = try canonicalizer.validatePath(itemURL, intent: .read, authority: authority)
            var isTargetDirectory: ObjCBool = false
            // Передача локального ObjCBool по адресу валидна на время синхронного вызова fileExists.
            if unsafe fileManager.fileExists(atPath: validatedURL.path, isDirectory: &isTargetDirectory),
               !isTargetDirectory.boolValue {
                return validatedURL
            }
        } catch let .symlinkEscapeDetected(symlinkPath, _) {
            warnings.append(.symlinkEscapeBlocked(path: symlinkPath))
        } catch let .pathOutsideBoundary(outsidePath, _) {
            warnings.append(.symlinkEscapeBlocked(path: outsidePath))
        } catch {
            return nil
        }
        return nil
    }
}
