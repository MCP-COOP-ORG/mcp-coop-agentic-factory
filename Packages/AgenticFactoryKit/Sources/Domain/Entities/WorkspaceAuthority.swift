// ABOUTME: Domain/Entities/WorkspaceAuthority.swift
// ROLE: Паспорт границ сессии агента (WorkspaceAuthority), режимы изоляции чекаута и рабочей области.
// BOUNDARIES: Запрещены профили Seatbelt, системные вызовы bpf и платформенные зависимости AppKit.
// CONTEXT: Паспорт полномочий сессии, определяющий доступный режим изоляции рабочего пространства и права.

package import Foundation

/// Режим привязки сессии агента к файловой системе (Scratch или папка проекта).
package enum WorkspaceMode: Sendable, Equatable, Hashable, Codable {
    case scratch(sessionID: UUID)
    case projectFolder(bookmarkData: Data?, displayPath: String)

    package var isScratch: Bool {
        switch self {
        case .scratch:
            true
        case .projectFolder:
            false
        }
    }
}

/// Режим работы сессии внутри папки проекта (Direct Checkout или изолированный Snapshot).
package enum WorkspaceIsolationMode: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case directCheckout
    case isolatedSnapshot
}

/// Контекст ветки и режима изоляции проектной рабочей области.
package struct WorkspaceCheckoutContext: Sendable, Equatable, Hashable, Codable {
    package var projectRootDirectoryPath: String
    package var baseBranchName: String?
    package var isGitRepository: Bool
    package var isolationMode: WorkspaceIsolationMode
    package var isolatedDirectoryPath: String?

    package init(
        projectRootDirectoryPath: String,
        baseBranchName: String? = nil,
        isGitRepository: Bool = false,
        isolationMode: WorkspaceIsolationMode = .directCheckout,
        isolatedDirectoryPath: String? = nil
    ) {
        self.projectRootDirectoryPath = projectRootDirectoryPath
        self.baseBranchName = baseBranchName
        self.isGitRepository = isGitRepository
        self.isolationMode = isolationMode
        self.isolatedDirectoryPath = isolatedDirectoryPath
    }
}

/// Неизменяемый паспорт полномочий и файловых границ сессии агента.
package struct WorkspaceAuthority: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let sessionID: UUID
    package let mode: WorkspaceMode
    package var rootDirectoryPath: String
    package let capabilities: WorkspaceCapability
    package var checkoutContext: WorkspaceCheckoutContext?
    package var isWorkspaceTrusted: Bool {
        didSet {
            if mode.isScratch, !isWorkspaceTrusted {
                isWorkspaceTrusted = true
            }
        }
    }

    package var id: UUID {
        sessionID
    }

    package var rootDirectoryURL: URL {
        URL(fileURLWithPath: rootDirectoryPath, isDirectory: true)
    }

    package var projectRootDirectoryPath: String {
        if let checkoutProjectPath = checkoutContext?.projectRootDirectoryPath, !checkoutProjectPath.isEmpty {
            return checkoutProjectPath
        }
        if case let .projectFolder(_, displayPath) = mode, !displayPath.isEmpty {
            return URL(fileURLWithPath: displayPath, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL
                .path
        }
        return rootDirectoryPath
    }

    package var projectRootDirectoryURL: URL {
        URL(fileURLWithPath: projectRootDirectoryPath, isDirectory: true)
    }

    package var projectFolderDisplayName: String {
        projectRootDirectoryURL.lastPathComponent
    }

    package var isIsolatedWorktreeActive: Bool {
        checkoutContext?.isolationMode == .isolatedSnapshot
    }

    /// Возвращает канонический корневой URL рабочей области для указанного изменённого файла.
    package func effectiveRootURL(for fileItem: AgentChangedFileItem) -> URL {
        if let customRoot = fileItem.workspaceRootPath, !customRoot.isEmpty {
            return URL(fileURLWithPath: customRoot, isDirectory: true)
                .resolvingSymlinksInPath()
                .standardizedFileURL
        }
        return rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
    }

    /// Создаёт производный паспорт полномочий с обновлённой корневой директорией.
    package func replacingRootDirectory(
        _ newRootURL: URL,
        preserveCheckoutContext: Bool = true
    ) -> WorkspaceAuthority {
        WorkspaceAuthority(
            sessionID: sessionID,
            mode: mode,
            rootDirectoryURL: newRootURL,
            capabilities: capabilities,
            checkoutContext: preserveCheckoutContext ? checkoutContext : nil,
            isWorkspaceTrusted: isWorkspaceTrusted
        )
    }

    /// Возвращает копию паспорта с обновлённым флагом доверия репозиторию.
    package func updatingWorkspaceTrust(_ isTrusted: Bool) -> WorkspaceAuthority {
        var updated = self
        updated.isWorkspaceTrusted = mode.isScratch ? true : isTrusted
        return updated
    }

    private enum CodingKeys: String, CodingKey {
        case sessionID
        case mode
        case rootDirectoryPath
        case capabilities
        case checkoutContext
        case isWorkspaceTrusted
    }

    package init(
        sessionID: UUID = UUID(),
        mode: WorkspaceMode,
        rootDirectoryURL: URL,
        capabilities: WorkspaceCapability? = nil,
        checkoutContext: WorkspaceCheckoutContext? = nil,
        isWorkspaceTrusted: Bool = true
    ) {
        self.sessionID = sessionID
        self.mode = mode
        self.rootDirectoryPath = rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        if let capabilities {
            self.capabilities = capabilities
        } else {
            self.capabilities = mode.isScratch
                ? .defaultScratchCapabilities
                : .defaultProjectCapabilities
        }
        self.checkoutContext = checkoutContext
        self.isWorkspaceTrusted = mode.isScratch ? true : isWorkspaceTrusted
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedMode = try container.decode(WorkspaceMode.self, forKey: .mode)
        self.sessionID = try container.decode(UUID.self, forKey: .sessionID)
        self.mode = decodedMode
        self.rootDirectoryPath = try container.decode(String.self, forKey: .rootDirectoryPath)
        self.capabilities = try container.decode(WorkspaceCapability.self, forKey: .capabilities)
        self.checkoutContext = try container.decodeIfPresent(WorkspaceCheckoutContext.self, forKey: .checkoutContext)
        let decodedTrust = try container.decodeIfPresent(Bool.self, forKey: .isWorkspaceTrusted) ?? true
        self.isWorkspaceTrusted = decodedMode.isScratch ? true : decodedTrust
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(sessionID, forKey: .sessionID)
        try container.encode(mode, forKey: .mode)
        try container.encode(rootDirectoryPath, forKey: .rootDirectoryPath)
        try container.encode(capabilities, forKey: .capabilities)
        try container.encodeIfPresent(checkoutContext, forKey: .checkoutContext)
        try container.encode(isWorkspaceTrusted, forKey: .isWorkspaceTrusted)
    }
}
