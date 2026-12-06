// ABOUTME: Domain/Entities/LLMProviderModels.swift
// ROLE: Дескрипторы моделей LLM (LLMModelDescriptor), пресеты провайдеров и резолвер эндпоинтов.
// BOUNDARIES: Запрещены сетевые клиенты URLSession, стриминг SSE и генерация промптов.
// CONTEXT: Единые доменные дескрипторы моделей и метаданных квот/тарифов для всех модулей AgenticFactoryKit.

package import Foundation

/// Пресеты популярных провайдеров LLM для панели автодополнения и быстрой настройки.
package enum LLMProviderPreset: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case openRouter = "OpenRouter"
    case openAI = "OpenAI"
    case anthropic = "Anthropic"
    case googleGemini = "Google Gemini"
    case deepSeek = "DeepSeek"

    package var id: String {
        rawValue
    }
}

/// Протокол сетевого обмена с эндпоинтом LLM.
package enum LLMWireProtocolKind: String, Sendable, Equatable, Hashable, Codable {
    case openAICompatible
    case anthropicMessages
}

/// Утилита разрешения URL-эндпоинта и протокола обмена по названию провайдера или прямому URL.
package enum LLMProviderEndpointResolver: Sendable {
    package static let openRouterChatCompletionsURLString = "https://openrouter.ai/api/v1/chat/completions"
    package static let openAIChatCompletionsURLString = "https://api.openai.com/v1/chat/completions"
    package static let anthropicMessagesURLString = "https://api.anthropic.com/v1/messages"
    package static let googleGeminiOpenAICompatibleURLString = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
    package static let deepSeekChatCompletionsURLString = "https://api.deepseek.com/v1/chat/completions"
    package static let groqChatCompletionsURLString = "https://api.groq.com/openai/v1/chat/completions"
    package static let mistralChatCompletionsURLString = "https://api.mistral.ai/v1/chat/completions"
    package static let googleGeminiDecisionsURLString = DecisionsAPITokens.googleDecisionsEndpoint
    package static let openRouterDecisionsURLString = DecisionsAPITokens.openRouterDecisionsEndpoint

    private enum Tokens {
        static let rootPath = "/"
        static let subdomainDotPrefix = "."
        static let defaultChatCompletionsPath = "/v1/chat/completions"
        static let anthropicMessagesPath = "/v1/messages"

        static let openRouterKey = "openrouter"
        static let openAIKey = "openai"
        static let anthropicKey = "anthropic"
        static let googleGeminiKey = "google gemini"
        static let geminiAliasKey = "gemini"
        static let googleAliasKey = "google"
        static let deepSeekKey = "deepseek"
        static let groqKey = "groq"
        static let mistralKey = "mistral"
    }

    private static let canonicalEndpointsByAlias: [String: (urlString: String, wireProtocol: LLMWireProtocolKind)] = [
        Tokens.openRouterKey: (openRouterChatCompletionsURLString, .openAICompatible),
        Tokens.openAIKey: (openAIChatCompletionsURLString, .openAICompatible),
        Tokens.anthropicKey: (anthropicMessagesURLString, .anthropicMessages),
        Tokens.googleGeminiKey: (googleGeminiOpenAICompatibleURLString, .openAICompatible),
        Tokens.geminiAliasKey: (googleGeminiOpenAICompatibleURLString, .openAICompatible),
        Tokens.googleAliasKey: (googleGeminiOpenAICompatibleURLString, .openAICompatible),
        Tokens.deepSeekKey: (deepSeekChatCompletionsURLString, .openAICompatible),
        Tokens.groqKey: (groqChatCompletionsURLString, .openAICompatible),
        Tokens.mistralKey: (mistralChatCompletionsURLString, .openAICompatible)
    ]

    /// Разрешает эндпоинт и протокол по имени провайдера или прямому HTTP(S) URL.
    package static func resolve(provider: String) throws(LLMRuntimeError)
        -> (endpointURL: URL, wireProtocol: LLMWireProtocolKind) {
        guard let trimmed = provider.trimmedNonEmpty else {
            throw .invalidEndpoint(provider: provider)
        }

        let lowercased = trimmed.lowercased()

        if lowercased.hasPrefix(SandboxSecurityTokens.httpSchemePrefix)
            || lowercased.hasPrefix(SandboxSecurityTokens.httpsSchemePrefix) {
            guard var components = URLComponents(string: trimmed), let host = components.host, !host.isEmpty else {
                throw .invalidEndpoint(provider: provider)
            }
            let isAnthropic = host.contains(Tokens.anthropicKey) || components.path
                .contains(Tokens.anthropicKey)
            if components.path.isEmpty || components.path == Tokens.rootPath {
                components.path = isAnthropic ? Tokens.anthropicMessagesPath : Tokens.defaultChatCompletionsPath
            }
            guard let resolvedURL = components.url else {
                throw .invalidEndpoint(provider: provider)
            }
            let protocolKind: LLMWireProtocolKind = isAnthropic ? .anthropicMessages : .openAICompatible
            return (endpointURL: resolvedURL, wireProtocol: protocolKind)
        }

        let descriptor = canonicalEndpointsByAlias[lowercased]
            ?? (urlString: openRouterChatCompletionsURLString, wireProtocol: .openAICompatible)
        return try makeEndpoint(
            urlString: descriptor.urlString,
            wireProtocol: descriptor.wireProtocol,
            provider: provider
        )
    }

    /// Разрешает канонический URL-эндпоинт и сетевой диалект негенеративного Decisions API.
    package static func resolveDecisionsEndpoint(
        provider: String
    ) throws(LLMRuntimeError) -> (endpointURL: URL, dialect: LLMDecisionsDialectKind) {
        guard let trimmed = provider.trimmedNonEmpty else {
            throw .invalidEndpoint(provider: provider)
        }

        let lowercased = trimmed.lowercased()

        if lowercased.hasPrefix(SandboxSecurityTokens.httpSchemePrefix)
            || lowercased.hasPrefix(SandboxSecurityTokens.httpsSchemePrefix) {
            guard var components = URLComponents(string: trimmed),
                  let host = components.host,
                  !host.isEmpty else {
                throw .invalidEndpoint(provider: provider)
            }

            let hostLower = host.lowercased()
            let isGoogleHost = hostLower == DecisionsAPITokens.googleGenerativeLanguageHost
                || hostLower.hasSuffix(Tokens.subdomainDotPrefix + DecisionsAPITokens.googleGenerativeLanguageHost)
            let dialect: LLMDecisionsDialectKind = isGoogleHost ? .googleGemini : .openRouterSystemOne

            let rawPath = components.path
            let normalizedPath = (rawPath.count > 1 && rawPath.hasSuffix(Tokens.rootPath))
                ? String(rawPath.dropLast())
                : rawPath
            let pathLower = normalizedPath.lowercased()

            if pathLower.hasSuffix(DecisionsAPITokens.decisionsPathSuffix) {
                components.path = normalizedPath
            } else if normalizedPath.isEmpty || normalizedPath == Tokens.rootPath {
                components.path = (dialect == .googleGemini)
                    ? DecisionsAPITokens.googleDecisionsPath
                    : DecisionsAPITokens.openRouterDecisionsPath
            } else if pathLower.hasSuffix(DecisionsAPITokens.v1BetaPathSuffix)
                || pathLower.hasSuffix(DecisionsAPITokens.apiAlphaPathSuffix)
                || pathLower.hasSuffix(DecisionsAPITokens.v1PathSuffix) {
                components.path = normalizedPath + DecisionsAPITokens.decisionsPathSuffix
            } else {
                components.path = normalizedPath
            }

            guard let resolvedURL = components.url else {
                throw .invalidEndpoint(provider: provider)
            }
            return (endpointURL: resolvedURL, dialect: dialect)
        }

        switch lowercased {
        case Tokens.googleAliasKey, Tokens.geminiAliasKey, Tokens.googleGeminiKey:
            guard let url = URL(string: googleGeminiDecisionsURLString) else {
                throw .invalidEndpoint(provider: provider)
            }
            return (endpointURL: url, dialect: .googleGemini)
        default:
            guard let url = URL(string: openRouterDecisionsURLString) else {
                throw .invalidEndpoint(provider: provider)
            }
            return (endpointURL: url, dialect: .openRouterSystemOne)
        }
    }

    private static func makeEndpoint(
        urlString: String,
        wireProtocol: LLMWireProtocolKind,
        provider: String
    ) throws(LLMRuntimeError) -> (endpointURL: URL, wireProtocol: LLMWireProtocolKind) {
        guard let url = URL(string: urlString) else {
            throw .invalidEndpoint(provider: provider)
        }
        return (endpointURL: url, wireProtocol: wireProtocol)
    }
}

