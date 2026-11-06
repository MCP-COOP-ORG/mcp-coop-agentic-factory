#!/usr/bin/env zsh
#
#  install-release.sh
#  MCP Coop: Agentic Factory
#  scripts
#  Локальная сборка Release-версии приложения и установка/обновление в /Applications
#

set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly PROJECT_ROOT="${SCRIPT_DIR:h}"
readonly PROJECT_PATH="${PROJECT_ROOT}/agentic-factory.xcodeproj"
readonly SCHEME_NAME="agentic-factory"
readonly BUILD_CONFIGURATION="Release"
readonly DERIVED_DATA_PATH="/tmp/agentic-factory-release"
readonly APP_BUNDLE_NAME="MCP Coop Agentic Factory.app"
readonly BUILT_APP_PATH="${DERIVED_DATA_PATH}/Build/Products/${BUILD_CONFIGURATION}/${APP_BUNDLE_NAME}"
readonly TARGET_APP_PATH="/Applications/${APP_BUNDLE_NAME}"
readonly APP_PROCESS_NAME="MCP Coop Agentic Factory"

echo "▸ Сборка ${APP_BUNDLE_NAME} (${BUILD_CONFIGURATION})..."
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

if [[ "${1:-}" == "--open" ]]; then
  echo "▸ Запуск ${APP_BUNDLE_NAME}..."
  open "${TARGET_APP_PATH}"
fi
