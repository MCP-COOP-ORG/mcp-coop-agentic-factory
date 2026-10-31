#
#  Makefile
#  MCP Coop: Agentic Factory
#  Команды быстрой сборки и установки Release-версии в /Applications
#

.PHONY: install run

## Собрать Release-версию и обновить /Applications/MCP Coop Agentic Factory.app
install:
	@./scripts/install-release.sh

## Собрать Release-версию, обновить в /Applications и сразу запустить
run:
	@./scripts/install-release.sh --open
