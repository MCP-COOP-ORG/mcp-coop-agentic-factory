#!/usr/bin/env zsh
#
#  xcode-quality-gate.sh
#  MCP COOP (AgenticFactoryApp)
#  Фаза сборки Xcode для контуров Verify и Release (в Debug или внутри make verify завершается за 0 мс).
#

set -euo pipefail

if [[ "${CONFIGURATION:-Debug}" == "Debug" ]] || [[ "${MCP_COOP_SKIP_XCODE_SCRIPT:-0}" == "1" ]]; then
  exit 0
fi

export PATH="/opt/homebrew/bin:/usr/local/bin:${PATH}"
readonly ROOT_DIR="${SRCROOT}"

echo "▸ [Quality Gate:${CONFIGURATION}] Запуск архитектурного и статического аудита..."
python3 "${ROOT_DIR}/scripts/kit-dev-tools.py" audit --xcode

if command -v swiftformat >/dev/null 2>&1 && [[ -f "${ROOT_DIR}/.swiftformat" ]]; then
  echo "▸ [Quality Gate:${CONFIGURATION}] Проверка форматирования SwiftFormat (--lint)..."
  swiftformat --lint \
    "${ROOT_DIR}/App" \
    "${ROOT_DIR}/Packages/AgenticFactoryKit/Sources" \
    "${ROOT_DIR}/Packages/AgenticFactoryKit/Tests" \
    --config "${ROOT_DIR}/.swiftformat"
fi

if command -v swiftlint >/dev/null 2>&1 && [[ -f "${ROOT_DIR}/.swiftlint.yml" ]]; then
  echo "▸ [Quality Gate:${CONFIGURATION}] Проверка правил SwiftLint (--strict)..."
  (cd "${ROOT_DIR}" && swiftlint lint --strict --reporter xcode --config "${ROOT_DIR}/.swiftlint.yml")
fi
