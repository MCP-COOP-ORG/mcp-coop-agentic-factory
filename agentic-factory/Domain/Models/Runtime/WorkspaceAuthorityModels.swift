//
//  WorkspaceAuthorityModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели полномочий рабочей области (WorkspaceAuthority): режим Scratch (0o700) vs папка проекта, гранулярные права (Capabilities), статус доверия репозиторию (Workspace Trust Gate), политика защищённых от перезаписи путей (Trust Handoff Protection CVE-2026-48124) и домашних учётных данных хоста (AC-1, AC-2, AC-3, AC-12, AC-13 / Clean Architecture / Sendable / Zero Magic)
//

import Foundation

// MARK: - Реестр защищённых путей рабочей области (AC-3: Trust Handoff Protection & AC-12: Host Credentials)

/// Каноническая политика защищённых путей внутри любой рабочей области (`Scratch` или `Project`).
/// Запись (`AccessIntent.write`) в эти пути из песочницы агента или хуков безусловно запрещена
/// для предотвращения атак класса `Trust Handoff` (`CVE-2026-48124`), когда агент перезаписывает
/// локальные хуки, конфигурацию Git или файлы секретов, исполняемые хостом вне песочницы.
nonisolated public enum ProtectedPathPolicy: Sendable {
    /// Разделитель компонентов POSIX-пути.
    public static let pathSeparator = "/"
    private static let pathSeparatorCharacter: Character = "/"
    /// Относительный путь к папке Git-хуков.
    public static let gitHooksSubpath = ".git/hooks"
    /// Относительный путь к файлу конфигурации Git.
    public static let gitConfigSubpath = ".git/config"
    /// Относительный путь к директории конфигурации агентов и кастомных хуков.
    public static let agentsDirectorySubpath = ".agents"
    /// Префикс файлов переменных окружения (`.env`, `.env.local`, `.env.production` и т.д.).
    public static let dotenvFilePrefix = ".env"
    /// Относительный путь к корневому индексу графа контекста для чтения при `SessionStart`.
    public static let contextIndexSubpath = ".context/index.md"
    /// Защищённая директория SSH-ключей.
    public static let sshDirectoryName = ".ssh"
    /// Защищённая директория AWS-ключей.
    public static let awsDirectoryName = ".aws"
    /// Защищённая директория ключей GPG (`.gnupg` — `AC-12`).
    public static let gnupgDirectoryName = ".gnupg"
    /// Защищённая директория конфигураций кластеров Kubernetes (`.kube` — `AC-12`).
    public static let kubeDirectoryName = ".kube"
    /// Защищённый подпуть учётных данных Google Cloud SDK (`.config/gcloud` — `AC-12`).
    public static let gcloudConfigSubpath = ".config/gcloud"
    /// Защищённый файл токенов реестра npm (`.npmrc` — `AC-12`).
    public static let npmrcFileName = ".npmrc"
    /// Защищённый файл сетевых учётных данных POSIX/curl/git (`.netrc` — `AC-12`).
    public static let netrcFileName = ".netrc"
    /// Защищённый подпуть связок ключей macOS (`Library/Keychains` — `AC-12`).
    public static let keychainsSubpath = "Library/Keychains"
    /// Единый упорядоченный реестр домашних подпутей секретов хоста (`~/...`), закрытых на чтение и запись во всех профилях Seatbelt (`AC-12` / `OWASP ASI05`).
    public static let hostCredentialHomeSubpaths: [String] = [
        sshDirectoryName,
        awsDirectoryName,
        gnupgDirectoryName,
        kubeDirectoryName,
        gcloudConfigSubpath,
        npmrcFileName,
        netrcFileName,
        keychainsSubpath
    ]
    /// Предвычисленные последовательности компонентов в нижнем регистре из `hostCredentialHomeSubpaths` для `100% DRY` фильтрации вложений.
    private static let lowercasedHostCredentialComponentSequences: [[String]] = hostCredentialHomeSubpaths.map { subpath in
        subpath
            .split(separator: pathSeparatorCharacter)
            .map { $0.lowercased() }
    }
    /// Имя служебной директории Git.
    public static let gitDirectoryName = ".git"
    /// Защищённые дочерние элементы внутри `.git/`.
    public static let protectedGitChildNames: Set<String> = [
        "config",
        "hooks",
        "credentials"
    ]
    /// Запрещённые расширения приватных криптографических ключей и сертификатов (`AC-4`).
    public static let blockedSecretFileExtensions: Set<String> = [
        "pem",
        "key",
        "p12",
        "pfx",
        "keystore",
        "jks"
    ]
    /// Запрещённые префиксы имён файлов SSH/крипто-ключей (`AC-4`).
    public static let blockedSecretFileNamePrefixes: [String] = [
        "id_rsa",
        "id_ed25519",
        "id_ecdsa",
        "id_dsa"
    ]

    /// Полный упорядоченный список защищённых относительных подпутей, закрытых от модификации из песочницы.
    public static let protectedRelativeSubpaths: [String] = [
        gitHooksSubpath,
        gitConfigSubpath,
        agentsDirectorySubpath,
        dotenvFilePrefix
    ]

    /// Проверяет, попадает ли нормализованный относительный путь внутри рабочей области под запрет записи (`AC-3`).
    public static func isWriteProtected(relativePath: String) -> Bool {
        let trimmed = relativePath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: pathSeparator))
        guard !trimmed.isEmpty else {
            return false
        }

        let components = trimmed.split(separator: pathSeparatorCharacter).map(String.init)
        if let first = components.first {
            if first == agentsDirectorySubpath || first.hasPrefix(dotenvFilePrefix) {
                return true
            }
        }
        if let last = components.last, last.hasPrefix(dotenvFilePrefix) {
            return true
        }
        if trimmed == gitHooksSubpath || trimmed.hasPrefix("\(gitHooksSubpath)\(pathSeparator)") {
            return true
        }
        if trimmed == gitConfigSubpath || trimmed.hasPrefix("\(gitConfigSubpath)\(pathSeparator)") {
            return true
        }
        return false
    }

    /// Проверяет, является ли прикрепляемый через `+ Add Context` или инжестируемый файл секретом либо защищённым системным путём (`AC-4`, `AC-12`).
    /// Блокирует `.env*`, все подпути `hostCredentialHomeSubpaths` (`.ssh`, `.aws`, `.gnupg`, `.kube`, `.config/gcloud`, `.npmrc`, `.netrc`, `Library/Keychains`),
    /// `.git/config`, `.git/hooks/*`, `id_rsa*`, `id_ed25519*` и расширения `*.pem`, `*.key`, `*.p12`, `*.pfx`.
    public static func isSecretOrProtectedAttachment(url: URL, relativePath: String? = nil) -> Bool {
        if let relativePath, isWriteProtected(relativePath: relativePath) {
            return true
        }

        let standardizedPath = url.standardizedFileURL.path
        let lowercasedComponents = standardizedPath
            .split(separator: pathSeparatorCharacter)
            .map { $0.lowercased() }

        if lowercasedHostCredentialComponentSequences.contains(where: {
            containsComponentSequence($0, in: lowercasedComponents)
        }) {
            return true
        }

        for (index, component) in lowercasedComponents.enumerated() where component == gitDirectoryName {
            let nextIndex = index + 1
            if nextIndex < lowercasedComponents.count {
                let gitChild = lowercasedComponents[nextIndex]
                if protectedGitChildNames.contains(gitChild) {
                    return true
                }
            }
        }

        let rawFileName = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if rawFileName.hasPrefix(dotenvFilePrefix) {
            return true
        }
        if blockedSecretFileNamePrefixes.contains(where: { rawFileName.hasPrefix($0) }) {
            return true
        }

        let ext = url.pathExtension.lowercased()
        if blockedSecretFileExtensions.contains(ext) {
            return true
        }
        return false
    }

    /// Проверяет вхождение непрерывной последовательности сегментов пути `sequence` в массив `components` (`100% DRY`).
    private static func containsComponentSequence(_ sequence: [String], in components: [String]) -> Bool {
        guard !sequence.isEmpty, components.count >= sequence.count else {
            return false
        }
        let maxStartIndex = components.count - sequence.count
        for startIndex in 0...maxStartIndex {
            if components[startIndex..<(startIndex + sequence.count)].elementsEqual(sequence) {
                return true
            }
        }
        return false
    }
}

