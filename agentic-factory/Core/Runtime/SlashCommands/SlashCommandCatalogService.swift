//
//  SlashCommandCatalogService.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/SlashCommands
//  Сервис формирования единого упорядоченного каталога Slash-команд: встроенные системные команды [SYS] + активные пользовательские навыки AAIF SKILL.md [SKILL] (SDD AC-1, AC-2 / Clean Architecture / SRP / DIP / Sendable)
//

import Foundation

/// Реализация провайдера единого каталога доступных Slash-команд для палитры автодополнения `/` (`AC-1, AC-2`).
nonisolated public struct SlashCommandCatalogService: SlashCommandCatalogProviding, Sendable {
    private let harnessProvider: any SystemHarnessProviding

    public init(
        harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.harnessProvider = harnessProvider
    }

    /// Собирает детерминированный упорядоченный список доступных команд `/`:
    /// сначала 5 встроенных `[SYS]` команд ядра, затем активные навыки `SKILL.md` (`isUserInvocable == true`).
    /// При совпадении slug действует приоритет: `[SYS] > Local [SKILL] > Global [SKILL]`.
    public func availableCommands(
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>
    ) -> [SlashCommandDescriptor] {
        var result: [SlashCommandDescriptor] = []
        var seenSlugs = Set<String>()

        // 1. Встроенные системные команды [SYS] из SystemHarness (наивысший приоритет)
        for sysCommand in harnessProvider.builtInSlashCommands {
            let normalizedSlug = SlashCommandTokens.sanitizeSlug(sysCommand.slug)
            if seenSlugs.insert(normalizedSlug).inserted {
                result.append(sysCommand)
            }
        }

        // 2. Активные пользовательские навыки AAIF SKILL.md [SKILL], разрешённые для прямого вызова (user-invocable: true)
        let activeSkills = harnessCatalog.skills
            .filter { !disabledHarnessIDs.contains($0.id) }
            .filter { $0.resolvedSkillInvocationPolicy.isUserInvocable }
            .sorted { (lhs: HarnessEntityDescriptor, rhs: HarnessEntityDescriptor) in
                if lhs.scope.sortPriority != rhs.scope.sortPriority {
                    return lhs.scope.sortPriority < rhs.scope.sortPriority
                }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }

        for skill in activeSkills {
            let slug = SlashCommandTokens.sanitizeSlug(skill.title)
            guard seenSlugs.insert(slug).inserted else {
                continue
            }

            let summaryText: String
            if case let .skill(description, _, _, _, _) = skill.payload, !description.isEmpty {
                summaryText = description
            } else {
                summaryText = skill.title
            }

            let descriptor = SlashCommandDescriptor(
                id: "\(SlashCommandTokens.skillIDPrefix)\(skill.id)",
                slug: slug,
                title: skill.title,
                source: .skill(
                    skillEntityID: skill.id,
                    scope: skill.scope,
                    canonicalFilePath: skill.canonicalFilePath
                ),
                symbolName: AppSymbols.slashCommandSkill,
                summary: summaryText,
                argumentHint: skill.resolvedSkillInvocationPolicy.argumentHint,
                executionStyle: .workflowDirective,
                lifecycleMode: .oneShot,
                blocksMutatingTools: false,
                iterationMultiplier: SlashCommandTokens.defaultStandardIterationMultiplier
            )
            result.append(descriptor)
        }

        return result
    }
}
