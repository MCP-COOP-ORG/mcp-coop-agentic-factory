//
//  SlashCommandPaletteAndComposerTests.swift
//  agentic-factoryTests
//  Features/PromptComposer
//  Модульные тесты палитры автодополнения Slash-команд (/), поиска, клавиатурной навигации и управления липким режимом Sticky Read-Only (AC-3, AC-5 / Swift Testing / @MainActor)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Тестирование палитры автодополнения Slash-команд (/) и режимов композера (Features.PromptComposer)", .serialized)
@MainActor
struct SlashCommandPaletteAndComposerTests {
    private static let sampleSystemPlanSlug = "plan"
    private static let sampleSystemGrillMeSlug = "grill-me"
    private static let sampleSystemGoalSlug = "goal"
    private static let sampleSystemCompactSlug = "compact"
    private static let sampleSystemLearnSlug = "learn"
    private static let sampleSkillGlassSlug = "swiftui-glass"
    private static let sampleSkillBrowserSlug = "playwright-test"
    private static let expectedDefaultCommandsCount = 5

    private static func makeSampleSlashCommands() -> [SlashCommandDescriptor] {
        [
            SlashCommandDescriptor(
                id: "sys:slash:plan",
                slug: sampleSystemPlanSlug,
                title: "Plan",
                source: .systemHarness(.plan),
                symbolName: AppSymbols.slashCommandPlan,
                summary: "Create implementation plan in Read-Only mode",
                executionStyle: .workflowDirective,
                lifecycleMode: .stickyReadOnly,
                blocksMutatingTools: true
            ),
            SlashCommandDescriptor(
                id: "sys:slash:grill-me",
                slug: sampleSystemGrillMeSlug,
                title: "Grill Me",
                source: .systemHarness(.grillMe),
                symbolName: AppSymbols.slashCommandGrillMe,
                summary: "Iterative alignment interview in Read-Only mode",
                executionStyle: .workflowDirective,
                lifecycleMode: .stickyReadOnly,
                blocksMutatingTools: true
            ),
            SlashCommandDescriptor(
                id: "sys:slash:goal",
                slug: sampleSystemGoalSlug,
                title: "Goal",
                source: .systemHarness(.goal),
                symbolName: AppSymbols.slashCommandGoal,
                summary: "Autonomous goal execution",
                executionStyle: .workflowDirective,
                lifecycleMode: .oneShot,
                iterationMultiplier: SlashCommandTokens.defaultGoalIterationMultiplier
            ),
            SlashCommandDescriptor(
                id: "skill:slash:swiftui-glass",
                slug: sampleSkillGlassSlug,
                title: "SwiftUI Glass",
                source: .skill(
                    skillEntityID: "skill:swiftui-glass",
                    scope: .local,
                    canonicalFilePath: "/tmp/skills/swiftui-glass/SKILL.md"
                ),
                symbolName: AppSymbols.tileTagSkills,
                summary: "Liquid glass interface audit skill",
                argumentHint: "[view-name]",
                executionStyle: .workflowDirective,
                lifecycleMode: .oneShot
            ),
            SlashCommandDescriptor(
                id: "skill:slash:playwright-test",
                slug: sampleSkillBrowserSlug,
                title: "Playwright Browser Test",
                source: .skill(
                    skillEntityID: "skill:playwright-test",
                    scope: .global,
                    canonicalFilePath: "/tmp/skills/playwright-test/SKILL.md"
                ),
                symbolName: AppSymbols.tileTagSkills,
                summary: "E2E testing in browser",
                argumentHint: "[spec-file]",
                executionStyle: .workflowDirective,
                lifecycleMode: .oneShot
            )
        ]
    }

    @Test("Ввод слэша в начале поля открывает палитру автодополнения со всеми доступными командами")
    func slashPaletteOpensOnLeadingSlashWithAllCommands() {
        let viewModel = PromptComposerViewModel()
        let sampleCommands = Self.makeSampleSlashCommands()
        viewModel.availableSlashCommands = sampleCommands

        #expect(!viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == nil)

        viewModel.promptText = SlashCommandTokens.leadingSlash

        #expect(viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == "")
        #expect(viewModel.filteredSlashCommands.count == sampleCommands.count)
        #expect(viewModel.selectedSlashCommandIndex == 0)
    }

