#
#  Makefile
#  MCP COOP (AgenticFactoryKit — Swift 6.4 / macOS 27.0)
#  Единые команды разработки (Debug), автоформатирования, 6-контурной верификации (Verify) и поставки (Release / Ship)
#

.PHONY: prep format audit deadcode verify install run install-new run-new ship ship-open ui-test record-tour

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

## Запуск нативных macOS UI-тестов таргета UITests
ui-test:
	@xcodebuild test -project agentic-factory.xcodeproj -scheme AgenticFactoryApp -only-testing:UITests

## Запуск демонстрационного видео-тура интерфейса с управляемым темпом MCP_COOP_DEMO_PACING
record-tour:
	@TEST_RUNNER_MCP_COOP_UI_DEMO_SEED=1 TEST_RUNNER_MCP_COOP_UI_LOCALE=en TEST_RUNNER_MCP_COOP_DEMO_PACING=1.0 xcodebuild test -project agentic-factory.xcodeproj -scheme AgenticFactoryApp -only-testing:UITests