// MARK: - Намерение доступа к файловой системе (Access Intent)

/// Семантическое намерение обращения к пути внутри рабочей области (`AC-2`, `AC-3`).
nonisolated public enum WorkspaceAccessIntent: String, Sendable, Equatable, Hashable, Codable {
    /// Только чтение файла или метаданных (разрешено внутри `workspaceRootURL`).
    case read
    /// Создание, изменение или удаление файла (блокируется для путей из `ProtectedPathPolicy`).
    case write
    /// Запуск исполняемого файла или скрипта.
    case execute
}

// MARK: - Гранулярные полномочия сессии (Capabilities)

/// Набор разрешённых операций (`Capabilities`) для конкретной сессии агента (`Zero-Trust Authority`).
nonisolated public struct WorkspaceCapability: OptionSet, Sendable, Equatable, Hashable, Codable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// Право чтения файлов внутри канонического корня рабочей области.
    public static let readWorkspace = WorkspaceCapability(rawValue: 1 << 0)
    /// Право записи в незащищённые пути рабочей области.
    public static let writeWorkspace = WorkspaceCapability(rawValue: 1 << 1)
    /// Право создания изолированного `git worktree` или APFS CoW-снапшота для субагентов (`AC-4`).
    public static let createWorktree = WorkspaceCapability(rawValue: 1 << 2)
    /// Право исполнения верифицированных хуков внутри песочницы (`AC-9`).
    public static let executeSandboxedHook = WorkspaceCapability(rawValue: 1 << 3)
    /// Право исполнения изолированных инструментов внутри песочницы.
    public static let executeSandboxedTool = WorkspaceCapability(rawValue: 1 << 4)

    /// Стандартный набор прав для изолированной `Scratch`-сессии («Разговор вне папок»).
    public static let defaultScratchCapabilities: WorkspaceCapability = [
        .readWorkspace,
        .writeWorkspace,
        .executeSandboxedHook,
        .executeSandboxedTool
    ]

    /// Стандартный набор прав для открытой папки проекта.
    public static let defaultProjectCapabilities: WorkspaceCapability = [
        .readWorkspace,
        .writeWorkspace,
        .createWorktree,
        .executeSandboxedHook,
        .executeSandboxedTool
    ]
}