/// Паспорт подключённой пользователем модели LLM.
package struct LLMModelDescriptor: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package var title: String
    package var provider: String
    package var modelIdentifier: String
    package var recommendedTag: AgentModelModuleKind
    package var isDefault: Bool
    package var createdAt: Date
    package var updatedAt: Date
    package var telemetryMetadata: LLMModelTelemetryMetadata?
    package var readinessPassport: ModelReadinessPassport?

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case provider
        case modelIdentifier
        case recommendedTag
        case isDefault
        case createdAt
        case updatedAt
        case telemetryMetadata
        case readinessPassport
    }

    package init(
        id: UUID = UUID(),
        title: String,
        provider: String,
        modelIdentifier: String,
        recommendedTag: AgentModelModuleKind = .thinking,
        isDefault: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        telemetryMetadata: LLMModelTelemetryMetadata? = nil,
        readinessPassport: ModelReadinessPassport? = nil
    ) {
        self.id = id
        self.title = title
        self.provider = provider
        self.modelIdentifier = modelIdentifier
        self.recommendedTag = recommendedTag
        self.isDefault = isDefault
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.telemetryMetadata = telemetryMetadata
        self.readinessPassport = readinessPassport
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.title = try container.decode(String.self, forKey: .title)
        self.provider = try container.decode(String.self, forKey: .provider)
        self.modelIdentifier = try container.decode(String.self, forKey: .modelIdentifier)
        self.recommendedTag = try container.decode(AgentModelModuleKind.self, forKey: .recommendedTag)
        self.isDefault = try container.decode(Bool.self, forKey: .isDefault)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        self.telemetryMetadata = try container.decodeIfPresent(
            LLMModelTelemetryMetadata.self,
            forKey: .telemetryMetadata
        )
        self.readinessPassport = try container.decodeIfPresent(
            ModelReadinessPassport.self,
            forKey: .readinessPassport
        )
    }
}
