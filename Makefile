#
#  Makefile
#  MCP COOP (AgenticFactoryKit — Swift 6.4 / macOS 26.0)
#  Единые команды разработки (Debug), автоформатирования, 6-контурной верификации (Verify) и поставки (Release / Ship)
#

.PHONY: prep format audit deadcode verify eval install run install-new run-new ship ship-open dmg ui-test

## Подготовить компактный бриф, TOC и API-шапку модуля (пример: make prep MODULE=FeatureChat)
prep:
	@python3 scripts/kit-dev-tools.py prepare $(if $(MODULE),--module $(MODULE),)

## Автоматически отформатировать код App + Sources + Tests по стандарту Swift 6.4 (SwiftFormat)
format:
	@python3 scripts/kit-dev-tools.py format

## Быстрый статический архитектурный аудит + PMD CPD (App + 17 Sources + 10 Tests)
audit:
	@python3 scripts/kit-dev-tools.py audit

## Глубокий поиск мёртвого кода, лишних импортов и избыточной видимости (Periphery + SwiftLint Analyze)
deadcode:
	@python3 scripts/kit-dev-tools.py deadcode

## Полный 6-контурный финальный гейт 10/10 (Audit + .context/ + SwiftFormat + SwiftLint + 10 Test Suites + 0-Warnings + Periphery)
verify:
	@python3 scripts/kit-dev-tools.py verify

## Headless-оценка качества агента и регрессионный прогон моделей (не входит в verify/ship)
eval:
	@swift run --package-path Packages/AgenticFactoryKit EvalCLI $(if $(SUITE),--suite $(SUITE),) $(if $(MODEL),--model $(MODEL),) $(if $(JUDGE),--judge $(JUDGE),) $(if $(ALLOW_SELF_JUDGE),--allow-self-judge,) $(if $(LIVE),--live,) $(if $(FIXTURES),--fixtures $(FIXTURES),) $(if $(RUNS),--runs $(RUNS),) $(if $(MAX_TASKS),--max-tasks $(MAX_TASKS),) $(if $(MAX_TOKENS),--max-tokens $(MAX_TOKENS),) $(if $(TIMEOUT),--timeout $(TIMEOUT),) $(if $(BASELINE),--baseline $(BASELINE),) $(if $(COMPARE_BASELINE),--compare-baseline $(COMPARE_BASELINE),) $(if $(OUTPUT),--output $(OUTPUT),) $(if $(MIN_PASS_RATE),--min-pass-rate $(MIN_PASS_RATE),)

## Собрать оптимизированную Release-версию и установить в /Applications/MCP COOP.app
install:
	@./scripts/install-release.sh

## Собрать оптимизированную Release-версию, установить в /Applications/MCP COOP.app и сразу запустить
run:
	@./scripts/install-release.sh --open

## Алиасы обратной совместимости для install / run
install-new: install
run-new: run

## Финальная сдача задачи: полный 6-контурный verify -> сборка и установка Release в /Applications/MCP COOP.app
ship: verify install

## Финальная сдача задачи с автозапуском: полный 6-контурный verify -> установка и старт /Applications/MCP COOP.app
ship-open: verify run

## Собрать подписанный и нотаризованный стилизованный .dmg (пример: make dmg VERSION=0.9.1-beta)
dmg:
	@./scripts/release-dmg.sh $(if $(VERSION),--version $(VERSION),) $(if $(BUILD),--build $(BUILD),) $(if $(OPEN),--open,)

## Запуск нативных macOS UI-тестов таргета UITests
ui-test:
	@xcodebuild test -project agentic-factory.xcodeproj -scheme AgenticFactoryApp -only-testing:UITests