    @Test("Фильтрация команд отдаёт приоритет префиксному совпадению слэга и не зависит от регистра")
    func slashPaletteFilteringPrioritizesPrefixAndIgnoresCase() {
        let viewModel = PromptComposerViewModel()
        viewModel.availableSlashCommands = Self.makeSampleSlashCommands()

        // Ввод префикса "pl" совпадает с "plan" и "playwright-test"
        viewModel.promptText = "/pl"
        #expect(viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == "pl")

        let filtered = viewModel.filteredSlashCommands
        #expect(filtered.count >= 2)
        #expect(filtered.first?.slug == Self.sampleSystemPlanSlug)

        // Верхний регистр: "/PL" фильтрует так же
        viewModel.promptText = "/PL"
        #expect(viewModel.filteredSlashCommands.first?.slug == Self.sampleSystemPlanSlug)

        // Фильтрация по уникальной подстроке в названии или слэге
        viewModel.promptText = "/glass"
        #expect(viewModel.filteredSlashCommands.first?.slug == Self.sampleSkillGlassSlug)
    }

    @Test("Палитра скрывается, если после команды введён пробел или перенос строки, либо текст не начинается со слэша")
    func slashPaletteHidesAfterSpaceOrNewlineOrNonSlashPrompt() {
        let viewModel = PromptComposerViewModel()
        viewModel.availableSlashCommands = Self.makeSampleSlashCommands()

        // Пробел после команды переводит режим в ввод аргументов
        viewModel.promptText = "/plan Design Architecture"
        #expect(!viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == nil)

        // Перенос строки после команды также завершает токен команды
        viewModel.promptText = "/plan\nDesign Architecture"
        #expect(!viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == nil)

        // Слэш внутри обычного текста не активирует палитру
        viewModel.promptText = "Explain how /plan works"
        #expect(!viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == nil)

        // Ведущие пробелы перед слэшем корректно отсекаются
        viewModel.promptText = "   /goal"
        #expect(viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == "goal")
    }

    @Test("Клавиатурная навигация циклически перемещает выделение вверх и вниз")
    func slashSelectionMovesCyclicallyUpDown() {
        let viewModel = PromptComposerViewModel()
        let sampleCommands = Self.makeSampleSlashCommands()
        viewModel.availableSlashCommands = sampleCommands
        viewModel.promptText = "/"

        let count = sampleCommands.count
        #expect(viewModel.selectedSlashCommandIndex == 0)

        viewModel.moveSlashSelectionDown()
        #expect(viewModel.selectedSlashCommandIndex == 1)

        viewModel.moveSlashSelectionDown()
        #expect(viewModel.selectedSlashCommandIndex == 2)

        // Прокрутка вниз до конца и циклический возврат к началу (0)
        for _ in 0..<(count - 2) {
            viewModel.moveSlashSelectionDown()
        }
        #expect(viewModel.selectedSlashCommandIndex == 0)

        // Прокрутка вверх от начала (0) циклически переходит к последнему элементу
        viewModel.moveSlashSelectionUp()
        #expect(viewModel.selectedSlashCommandIndex == count - 1)
    }

    @Test("Выбор команды подставляет слэш, слэг и завершающий пробел, скрывая палитру автодополнения")
    func confirmSelectedSlashCommandInsertsSlugWithTrailingSpaceAndClosesPalette() {
        let viewModel = PromptComposerViewModel()
        viewModel.availableSlashCommands = Self.makeSampleSlashCommands()
        viewModel.promptText = "/go"

        #expect(viewModel.isSlashPalettePresented)
        #expect(viewModel.filteredSlashCommands.first?.slug == Self.sampleSystemGoalSlug)

        let confirmed = viewModel.confirmSelectedSlashCommand()
        #expect(confirmed)
        #expect(viewModel.promptText == "/goal ")
        #expect(!viewModel.isSlashPalettePresented)

        // Прямой выбор команды через selectSlashCommand
        let samplePlan = viewModel.availableSlashCommands.first { $0.slug == Self.sampleSystemPlanSlug }!
        viewModel.selectSlashCommand(samplePlan)
        #expect(viewModel.promptText == "/plan ")
        #expect(!viewModel.isSlashPalettePresented)
    }

    @Test("Скрытие палитры по Esc сохраняет текст промпта, а изменение запроса повторно открывает палитру")
    func dismissPaletteByEscapePreservesPromptTextAndReopensOnQueryChange() {
        let viewModel = PromptComposerViewModel()
        viewModel.availableSlashCommands = Self.makeSampleSlashCommands()
        viewModel.promptText = "/pl"

        #expect(viewModel.isSlashPalettePresented)

        viewModel.dismissSlashPalette()
        #expect(!viewModel.isSlashPalettePresented)
        #expect(viewModel.promptText == "/pl")

        // Дописывание символа меняет запрос и повторно активирует палитру
        viewModel.promptText = "/pla"
        #expect(viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == "pla")
    }

