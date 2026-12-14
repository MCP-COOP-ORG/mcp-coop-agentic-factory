#!/usr/bin/env zsh
#
#  install-release.sh
#  MCP COOP (AgenticFactoryApp)
#  Сборка оптимизированной Release-версии модульного приложения (Swift 6.4) и установка в /Applications/MCP COOP.app.
#

set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly PROJECT_ROOT="${SCRIPT_DIR:h}"
readonly PROJECT_PATH="${PROJECT_ROOT}/agentic-factory.xcodeproj"
readonly SCHEME_NAME="AgenticFactoryApp-Release"
readonly BUILD_CONFIGURATION="Release"
readonly DERIVED_DATA_PATH="$(mktemp -d "${TMPDIR:-/tmp}/mcp-coop-release.XXXXXX")"
readonly APP_BUNDLE_NAME="MCP COOP.app"
readonly APP_PROCESS_NAME="MCP COOP"
readonly BUILT_APP_PATH="${DERIVED_DATA_PATH}/Build/Products/${BUILD_CONFIGURATION}/${APP_BUNDLE_NAME}"
readonly TARGET_APP_PATH="/Applications/${APP_BUNDLE_NAME}"

cleanup_derived_data() {
  rm -rf "${DERIVED_DATA_PATH}"
}
trap cleanup_derived_data EXIT INT TERM

OPEN_AFTER_INSTALL=false

for arg in "$@"; do
  case "${arg}" in
    --new|--next)
      # Обратная совместимость со старыми вызовами install-new / run-new
      ;;
    --open)
      OPEN_AFTER_INSTALL=true
      ;;
    -h|--help)
      echo "Использование: $0 [--open]"
      echo "  (по умолчанию)  Собрать Release-схему ${SCHEME_NAME} -> ${TARGET_APP_PATH}"
      echo "  --open          Запустить ${APP_BUNDLE_NAME} сразу после установки"
      exit 0
      ;;
    *)
      echo "✖ Неизвестный аргумент: ${arg} (ожидается --open)" >&2
      exit 1
      ;;
  esac
done

echo "▸ Сборка ${APP_BUNDLE_NAME} (схема: ${SCHEME_NAME}, ${BUILD_CONFIGURATION})..."
xcodebuild \
  -project "${PROJECT_PATH}" \
  -scheme "${SCHEME_NAME}" \
  -configuration "${BUILD_CONFIGURATION}" \
  -destination "platform=macOS" \
  -derivedDataPath "${DERIVED_DATA_PATH}" \
  -skipPackagePluginValidation \
  -allowProvisioningUpdates \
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