// MARK: - Режим физической привязки рабочей области (AC-1: Scratch vs Project)

/// Режим привязки сессии агента к файловой системе (`AC-1`).
nonisolated public enum WorkspaceMode: Sendable, Equatable, Hashable, Codable {
    /// Изолированная эфемерная папка разговора «вне проекта» (`Application Support/MCPCoop/Scratch/<sessionID>` с правами `0o700`).
    case scratch(sessionID: UUID)
    /// Папка реального проекта, выбранная пользователем (с опциональными данными `Security-Scoped Bookmark`).
    case projectFolder(bookmarkData: Data?, displayPath: String)

    /// Является ли рабочая область эфемерным `Scratch`-контейнером вне папок проекта.
    public var isScratch: Bool {
        switch self {
        case .scratch:
            return true
        case .projectFolder:
            return false
        }
    }
}

// MARK: - Режим изоляции чекаута проекта (AC-2, AC-3: Direct Checkout vs Work in a New Worktree)

/// Режим работы сессии внутри папки проекта (`Direct Checkout` или изолированный `Worktree` / `APFS Snapshot` — `AC-2`, `AC-3`).
nonisolated public enum WorkspaceIsolationMode: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    /// Работа напрямую в основном чекауте папки проекта (`main` и т.д.).
    case directCheckout
    /// Работа в изолированном `git worktree` или APFS Copy-on-Write снапшоте (`Keeps your checkout untouched`).
    case isolatedSnapshot
}

