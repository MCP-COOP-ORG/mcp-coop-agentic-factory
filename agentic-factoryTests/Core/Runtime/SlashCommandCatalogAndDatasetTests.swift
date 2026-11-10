//
//  SlashCommandCatalogAndDatasetTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты встроенного датасета SystemHarness [SYS], паспорта агента [MA] и сервиса каталога SlashCommandCatalogService (AC-1, AC-2 / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SlashCommandCatalogAndDatasetTests (AC-1, AC-2)")
struct SlashCommandCatalogAndDatasetTests {
    private enum Tokens {
        static let expectedSystemCommandCount = 5
        static let planSlug = "plan"
        static let grillMeSlug = "grill-me"
        static let goalSlug = "goal"
        static let compactSlug = "compact"
        static let learnSlug = "learn"

        static let planHeadingToken = "# Implementation Plan:"
        static let grillQuestionToken = "<grill_me_question>"
        static let learnProposalToken = "<harness_learn_proposal>"

        static let localSkillTitle = "deploy-app"
        static let localSkillDescription = "Deploy application to local environment."
        static let localSkillID = "local:skill:deploy-app"
        static let localSkillPath = "/workspace/.agents/skills/deploy-app/SKILL.md"

        static let globalSkillTitle = "deploy-app"
        static let globalSkillDescription = "Global deploy override should be masked by local."
        static let globalSkillID = "global:skill:deploy-app"
        static let globalSkillPath = "/home/.mcp-coop/config/skills/deploy-app/SKILL.md"

        static let planSkillTitle = "plan"
        static let planSkillID = "local:skill:plan"
        static let planSkillPath = "/workspace/.agents/skills/plan/SKILL.md"

        static let nonInvocableSkillTitle = "internal-helper"
        static let nonInvocableSkillID = "local:skill:internal-helper"
        static let nonInvocableSkillPath = "/workspace/.agents/skills/internal-helper/SKILL.md"

        static let disabledSkillTitle = "disabled-tool"
        static let disabledSkillID = "local:skill:disabled-tool"
        static let disabledSkillPath = "/workspace/.agents/skills/disabled-tool/SKILL.md"
    }

    // MARK: - Тест 1: Загрузка встроенных команд [SYS] из датасета (AC-1)

    @Test("AC-1: Загрузка всех 5 встроенных команд из SystemHarness: метаданные, режимы, множители и шаблоны")
    func loadsAllBuiltInSlashCommandsWithCorrectMetadataAndTemplates() throws {
        let provider = DefaultSystemHarnessProvider.shared
        let builtInCommands = provider.builtInSlashCommands

        #expect(builtInCommands.count == Tokens.expectedSystemCommandCount)

        let planCommand = try #require(builtInCommands.first { $0.slug == Tokens.planSlug })
        #expect(planCommand.lifecycleMode == .stickyReadOnly)
        #expect(planCommand.executionStyle == .workflowDirective)
        #expect(planCommand.blocksMutatingTools == true)
        #expect(planCommand.iterationMultiplier == SlashCommandTokens.defaultStandardIterationMultiplier)
        #expect(!planCommand.title.isEmpty)
        #expect(!planCommand.summary.isEmpty)
        #expect(planCommand.source == .systemHarness(.plan))

        let grillMeCommand = try #require(builtInCommands.first { $0.slug == Tokens.grillMeSlug })
        #expect(grillMeCommand.lifecycleMode == .stickyReadOnly)
        #expect(grillMeCommand.executionStyle == .workflowDirective)
        #expect(grillMeCommand.blocksMutatingTools == true)
        #expect(grillMeCommand.iterationMultiplier == SlashCommandTokens.defaultStandardIterationMultiplier)
        #expect(grillMeCommand.source == .systemHarness(.grillMe))

        let goalCommand = try #require(builtInCommands.first { $0.slug == Tokens.goalSlug })
        #expect(goalCommand.lifecycleMode == .oneShot)
        #expect(goalCommand.executionStyle == .workflowDirective)
        #expect(goalCommand.blocksMutatingTools == false)
        #expect(goalCommand.iterationMultiplier == SlashCommandTokens.defaultGoalIterationMultiplier)
        #expect(goalCommand.source == .systemHarness(.goal))

        let compactCommand = try #require(builtInCommands.first { $0.slug == Tokens.compactSlug })
        #expect(compactCommand.lifecycleMode == .oneShot)
        #expect(compactCommand.executionStyle == .kernelAction)
        #expect(compactCommand.blocksMutatingTools == false)
        #expect(compactCommand.iterationMultiplier == SlashCommandTokens.defaultStandardIterationMultiplier)
        #expect(compactCommand.source == .systemHarness(.compact))

        let learnCommand = try #require(builtInCommands.first { $0.slug == Tokens.learnSlug })
        #expect(learnCommand.lifecycleMode == .oneShot)
        #expect(learnCommand.executionStyle == .workflowDirective)
        #expect(learnCommand.blocksMutatingTools == false)
        #expect(learnCommand.iterationMultiplier == SlashCommandTokens.defaultStandardIterationMultiplier)
        #expect(learnCommand.source == .systemHarness(.learn))

        // Проверяем шаблоны директив
        let planTemplate = provider.slashCommandTemplate(for: .plan)
        #expect(!planTemplate.isEmpty)
        #expect(planTemplate.contains(Tokens.planHeadingToken))
        #expect(planTemplate.contains(SlashCommandTokens.argumentsPlaceholder))

        let grillMeTemplate = provider.slashCommandTemplate(for: .grillMe)
        #expect(!grillMeTemplate.isEmpty)
        #expect(grillMeTemplate.contains(Tokens.grillQuestionToken))
        #expect(grillMeTemplate.contains(SlashCommandTokens.argumentsPlaceholder))

        let goalTemplate = provider.slashCommandTemplate(for: .goal)
        #expect(!goalTemplate.isEmpty)
        #expect(goalTemplate.contains(SlashCommandTokens.argumentsPlaceholder))

        let compactTemplate = provider.slashCommandTemplate(for: .compact)
        #expect(!compactTemplate.isEmpty)
        #expect(compactTemplate.contains(SlashCommandTokens.argumentsPlaceholder))

        let learnTemplate = provider.slashCommandTemplate(for: .learn)
        #expect(!learnTemplate.isEmpty)
        #expect(learnTemplate.contains(Tokens.learnProposalToken))
        #expect(learnTemplate.contains(SlashCommandTokens.argumentsPlaceholder))
    }

