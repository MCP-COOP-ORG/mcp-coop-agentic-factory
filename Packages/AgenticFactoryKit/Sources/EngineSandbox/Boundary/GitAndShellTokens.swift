// ABOUTME: EngineSandbox/Boundary/GitAndShellTokens.swift
// ROLE: Аргументы стерильного /usr/bin/git, парсер unified diff, правила лексера/рисков shell и wire-константы loopback-прокси.
// BOUNDARIES: nonisolated; запрещены запуск процессов git/shell, сетевые сокеты и дублирование модификатора package внутри расширения.
// CONTEXT: Расширяет SandboxTokens единым каталогом констант для SafeGitCommandRunner, ShellCommandRiskAnalyzer и SandboxEgressProxyService.

package import Foundation

package extension SandboxTokens {
    // MARK: - Стерильные аргументы и ключи окружения /usr/bin/git

    static let gitBinaryPath = "/usr/bin/git"
    static let gitDirectoryName = ".git"
    static let globalGitConfigFileName = ".gitconfig"
    static let xdgGitConfigSubpath = ".config/git/config"
    static let envKeyGitTerminalPrompt = "GIT_TERMINAL_PROMPT"
    static let envKeyGitConfigNoSystem = "GIT_CONFIG_NOSYSTEM"
    static let envKeyGitAuthorName = "GIT_AUTHOR_NAME"
    static let envKeyGitAuthorEmail = "GIT_AUTHOR_EMAIL"
    static let envKeyGitCommitterName = "GIT_COMMITTER_NAME"
    static let envKeyGitCommitterEmail = "GIT_COMMITTER_EMAIL"
    static let gitDisabledFlagValue = "0"
    static let gitEnabledFlagValue = "1"
    static let gitFlagNoOptionalLocks = "--no-optional-locks"
    static let gitFlagConfigOverride = "-c"
    static let gitConfigDisableFSMonitor = "core.fsmonitor=false"
    static let gitConfigDisableExternalDiff = "diff.external="
    static let gitConfigCatPager = "core.pager=cat"
    static let gitConfigDisableHooksPath = "core.hooksPath=/dev/null"
    static let gitConfigDisableGitProxy = "core.gitProxy=none"
    static let gitConfigDisableCredentialHelper = "credential.helper="
    static let gitConfigDisableSSHCommand = "core.sshCommand=false"
    static let gitConfigFileName = "config"
    static let gitWorktreeFilePrefix = "gitdir:"
    static let gitCommonDirFileName = "commondir"
    static let gitFilterSectionLowerPrefix = "[filter \""
    static let gitFilterDriverPrefix = "filter."
    static let gitFilterCleanSuffix = ".clean="
    static let gitFilterSmudgeSuffix = ".smudge="
    static let gitFilterProcessSuffix = ".process="
    static let gitFilterRequiredFalseSuffix = ".required=false"
    static let gitFlagRepositoryPath = "-C"
    static let gitSubcommandWorktree = "worktree"
    static let gitWorktreeActionAdd = "add"
    static let gitWorktreeActionRemove = "remove"
    static let gitWorktreeActionPrune = "prune"
    static let gitWorktreeFlagDetach = "--detach"
    static let gitWorktreeFlagForce = "--force"
    static let gitSubcommandRevParse = "rev-parse"
    static let gitFlagAbbrevRef = "--abbrev-ref"
    static let gitSubcommandSymbolicRef = "symbolic-ref"
    static let gitFlagShortRef = "--short"
    static let gitHeadRefLiteral = "HEAD"
    static let gitFallbackDefaultBranchName = "main"
    static let gitSubcommandStatus = "status"
    static let gitFlagPorcelainV1 = "--porcelain=v1"
    static let gitFlagNullTerminated = "-z"
    static let gitFlagUntrackedAll = "-uall"
    static let gitSubcommandDiff = "diff"
    static let gitSubcommandShow = "show"
    static let gitSubcommandCheckout = "checkout"
    static let gitSubcommandRm = "rm"
    static let gitFlagNumstat = "--numstat"
    static let gitFlagCached = "--cached"
    static let gitFlagForceShort = "-f"
    static let gitFlagIgnoreUnmatch = "--ignore-unmatch"
    static let gitFlagUnifiedZero = "--unified=0"
    static let gitPathspecSeparator = "--"
    static let gitRevisionSeparator = ":"
    static let gitIndexObjectPrefix = ":"
    static let gitUnifiedHunkHeaderPrefix = "@@"
    static let gitUnifiedOldRangePrefix: Character = "-"
    static let gitUnifiedNewRangePrefix: Character = "+"
    static let gitUnifiedRangeCountSeparator: Character = ","
    static let newlineCharacter: Character = "\n"
    static let carriageReturnCharacter: Character = "\r"
    static let spaceCharacter: Character = " "
    static let gitBinaryNumstatMarker = "-"
    static let gitStatusUntrackedCode = "??"
    static let gitStatusIgnoredCode = "!!"
    static let gitStatusAddedChar: Character = "A"
    static let gitStatusDeletedChar: Character = "D"
    static let gitStatusRenamedChar: Character = "R"
    static let gitStatusCopiedChar: Character = "C"
    static let gitPorcelainEntryMinLength: Int = 3
    static let gitPorcelainPathOffset: Int = 3
    static let gitNumstatColumnsCount: Int = 3
    static let gitSubcommandLog = "log"
    static let gitSubcommandForEachRef = "for-each-ref"
    static let gitRefsHeadsPrefix = "refs/heads"
    static let gitFlagShortBranchFormat = "--format=%(refname:short)"
    static let gitDoubleDotRangeToken = ".."
    static let gitFlagSymbolicFullName = "--symbolic-full-name"
    static let gitFlagVerify = "--verify"
    static let gitFlagNot = "--not"
    static let gitFlagRemotes = "--remotes"
    static let gitFlagCountOne = "--count=1"
    static let gitRefsRemotesPrefix = "refs/remotes"
    static let gitUpstreamRefExpression = "@{u}"
    static let gitUpstreamRangeToHead = "@{u}..HEAD"
    static let gitUnpushedCommitsMaxCountFlag = "--max-count=50"
    static let gitUnpushedLogFormatFlag = "--format=%x1e%H%x1f%h%x1f%ct%x1f%s"
    static let gitLogRecordSeparator: Character = "\u{001E}"
    static let gitLogFieldSeparator: Character = "\u{001F}"
    static let gitLogHeaderFieldsCount: Int = 4
    static let gitSubcommandPush = "push"
    static let gitFlagPorcelain = "--porcelain"
    static let gitFlagSetUpstream = "--set-upstream"
    static let gitDefaultRemoteOrigin = "origin"
    static let gitDisallowedOptionPrefix = "-"
    static let gitConfigProtocolAllowUser = "protocol.allow=user"
    static let gitConfigSafeBatchSSHCommand = "core.sshCommand=/usr/bin/ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new"
    static let envKeySSHAuthSock = "SSH_AUTH_SOCK"
    static let snapshotNameSeparator = "-"

    // MARK: - Константы лексера/анализатора риска shell и loopback-прокси

    enum ShellInspection: Sendable {
        package static let maxUnwrapDepth: Int = 8
        package static let safeReadOnlyBinaries: Set<String> = [
            "ls", "pwd", "cat", "head", "tail", "wc", "stat", "grep", "which", "uname", "echo", "true", "false"
        ]
        package static let ripgrepBinary = "rg"
        package static let ripgrepPreprocessorFlag = "--pre"
        package static let ripgrepPreprocessorEqualsPrefix = "--pre="
        package static let ripgrepPreprocessorGlobFlag = "--pre-glob"
        package static let ripgrepPreprocessorGlobEqualsPrefix = "--pre-glob="
        package static let shellInterpreters: Set<String> = ["sh", "bash", "zsh", "dash", "ksh", "fish"]
        package static let remotePipeSinks: Set<String> = [
            "sh", "bash", "zsh", "dash", "ksh", "fish", "eval", "python", "python3", "ruby", "perl", "node", "osascript"
        ]
        package static let networkFetchers: Set<String> = ["curl", "wget", "fetch", "nc", "ncat"]
        package static let criticalSystemBinaries: Set<String> = [
            "sudo", "su", "doas", "chown", "mkfs", "dd", "diskutil", "launchctl", "killall",
            "reboot", "shutdown", "halt", "csrutil", "spctl", "security"
        ]
        package static let safeSystemExecPrefixes: [String] = [
            "/usr/bin/", "/bin/", "/usr/sbin/", "/sbin/", "/opt/homebrew/bin/",
            "/usr/local/bin/", "/Library/Developer/CommandLineTools/usr/bin/"
        ]
        package static let allowedDevPseudoPaths: Set<String> = ["/dev/null", "/dev/stdout", "/dev/stderr", "/dev/fd"]
        package static let dangerousEnvPrefixes: [String] = [
            "DYLD_", "LD_", "GIT_SSH_COMMAND", "GIT_PAGER", "GIT_EXTERNAL_DIFF",
            "GIT_EXEC_PATH", "GIT_CONFIG", "PATH=", "IFS=", "BASH_ENV=", "ENV="
        ]
        package static let envMutationFlagsWithArgument: Set<String> = [
            "-u", "--unset", "-C", "--chdir", "-S", "--split-string", "-P"
        ]
        package static let findForbiddenFlags: Set<String> = [
            "-delete",
            "-exec",
            "-execdir",
            "-ok",
            "-okdir",
            "-fprint",
            "-fprintf",
            "-fls"
        ]
        package static let gitSafeSubcommands: Set<String> = ["status", "diff", "log", "show"]
        package static let gitBranchMutatingFlags: Set<String> = [
            "-d", "-D", "--delete", "-m", "-M", "--move", "-c", "-C", "--copy", "-u", "--set-upstream-to", "-f",
            "--force"
        ]
        package static let dangerousRootTargets: Set<String> = [
            "/", "/*", ".", "./", "..", "*", "./*", "~", "$HOME", "${HOME}", "$PWD", "${PWD}"
        ]
        package static let xargsValuedFlags: Set<String> = ["-I", "-J", "-L", "-n", "-P", "-s", "-E", "-d", "-a"]
    }

    enum EgressProxy: Sendable {
        private static let crByte: UInt8 = 0x0D
        private static let lfByte: UInt8 = 0x0A
        package static let queueLabel = "com.mcp-coop.agentic-factory.egress-proxy"
        package static let headerTerminator = Data([crByte, lfByte, crByte, lfByte])
        package static let crlf = "\r\n"
        package static let maxHeaderBytes: Int = 65536
        package static let relayChunkBytes: Int = 65536
        package static let authTokenEntropyBytes: Int = 32
        package static let authTokenHexLength: Int = 32
        package static let connectMethod = "CONNECT"
        package static let httpSchemeLower = "http"
        package static let defaultHTTPPort: UInt16 = 80
        package static let defaultHTTPSPort: UInt16 = 443
        package static let proxyAuthHeaderLower = "proxy-authorization"
        package static let proxyConnectionHeaderLower = "proxy-connection"
        package static let hostHeaderLower = "host"
        package static let basicPrefixLower = "basic "
        package static let response200Established = Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8)
        package static let response400BadRequest = Data("HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"
            .utf8)
        package static let response403Forbidden = Data("HTTP/1.1 403 Forbidden\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"
            .utf8)
        package static let response407AuthRequired = Data(
            "HTTP/1.1 407 Proxy Authentication Required\r\nProxy-Authenticate: Basic realm=\"MCP Coop Sandbox Proxy\"\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"
                .utf8
        )
        package static let response502BadGateway = Data("HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"
            .utf8)
    }

    // MARK: - Инспектор текстовых файлов и парсер Git Unified Diff

    /// Результат безопасной проверки и построчного чтения файла рабочей области (`<= 1 MB`, детекция бинарности по
    /// `NUL`-байту).
    struct TextFileInspectionResult: Sendable, Equatable {
        package let lines: [String]
        package let isBinary: Bool

        package static let empty = TextFileInspectionResult(lines: [], isBinary: false)
        package static let binary = TextFileInspectionResult(lines: [], isBinary: true)

        package init(lines: [String], isBinary: Bool) {
            self.lines = lines
            self.isBinary = isBinary
        }
    }

    /// Безопасно проверяет и читает текстовый файл с диска (`<= 1 MB`, проверка первых `8 KB` на `0x00`).
    static func inspectTextFile(at fileURL: URL) -> TextFileInspectionResult {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let fileSize = (attributes[.size] as? NSNumber)?.intValue,
              fileSize >= 0 else {
            return .empty
        }
        if fileSize == 0 {
            return .empty
        }
        guard fileSize <= maxDiffableFileBytes,
              let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else {
            return .binary
        }
        return inspectRawTextData(data)
    }

    /// Проверяет сырые байты файла или `git show` на бинарность и разбивает UTF-8 текст на массив строк.
    static func inspectRawTextData(_ data: Data) -> TextFileInspectionResult {
        guard !data.isEmpty else {
            return .empty
        }
        guard data.count <= maxDiffableFileBytes else {
            return .binary
        }
        let sampleLength = min(data.count, binaryCheckSampleBytes)
        if data.prefix(sampleLength).contains(nulByte) {
            return .binary
        }
        return TextFileInspectionResult(
            lines: splitNormalizedLines(from: data),
            isBinary: false
        )
    }

    /// Разбивает UTF-8 данные на массив строк с нормализацией `\r\n` и удалением завершающего перевода строки.
    static func splitNormalizedLines(from data: Data) -> [String] {
        guard !data.isEmpty else {
            return []
        }
        var text = String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: EgressProxy.crlf, with: String(newlineCharacter))
            .replacingOccurrences(of: String(carriageReturnCharacter), with: String(newlineCharacter))
        if text.last == newlineCharacter {
            text.removeLast()
        }
        guard !text.isEmpty else {
            return [""]
        }
        return text
            .split(separator: newlineCharacter, omittingEmptySubsequences: false)
            .map(String.init)
    }

    private enum UnifiedDiffTokens {
        static let minHeaderTokensCount = 3
        static let rangePartsWithCount = 2
    }

    /// Парсит вывод `git diff --unified=0` и возвращает 1-based множества удалённых и добавленных строк.
    static func parseGitUnifiedZeroLineNumbers(
        from rawDiffUTF8: String
    ) -> (removedOld: Set<Int>, insertedNew: Set<Int>) {
        var removedOld = Set<Int>()
        var insertedNew = Set<Int>()

        for rawLine in rawDiffUTF8.split(separator: newlineCharacter, omittingEmptySubsequences: true) {
            guard rawLine.hasPrefix(gitUnifiedHunkHeaderPrefix) else { continue }
            let tokens = rawLine.split(separator: spaceCharacter, omittingEmptySubsequences: true)
            guard tokens.count >= UnifiedDiffTokens.minHeaderTokensCount else { continue }
            let oldSpec = tokens[1]
            let newSpec = tokens[2]

            if oldSpec.first == gitUnifiedOldRangePrefix,
               let (start, count) = parseUnifiedRangeSpec(oldSpec.dropFirst()),
               count > 0 {
                for lineNum in start ..< (start + count) {
                    removedOld.insert(lineNum)
                }
            }

            if newSpec.first == gitUnifiedNewRangePrefix,
               let (start, count) = parseUnifiedRangeSpec(newSpec.dropFirst()),
               count > 0 {
                for lineNum in start ..< (start + count) {
                    insertedNew.insert(lineNum)
                }
            }
        }

        return (removedOld, insertedNew)
    }

    private static func parseUnifiedRangeSpec(_ spec: Substring) -> (start: Int, count: Int)? {
        let parts = spec.split(
            separator: gitUnifiedRangeCountSeparator,
            maxSplits: 1,
            omittingEmptySubsequences: false
        )
        guard let first = parts.first, let start = Int(first) else {
            return nil
        }
        if parts.count == UnifiedDiffTokens.rangePartsWithCount {
            guard let count = Int(parts[1]) else { return nil }
            return (start, count)
        }
        return (start, 1)
    }
}
