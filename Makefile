#
#  Makefile
#  MCP Coop: Agentic Factory
#  Команды быстрой сборки и установки Release-версий в /Applications (старый контур и новый MCP COOP)
#

.PHONY: install run install-new run-new prep audit verify

## Собрать старую Release-версию и обновить /Applications/MCP Coop Agentic Factory.app
install:
	@./scripts/install-release.sh

## Собрать старую Release-версию, обновить в /Applications и сразу запустить
run:
	@./scripts/install-release.sh --open

## Собрать новую Release-версию (редизайн) и установить рядом в /Applications/MCP COOP.app
install-new:
	@./scripts/install-release.sh --new

## Собрать новую Release-версию (редизайн), установить рядом в /Applications/MCP COOP.app и сразу запустить
run-new:
	@./scripts/install-release.sh --new --open

## Подготовить компактный бриф, TOC и API-шапку модуля (пример: make prep MODULE=FeatureChat)
prep:
	@python3 scripts/kit-dev-tools.py prepare $(if $(MODULE),--module $(MODULE),)

## Запустить полный статический, архитектурный и PMD CPD аудит (App + 17 Sources + 10 Tests)
audit:
	@python3 scripts/kit-dev-tools.py audit

## Единый финальный гейт: audit + swift test + xcodebuild с компактным паспортом
verify:
	@python3 scripts/kit-dev-tools.py verify