    // MARK: - Тест 2: Паспорт агента [MA] включает встроенные команды [SYS] (AC-1)

    @Test("AC-1: formattedInfoTooltip для [MA] включает блок встроенных Slash-команд, а для [SA] не содержит")
    func agentManifestInfoTooltipIncludesSlashCommandsForMainAgentOnly() {
        let mainManifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let mainTooltip = mainManifest.formattedInfoTooltip()

        #expect(mainTooltip.contains(AppStrings.agentPassportBuiltInSlashHeader))
        for kind in BuiltInSlashCommandKind.allCases {
            #expect(mainTooltip.contains(kind.displayCommandText))
        }

        let subManifest = AgentManifestDescriptor.defaultManifest(for: .subAgent(index: 1))
        let subTooltip = subManifest.formattedInfoTooltip()
        #expect(!subTooltip.contains(AppStrings.agentPassportBuiltInSlashHeader))
    }

    // MARK: - Тест 3: SlashCommandCatalogService объединяет [SYS] и активные [SKILL] (AC-1, AC-2)

    @Test("AC-1, AC-2: SlashCommandCatalogService возвращает [SYS] первыми, добавляет активные user-invocable [SKILL]")
    func catalogServiceMergesSystemAndActiveUserInvocableSkills() {
        let service = SlashCommandCatalogService()

        let localSkill = HarnessEntityDescriptor(
            id: Tokens.localSkillID,
            kind: .skill,
            scope: .local,
            title: Tokens.localSkillTitle,
            sourceDisplayPath: Tokens.localSkillPath,
            canonicalFilePath: Tokens.localSkillPath,
            payload: .skill(
                description: Tokens.localSkillDescription,
                scriptNames: [],
                referenceNames: [],
                compatibility: nil,
                allowedTools: []
            ),
            skillInvocationPolicy: AAIFSkillInvocationPolicy(
                isUserInvocable: true,
                isModelInvocationDisabled: false,
                argumentHint: "[env]"
            )
        )

        let catalog = HarnessCatalogSnapshot(items: [localSkill])
        let commands = service.availableCommands(harnessCatalog: catalog, disabledHarnessIDs: [])

        #expect(commands.count == Tokens.expectedSystemCommandCount + 1)

        // Первые 5 команд строго [SYS]
        for index in 0..<Tokens.expectedSystemCommandCount {
            #expect(commands[index].source.isSystemHarness)
        }

        // Шестая команда — пользовательский навык
        let skillCommand = commands[Tokens.expectedSystemCommandCount]
        #expect(skillCommand.slug == Tokens.localSkillTitle)
        #expect(skillCommand.source.badgeCode == SlashCommandTokens.skillBadgeCode)
        #expect(skillCommand.symbolName == AppSymbols.slashCommandSkill)
        #expect(skillCommand.argumentHint == "[env]")
        #expect(skillCommand.summary == Tokens.localSkillDescription)
    }

    // MARK: - Тест 4: Фильтрация скрытых и отключённых навыков (AC-2)

