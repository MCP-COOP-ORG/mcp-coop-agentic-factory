#
#  Makefile
#  MCP Coop: Agentic Factory
#  Команды быстрой сборки и установки Release-версий в /Applications (старый контур и новый MCP COOP)
#

.PHONY: install run install-new run-new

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