    @Test("Установка и снятие липкого режима Sticky Read-Only обновляет состояние и вызывает колбэк")
    func stickyReadOnlyModeLifecycleAndDismissal() {
        let viewModel = PromptComposerViewModel()
        #expect(viewModel.activeStickySlashMode == nil)

        let stickyMode = SessionStickySlashMode(
            commandKind: .plan,
            slug: Self.sampleSystemPlanSlug,
            activatedAtTurnMessageID: UUID(),
            blocksMutatingTools: true
        )
        viewModel.activeStickySlashMode = stickyMode
        #expect(viewModel.activeStickySlashMode?.commandKind == .plan)
        #expect(viewModel.activeStickySlashMode?.blocksMutatingTools == true)

        var didDismiss = false
        viewModel.onDismissStickySlashMode = {
            didDismiss = true
        }

        viewModel.dismissStickySlashMode()
        #expect(viewModel.activeStickySlashMode == nil)
        #expect(didDismiss)
    }

    @Test("Слэш после текста и пробела открывает палитру в любом месте промпта и точечно подставляет команду без потери текста")
    func midTextSlashTriggerAndInPlaceReplacementPreservesSurroundingPrompt() {
        let viewModel = PromptComposerViewModel()
        viewModel.availableSlashCommands = Self.makeSampleSlashCommands()

        // 1. Ввод "/" после обычного текста с пробелом ("волтлудвтй /") открывает палитру всех команд
        viewModel.promptText = "волтлудвтй /"
        #expect(viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == "")
        #expect(viewModel.filteredSlashCommands.count == Self.expectedDefaultCommandsCount)

        // 2. Дописывание "/gr" фильтрует до /grill-me и заменяет только активный токен, сохраняя префикс
        viewModel.promptText = "волтлудвтй /gr"
        #expect(viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == "gr")
        #expect(viewModel.filteredSlashCommands.first?.slug == Self.sampleSystemGrillMeSlug)

        let confirmedAtTail = viewModel.confirmSelectedSlashCommand()
        #expect(confirmedAtTail)
        #expect(viewModel.promptText == "волтлудвтй /grill-me ")
        #expect(!viewModel.isSlashPalettePresented)

        // 3. Редактирование в середине предложения по позиции каретки ("начало /pl конец", курсор сразу после "/pl")
        let midSentenceText = "начало /pl конец"
        viewModel.promptText = midSentenceText
        let caretAfterPl = ("начало /pl" as NSString).length
        viewModel.updateCaretUTF16Offset(caretAfterPl)

        #expect(viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == "pl")
        #expect(viewModel.filteredSlashCommands.first?.slug == Self.sampleSystemPlanSlug)

        let confirmedMidSentence = viewModel.confirmSelectedSlashCommand()
        #expect(confirmedMidSentence)
        #expect(viewModel.promptText == "начало /plan конец")
        #expect(viewModel.caretUTF16Offset == ("начало /plan " as NSString).length)
        #expect(!viewModel.isSlashPalettePresented)
    }

    @Test("Файловые пути, URL, дроби с пробелом и обратные кавычки кода не вызывают ложного открытия палитры")
    func filePathsURLsFractionsAndBackticksDoNotTriggerSlashPalette() {
        let viewModel = PromptComposerViewModel()
        viewModel.availableSlashCommands = Self.makeSampleSlashCommands()

        // Относительный путь без пробела перед '/'
        viewModel.promptText = "проверь Core/plan"
        #expect(!viewModel.isSlashPalettePresented)

        // Абсолютный путь со вторым '/' внутри токена
        viewModel.promptText = "проверь /plan/subpath"
        #expect(!viewModel.isSlashPalettePresented)

        // URL
        viewModel.promptText = "открой https://plan"
        #expect(!viewModel.isSlashPalettePresented)

        // Дробь или разделитель с пробелом после '/'
        viewModel.promptText = "0 errors / "
        #expect(!viewModel.isSlashPalettePresented)

        // Внутри инлайн-кода с обратными кавычками (`...`)
        viewModel.promptText = "почему `/pl"
        #expect(!viewModel.isSlashPalettePresented)

        // Esc скрывает только текущий '/' токен, но новый '/' дальше в строке снова открывает палитру
        viewModel.promptText = "/"
        #expect(viewModel.isSlashPalettePresented)
        viewModel.dismissSlashPalette()
        #expect(!viewModel.isSlashPalettePresented)

        viewModel.promptText = "/ текст дальше /gr"
        #expect(viewModel.isSlashPalettePresented)
        #expect(viewModel.activeSlashQuery == "gr")
    }
}