    @Test("AC-2: Навыки с isUserInvocable == false или находящиеся в disabledHarnessIDs скрываются из палитры /")
    func catalogServiceFiltersOutNonInvocableAndDisabledSkills() {
        let service = SlashCommandCatalogService()

        let hiddenSkill = HarnessEntityDescriptor(
            id: Tokens.nonInvocableSkillID,
            kind: .skill,
            scope: .local,
            title: Tokens.nonInvocableSkillTitle,
            sourceDisplayPath: Tokens.nonInvocableSkillPath,
            canonicalFilePath: Tokens.nonInvocableSkillPath,
            payload: .skill(description: "", scriptNames: [], referenceNames: [], compatibility: nil, allowedTools: []),
            skillInvocationPolicy: AAIFSkillInvocationPolicy(isUserInvocable: false)
        )

        let disabledSkill = HarnessEntityDescriptor(
            id: Tokens.disabledSkillID,
            kind: .skill,
            scope: .local,
            title: Tokens.disabledSkillTitle,
            sourceDisplayPath: Tokens.disabledSkillPath,
            canonicalFilePath: Tokens.disabledSkillPath,
            payload: .skill(description: "", scriptNames: [], referenceNames: [], compatibility: nil, allowedTools: []),
            skillInvocationPolicy: AAIFSkillInvocationPolicy(isUserInvocable: true)
        )

        let catalog = HarnessCatalogSnapshot(items: [hiddenSkill, disabledSkill])
        let commands = service.availableCommands(
            harnessCatalog: catalog,
            disabledHarnessIDs: [Tokens.disabledSkillID]
        )

        // Должны остаться только 5 встроенных [SYS] команд
        #expect(commands.count == Tokens.expectedSystemCommandCount)
        #expect(!commands.contains { $0.slug == Tokens.nonInvocableSkillTitle })
        #expect(!commands.contains { $0.slug == Tokens.disabledSkillTitle })
    }

    // MARK: - Тест 5: Разрешение коллизий slug по приоритету [SYS] > Local > Global (AC-2)

    @Test("AC-2: При коллизии slug побеждает приоритет: [SYS] > Local [SKILL] > Global [SKILL]")
    func catalogServiceResolvesSlugCollisionsByPriority() {
        let service = SlashCommandCatalogService()

        // 1. Скилл с именем "plan" пытается перекрыть системную команду [SYS]
        let planConflictingSkill = HarnessEntityDescriptor(
            id: Tokens.planSkillID,
            kind: .skill,
            scope: .local,
            title: Tokens.planSkillTitle,
            sourceDisplayPath: Tokens.planSkillPath,
            canonicalFilePath: Tokens.planSkillPath,
            payload: .skill(description: "Evil plan override", scriptNames: [], referenceNames: [], compatibility: nil, allowedTools: []),
            skillInvocationPolicy: AAIFSkillInvocationPolicy(isUserInvocable: true)
        )

        // 2. Локальный и глобальный скиллы с одинаковым slug "deploy-app"
        let localSkill = HarnessEntityDescriptor(
            id: Tokens.localSkillID,
            kind: .skill,
            scope: .local,
            title: Tokens.localSkillTitle,
            sourceDisplayPath: Tokens.localSkillPath,
            canonicalFilePath: Tokens.localSkillPath,
            payload: .skill(description: Tokens.localSkillDescription, scriptNames: [], referenceNames: [], compatibility: nil, allowedTools: []),
            skillInvocationPolicy: AAIFSkillInvocationPolicy(isUserInvocable: true)
        )

        let globalSkill = HarnessEntityDescriptor(
            id: Tokens.globalSkillID,
            kind: .skill,
            scope: .global,
            title: Tokens.globalSkillTitle,
            sourceDisplayPath: Tokens.globalSkillPath,
            canonicalFilePath: Tokens.globalSkillPath,
            payload: .skill(description: Tokens.globalSkillDescription, scriptNames: [], referenceNames: [], compatibility: nil, allowedTools: []),
            skillInvocationPolicy: AAIFSkillInvocationPolicy(isUserInvocable: true)
        )

        let catalog = HarnessCatalogSnapshot(items: [planConflictingSkill, globalSkill, localSkill])
        let commands = service.availableCommands(harnessCatalog: catalog, disabledHarnessIDs: [])

        // 5 [SYS] + 1 "deploy-app" (локальный победил глобальный, "plan" скилл отброшен в пользу [SYS])
        #expect(commands.count == Tokens.expectedSystemCommandCount + 1)

        let planCommand = commands.first { $0.slug == Tokens.planSlug }
        #expect(planCommand?.source.isSystemHarness == true)

        let deployCommands = commands.filter { $0.slug == Tokens.localSkillTitle }
        #expect(deployCommands.count == 1)
        #expect(deployCommands.first?.summary == Tokens.localSkillDescription)
    }
}
