#!/usr/bin/env zsh
#
#  install-release.sh
#  MCP Coop: Agentic Factory
#  scripts
#  Локальная сборка Release-версии приложения и установка/обновление в /Applications.
#  Без флагов собирает старый контур (MCP Coop Agentic Factory.app); с флагом --new собирает новый контур (MCP COOP.app).
#

set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly PROJECT_ROOT="${SCRIPT_DIR:h}"
readonly PROJECT_PATH="${PROJECT_ROOT}/agentic-factory.xcodeproj"
readonly BUILD_CONFIGURATION="Release"

BUILD_NEW=false
OPEN_AFTER_INSTALL=false

for arg in "$@"; do
  case "${arg}" in
    --new|--next)
      BUILD_NEW=true
      ;;
    --open)
      OPEN_AFTER_INSTALL=true
      ;;
    -h|--help)
      echo "Использование: $0 [--new] [--open]"
      echo "  (по умолчанию)  Собрать старую схему agentic-factory -> /Applications/MCP Coop Agentic Factory.app"
      echo "  --new           Собрать новую схему AgenticFactoryApp -> /Applications/MCP COOP.app"
      echo "  --open          Запустить приложение сразу после установки"
      exit 0
      ;;
    *)
      echo "✖ Неизвестный аргумент: ${arg} (ожидается --new и/или --open)" >&2
      exit 1
      ;;
  esac
done

if [[ "${BUILD_NEW}" == "true" ]]; then
  readonly SCHEME_NAME="AgenticFactoryApp"
  readonly DERIVED_DATA_PATH="/tmp/mcp-coop-release"
  readonly APP_BUNDLE_NAME="MCP COOP.app"
  readonly APP_PROCESS_NAME="MCP COOP"
else
  readonly SCHEME_NAME="agentic-factory"
  readonly DERIVED_DATA_PATH="/tmp/agentic-factory-release"
  readonly APP_BUNDLE_NAME="MCP Coop Agentic Factory.app"
  readonly APP_PROCESS_NAME="MCP Coop Agentic Factory"
fi

readonly BUILT_APP_PATH="${DERIVED_DATA_PATH}/Build/Products/${BUILD_CONFIGURATION}/${APP_BUNDLE_NAME}"
readonly TARGET_APP_PATH="/Applications/${APP_BUNDLE_NAME}"

echo "▸ Сборка ${APP_BUNDLE_NAME} (схема: ${SCHEME_NAME}, ${BUILD_CONFIGURATION})..."
xcodebuild \
  -project "${PROJECT_PATH}" \
  -scheme "${SCHEME_NAME}" \
  -configuration "${BUILD_CONFIGURATION}" \
  -destination "platform=macOS" \
  -derivedDataPath "${DERIVED_DATA_PATH}" \
  -skipPackagePluginValidation \
  build \
  -quiet

if [[ ! -d "${BUILT_APP_PATH}" ]]; then
  echo "✖ Ошибка: собранный бандл не найден по пути ${BUILT_APP_PATH}" >&2
  exit 1
fi

if pgrep -x "${APP_PROCESS_NAME}" >/dev/null 2>&1; then
  echo "▸ Закрытие запущенного экземпляра ${APP_PROCESS_NAME}..."
  pkill -x "${APP_PROCESS_NAME}" || true
  sleep 0.5
fi

echo "▸ Установка в ${TARGET_APP_PATH}..."
rm -rf "${TARGET_APP_PATH}"
cp -R "${BUILT_APP_PATH}" "/Applications/"

echo "✓ Установлено: ${TARGET_APP_PATH}"

if [[ "${OPEN_AFTER_INSTALL}" == "true" ]]; then
  echo "▸ Запуск ${APP_BUNDLE_NAME}..."
  open "${TARGET_APP_PATH}"
fi