/// Контекст ветки и режима изоляции проектной рабочей области (`AC-2`, `AC-3`).
nonisolated public struct WorkspaceCheckoutContext: Sendable, Equatable, Hashable, Codable {
    /// Канонический POSIX-путь к исходной папке проекта пользователя.
    public var projectRootDirectoryPath: String
    /// Имя активной Git-ветки основного чекаута (например, `main`), либо `nil` для папок без Git.
    public var baseBranchName: String?
    /// Признак того, что проект является Git-репозиторием.
    public var isGitRepository: Bool
    /// Выбранный режим изоляции (`.directCheckout` или `.isolatedSnapshot`).
    public var isolationMode: WorkspaceIsolationMode
    /// Канонический путь к изолированному `git worktree` / APFS-снапшоту в `~/.mcp-coop/sandbox/worktrees/`, если он создан.
    public var isolatedDirectoryPath: String?

    public init(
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

// MARK: - Паспорт полномочий рабочей области (Workspace Authority)

/// Неизменяемый криптографически/типизированно зафиксированный паспорт границ сессии (`WorkspaceAuthority`).
/// Передаётся во все слои песочницы (`PathCanonicalizer`, `SeatbeltProfileBuilder`, `AgentKernel`)
/// как единственный источник правды о том, к какой директории и с какими правами допущена сессия.
nonisolated public struct WorkspaceAuthority: Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Уникальный идентификатор сессии разговора (`ConversationUUID`).
    public let sessionID: UUID
    /// Режим рабочей области (`.scratch` или `.projectFolder`).
    public let mode: WorkspaceMode
    /// Канонический путь к активной корневой директории сессии на диске (исходный чекаут, изолированный `worktree` или `Scratch`).
    public var rootDirectoryPath: String
    /// Разрешённые возможности (`Capabilities`) в рамках данной сессии.
    public let capabilities: WorkspaceCapability
    /// Опциональный контекст ветки и изоляции (`Direct Checkout` vs `Work in a New Worktree` — `AC-2`, `AC-3`).
    public var checkoutContext: WorkspaceCheckoutContext?
    /// Признак явного доверия рабочей области для загрузки локального харнеса репозитория (`Scratch` всегда доверен внутри `0o700` контейнера — `AC-13`).
    public var isWorkspaceTrusted: Bool {
        didSet {
            if mode.isScratch && !isWorkspaceTrusted {
                isWorkspaceTrusted = true
            }
        }
    }

    public var id: UUID { sessionID }

    /// URL активной корневой директории рабочей области.
    public var rootDirectoryURL: URL {
        URL(fileURLWithPath: rootDirectoryPath, isDirectory: true)
    }

    /// Канонический путь к базовой папке проекта (даже когда `rootDirectoryPath` переключён на изолированный `worktree`).
    public var projectRootDirectoryPath: String {
        if let checkoutProjectPath = checkoutContext?.projectRootDirectoryPath, !checkoutProjectPath.isEmpty {
            return checkoutProjectPath
        }
        if case let .projectFolder(_, displayPath) = mode, !displayPath.isEmpty {
            return URL(fileURLWithPath: displayPath, isDirectory: true).resolvingSymlinksInPath().standardizedFileURL.path
        }
        return rootDirectoryPath
    }

    /// URL базовой папки проекта.
    public var projectRootDirectoryURL: URL {
        URL(fileURLWithPath: projectRootDirectoryPath, isDirectory: true)
    }

    /// Отображаемое имя папки проекта (последний компонент пути).
    public var projectFolderDisplayName: String {
        projectRootDirectoryURL.lastPathComponent
    }

    /// Активен ли сейчас изолированный режим (`Work in a New Worktree` / `APFS Snapshot`).
    public var isIsolatedWorktreeActive: Bool {
        checkoutContext?.isolationMode == .isolatedSnapshot
    }

    /// Возвращает канонический корневой `URL` рабочей области для указанного файла (`fileItem.workspaceRootPath` с фоллбэком на `rootDirectoryURL`, `100% DRY`).
    public func effectiveRootURL(for fileItem: AgentChangedFileItem) -> URL {
        if let customRoot = fileItem.workspaceRootPath, !customRoot.isEmpty {
            return URL(fileURLWithPath: customRoot, isDirectory: true)
                .resolvingSymlinksInPath()
                .standardizedFileURL
        }
        return rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
    }

    /// Создаёт производный паспорт полномочий с обновлённой корневой директорией `newRootURL`, сохраняя статус `isWorkspaceTrusted` (`100% DRY`).
    public func replacingRootDirectory(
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

    /// Возвращает копию паспорта полномочий с обновлённым флагом доверия репозиторию (`Scratch`-контейнер всегда остаётся доверенным — `AC-13`).
    public func updatingWorkspaceTrust(_ isTrusted: Bool) -> WorkspaceAuthority {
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

    public init(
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

    public init(from decoder: Decoder) throws {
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
}

// MARK: - Паспорт подключённого проекта в ~/.mcp-coop/config/projects/<id>.json

/// Персистентная модель конфигурации подключённого проекта в `~/.mcp-coop/config/projects/<id>.json`
/// по отраслевому стандарту CLI/IDE-агентов (`id`, `name`, `folderURI`, `capabilities`, `isWorkspaceOnly`, `isTrusted`).
nonisolated public struct ProjectResourceConfig: Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Уникальный идентификатор записи проекта (совпадает с именем `<id>.json`).
    public let id: UUID
    /// Отображаемое имя папки проекта.
    public var name: String
    /// Канонический `file://` URI корневой папки проекта.
    public var folderURI: String
    /// Канонический POSIX-путь к корневой папке проекта.
    public var rootDirectoryPath: String
    /// Выданные проекту полномочия (`Capabilities`).
    public var capabilities: WorkspaceCapability
    /// Флаг ограничения работы строго внутри рабочей области проекта.
    public var isWorkspaceOnly: Bool
    /// Явное согласие пользователя доверять локальному харнесу репозитория (`AGENTS.md`, `SKILL.md`, `hooks.json`, `.mcp.json` — `AC-13`).
    public var isTrusted: Bool
    /// Белый список разрешённых исходящих сетевых доменов проекта в нормализованном `lowercase` виде (`SDD con-runtime-local-permissions AC-7`).
    public var allowedNetworkDomains: [String]
    /// Временная метка последнего обновления записи.
    public var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case folderURI
        case rootDirectoryPath
        case capabilities
        case isWorkspaceOnly
        case isTrusted
        case allowedNetworkDomains
        case updatedAt
    }

    public init(
        id: UUID = UUID(),
        name: String? = nil,
        rootDirectoryURL: URL,
        capabilities: WorkspaceCapability = .defaultProjectCapabilities,
        isWorkspaceOnly: Bool = true,
        isTrusted: Bool = false,
        allowedNetworkDomains: [String] = [],
        updatedAt: Date = Date()
    ) {
        let canonicalURL = rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        self.id = id
        self.name = name ?? canonicalURL.lastPathComponent
        self.folderURI = canonicalURL.absoluteString
        self.rootDirectoryPath = canonicalURL.path
        self.capabilities = capabilities
        self.isWorkspaceOnly = isWorkspaceOnly
        self.isTrusted = isTrusted
        self.allowedNetworkDomains = LocalPermissionTokens.normalizeDomainList(allowedNetworkDomains)
        self.updatedAt = updatedAt
    }

    /// Обратно-совместимая десериализация JSON: проекты без поля `isTrusted` по умолчанию считаются недоверенными (`false` — `AC-13`),
    /// а проекты без `allowedNetworkDomains` получают пустой список доменов `[]` (`AC-7`).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.folderURI = try container.decode(String.self, forKey: .folderURI)
        self.rootDirectoryPath = try container.decode(String.self, forKey: .rootDirectoryPath)
        self.capabilities = try container.decode(WorkspaceCapability.self, forKey: .capabilities)
        self.isWorkspaceOnly = try container.decode(Bool.self, forKey: .isWorkspaceOnly)
        self.isTrusted = try container.decodeIfPresent(Bool.self, forKey: .isTrusted) ?? false
        let decodedDomains = try container.decodeIfPresent([String].self, forKey: .allowedNetworkDomains) ?? []
        self.allowedNetworkDomains = LocalPermissionTokens.normalizeDomainList(decodedDomains)
        self.updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}
