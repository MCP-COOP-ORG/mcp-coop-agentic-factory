// ABOUTME: EngineRuntime/Harness/SlashCommands/SlashCommandCatalogService.swift
// ROLE: Сборка детерминированного каталога `/`-команд из встроенных `[SYS]` команд и активных навыков `SKILL.md`.
// BOUNDARIES: Без зависимостей от UI/AppSymbols/AppStrings и без файлового I/O.
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (§4 Слайс 2.6b)

package import Domain
import Foundation
import SystemHarness

/// Типизированные константы каталога Slash-команд без привязки к UI-слою.
package enum SlashCommandCatalogTokens: Sendable {
    package static let skillCommandSymbolName = "sparkles"
}

/// Провайдер единого упорядоченного каталога доступных Slash-команд (`[SYS] > Local [SKILL] > Global [SKILL]`).
package struct SlashCommandCatalogService: SlashCommandCatalogProviding, Sendable {
    private let harnessProvider: any SystemHarnessProviding

    package init(
        harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.harnessProvider = harnessProvider
    }

    /// Формирует детерминированный список команд `/`, исключая отключённые и не предназначенные для прямого вызова навыки.
    package func availableCommands(
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>
    ) -> [SlashCommandDescriptor] {
        var result: [SlashCommandDescriptor] = []
        var seenSlugs = Set<String>()

        for sysCommand in harnessProvider.builtInSlashCommands {
            let normalizedSlug = SlashCommandTokens.sanitizeSlug(sysCommand.slug)
            if seenSlugs.insert(normalizedSlug).inserted {
                result.append(sysCommand)
            }
        }

        let activeSkills = harnessCatalog.skills
            .filter { !disabledHarnessIDs.contains($0.id) }
            .filter { $0.resolvedSkillInvocationPolicy.isUserInvocable }
            .sorted { lhs, rhs in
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
                symbolName: SlashCommandCatalogTokens.skillCommandSymbolName,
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
