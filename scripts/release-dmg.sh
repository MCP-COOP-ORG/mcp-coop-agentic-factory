#!/usr/bin/env zsh
#
#  release-dmg.sh
#  MCP COOP (AgenticFactoryApp)
#  Сборка Release-версии, подпись Developer ID Application, стилизация Blueprint .dmg,
#  нотаризация через Apple Notary Service, стэйплинг тикета и проверка Gatekeeper.
#

set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly PROJECT_ROOT="${SCRIPT_DIR:h}"
readonly PROJECT_PATH="${PROJECT_ROOT}/agentic-factory.xcodeproj"
readonly SCHEME_NAME="AgenticFactoryApp-Release"
readonly BUILD_CONFIGURATION="Release"
readonly APP_BUNDLE_NAME="MCP COOP.app"
readonly VOLUME_NAME="MCP COOP"

readonly TEAM_ID="${MCP_COOP_TEAM_ID:-JWFD5NR436}"
readonly SIGN_IDENTITY="${MCP_COOP_SIGN_IDENTITY:-Developer ID Application: Aliaksandr Khramtsou (JWFD5NR436)}"
readonly NOTARY_PROFILE="${MCP_COOP_NOTARY_PROFILE:-mcp-coop-notary}"
readonly GITHUB_REPO="MCP-COOP-ORG/mcp-coop-agentic-factory"
readonly CHANGELOG_URL="https://mcpcoop.org/docs/changelog/"
readonly MIN_MACOS_VERSION="26.0"

VERSION=""
BUILD_NUMBER=""
OUTPUT_DIR="${PROJECT_ROOT}/dist"
APP_PATH_OVERRIDE=""
SKIP_NOTARIZE=false
OPEN_DMG=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      VERSION="${2:?--version requires a value}"
      shift 2
      ;;
    --build)
      BUILD_NUMBER="${2:?--build requires a value}"
      shift 2
      ;;
    --output-dir)
      OUTPUT_DIR="${2:?--output-dir requires a value}"
      shift 2
      ;;
    --app-path)
      APP_PATH_OVERRIDE="${2:?--app-path requires a value}"
      shift 2
      ;;
    --skip-notarize)
      SKIP_NOTARIZE=true
      shift
      ;;
    --open)
      OPEN_DMG=true
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [--version 0.9.1-beta] [--build 238] [--output-dir dist] [--app-path /path/to/MCP COOP.app] [--skip-notarize] [--open]"
      exit 0
      ;;
    *)
      echo "✖ Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "${VERSION}" ]]; then
  VERSION="$(sed -n 's/.*MARKETING_VERSION = "\([^"]*\)".*/\1/p' "${PROJECT_PATH}/project.pbxproj" | head -n 1)"
  VERSION="${VERSION:-0.0.0-dev}"
fi

if [[ -z "${BUILD_NUMBER}" ]]; then
  BUILD_NUMBER="$(git -C "${PROJECT_ROOT}" rev-list --count HEAD 2>/dev/null || echo "1")"
fi

readonly WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mcp-coop-dmg.XXXXXX")"
readonly DERIVED_DATA_PATH="${MCP_COOP_DMG_DERIVED_DATA:-${PROJECT_ROOT}/.build/dmg-derived-data}"
readonly STAGE_DIR="${WORK_DIR}/stage"
readonly RW_DMG_PATH="${WORK_DIR}/MCP-COOP-rw.dmg"
readonly BG_TIFF_PATH="${WORK_DIR}/background.tiff"
readonly FINAL_DMG_PATH="${OUTPUT_DIR}/MCP-COOP-${VERSION}.dmg"

MOUNT_DEV=""
MOUNT_DIR=""

cleanup() {
  if [[ -n "${MOUNT_DEV}" ]]; then
    hdiutil detach "${MOUNT_DEV}" -quiet 2>/dev/null || hdiutil detach "${MOUNT_DEV}" -force -quiet 2>/dev/null || true
  fi
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT INT TERM

mkdir -p "${OUTPUT_DIR}" "${STAGE_DIR}"

if [[ -n "${APP_PATH_OVERRIDE}" ]]; then
  BUILT_APP_PATH="${APP_PATH_OVERRIDE}"
  echo "▸ [1/7] Используем готовый бандл: ${BUILT_APP_PATH}"
  echo "▸ [2/7] Проверка подписи готового бандла..."
  codesign --verify --deep --strict --verbose=2 "${BUILT_APP_PATH}"
else
  readonly ARCHIVE_PATH="${WORK_DIR}/MCP-COOP.xcarchive"
  readonly EXPORT_DIR="${WORK_DIR}/export"
  readonly EXPORT_OPTIONS_PLIST="${WORK_DIR}/ExportOptions.plist"
  BUILT_APP_PATH="${EXPORT_DIR}/${APP_BUNDLE_NAME}"

  echo "▸ [1/7] Архивация ${APP_BUNDLE_NAME} (v${VERSION}, build ${BUILD_NUMBER}, arm64 Release, кэш DerivedData)..."
  xcodebuild \
    -project "${PROJECT_PATH}" \
    -scheme "${SCHEME_NAME}" \
    -configuration "${BUILD_CONFIGURATION}" \
    -destination "platform=macOS,arch=arm64" \
    -derivedDataPath "${DERIVED_DATA_PATH}" \
    -archivePath "${ARCHIVE_PATH}" \
    -skipPackagePluginValidation \
    MARKETING_VERSION="${VERSION}" \
    CURRENT_PROJECT_VERSION="${BUILD_NUMBER}" \
    archive \
    -quiet

  echo "▸ [2/7] Экспорт и подпись Developer ID (Hardened Runtime + Provisioning Profile для Data Protection Keychain)..."
  cat > "${EXPORT_OPTIONS_PLIST}" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>developer-id</string>
	<key>teamID</key>
	<string>${TEAM_ID}</string>
	<key>signingStyle</key>
	<string>manual</string>
	<key>signingCertificate</key>
	<string>Developer ID Application</string>
	<key>provisioningProfiles</key>
	<dict>
		<key>org.mcp-coop-af.mcp-coop</key>
		<string>MCP COOP Developer ID</string>
	</dict>
</dict>
</plist>
PLIST

  xcodebuild \
    -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportPath "${EXPORT_DIR}" \
    -exportOptionsPlist "${EXPORT_OPTIONS_PLIST}" \
    -quiet

  if [[ ! -d "${BUILT_APP_PATH}" ]]; then
    echo "✖ Экспортированный бандл не найден: ${BUILT_APP_PATH}" >&2
    exit 1
  fi

  if [[ ! -f "${BUILT_APP_PATH}/Contents/embedded.provisionprofile" ]]; then
    echo "✖ В бандле отсутствует Contents/embedded.provisionprofile (необходим для Data Protection Keychain)" >&2
    exit 1
  fi

  codesign --verify --deep --strict --verbose=2 "${BUILT_APP_PATH}"
  codesign -dv --verbose=2 "${BUILT_APP_PATH}" 2>&1 | grep -E "Authority|TeamIdentifier|Timestamp|flags=" || true
  codesign -d --entitlements - "${BUILT_APP_PATH}" 2>&1 | grep -E "keychain-access-groups|application-identifier" || true
fi

echo "▸ [3/7] Генерация Retina-фона Blueprint (${VERSION})..."
python3 "${SCRIPT_DIR}/render-dmg-background.py" \
  --version "${VERSION}" \
  --logo "${PROJECT_ROOT}/web/public/icons/welcome-blueprint.png" \
  --output-tiff "${BG_TIFF_PATH}"

echo "▸ [4/7] Подготовка стилизованного DMG-образа..."
cp -R "${BUILT_APP_PATH}" "${STAGE_DIR}/"
ln -s /Applications "${STAGE_DIR}/Applications"
mkdir -p "${STAGE_DIR}/.background"
cp "${BG_TIFF_PATH}" "${STAGE_DIR}/.background/background.tiff"

readonly APP_ICNS_PATH="${BUILT_APP_PATH}/Contents/Resources/AppIcon.icns"
if [[ -f "${APP_ICNS_PATH}" ]]; then
  cp "${APP_ICNS_PATH}" "${STAGE_DIR}/.VolumeIcon.icns"
fi

# Вычисляем размер с запасом (+80 MB) для HFS+ и .DS_Store
readonly STAGE_KB="$(du -sk "${STAGE_DIR}" | awk '{print $1}')"
readonly DMG_MB="$(( (STAGE_KB / 1024) + 80 ))"

hdiutil create \
  -srcfolder "${STAGE_DIR}" \
  -volname "${VOLUME_NAME}" \
  -fs HFS+ \
  -fsargs "-c c=64,a=16,e=16" \
  -format UDRW \
  -size "${DMG_MB}m" \
  "${RW_DMG_PATH}" \
  -quiet

# Размонтируем любые уже открытые копии тома MCP COOP, чтобы не было коллизии имён (/Volumes/MCP COOP 1)
for existing_vol in /Volumes/"${VOLUME_NAME}"*(N); do
  hdiutil detach "${existing_vol}" -quiet 2>/dev/null || hdiutil detach "${existing_vol}" -force -quiet 2>/dev/null || true
done

readonly ATTACH_OUT="$(hdiutil attach -readwrite -noverify -noautoopen "${RW_DMG_PATH}")"
MOUNT_DEV="$(echo "${ATTACH_OUT}" | awk '/^\/dev\// {print $1; exit}')"
MOUNT_DIR="$(echo "${ATTACH_OUT}" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"
readonly MOUNT_VOL_NAME="${MOUNT_DIR:t}"

if [[ -z "${MOUNT_DIR}" || ! -d "${MOUNT_DIR}" ]]; then
  echo "✖ Не удалось примонтировать временный образ DMG" >&2
  exit 1
fi

# Активируем кастомную иконку тома (иконка приложения MCP COOP)
if [[ -f "${MOUNT_DIR}/.VolumeIcon.icns" ]]; then
  SetFile -c icnC "${MOUNT_DIR}/.VolumeIcon.icns"
  SetFile -a V "${MOUNT_DIR}/.VolumeIcon.icns"
  SetFile -a C "${MOUNT_DIR}"
fi
SetFile -a V "${MOUNT_DIR}/.background"

echo "▸ [5/7] Настройка окна Finder (Blueprint 660×420, координаты иконок)..."
osascript <<EOF
tell application "Finder"
  tell disk "${MOUNT_VOL_NAME}"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 140, 860, 588}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 108
    set text size of viewOptions to 13
    set background picture of viewOptions to file ".background:background.tiff"
    set position of item "${APP_BUNDLE_NAME}" of container window to {185, 224}
    set position of item "Applications" of container window to {475, 224}
    close
    open
    update without registering applications
    delay 2
    close
  end tell
end tell
EOF

sync
sleep 1
hdiutil detach "${MOUNT_DEV}" -quiet
MOUNT_DEV=""
MOUNT_DIR=""

rm -f "${FINAL_DMG_PATH}"
hdiutil convert "${RW_DMG_PATH}" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -o "${FINAL_DMG_PATH}" \
  -quiet

echo "▸ [6/7] Подпись DMG (Developer ID Application + Timestamp)..."
codesign --force --timestamp --sign "${SIGN_IDENTITY}" "${FINAL_DMG_PATH}"
codesign --verify --verbose=2 "${FINAL_DMG_PATH}"

if [[ "${SKIP_NOTARIZE}" == "false" ]]; then
  echo "▸ [7/7] Нотаризация Apple Notary Service (профиль: ${NOTARY_PROFILE})..."
  xcrun notarytool submit "${FINAL_DMG_PATH}" \
    --keychain-profile "${NOTARY_PROFILE}" \
    --wait

  echo "▸ Стэйплинг тикета нотаризации и проверка Gatekeeper..."
  xcrun stapler staple "${FINAL_DMG_PATH}"
  xcrun stapler validate "${FINAL_DMG_PATH}"
  spctl -a -vvv -t open --context context:primary-signature "${FINAL_DMG_PATH}"
else
  echo "▸ [7/7] Нотаризация пропущена (--skip-notarize)."
fi

readonly DMG_SIZE="$(du -h "${FINAL_DMG_PATH}" | awk '{print $1}')"
readonly DMG_BYTES="$(stat -f%z "${FINAL_DMG_PATH}")"
readonly DMG_SHA256="$(shasum -a 256 "${FINAL_DMG_PATH}" | awk '{print $1}')"
readonly PUB_DATE_RFC2822="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
readonly DMG_DOWNLOAD_URL="https://github.com/${GITHUB_REPO}/releases/download/v${VERSION}/MCP-COOP-${VERSION}.dmg"
readonly SPARKLE_SIGN_BIN="${MCP_COOP_SPARKLE_SIGN_UPDATE:-${PROJECT_ROOT}/Packages/AgenticFactoryKit/.build/artifacts/sparkle/Sparkle/bin/sign_update}"

SPARKLE_ED_SIGNATURE=""
if [[ -x "${SPARKLE_SIGN_BIN}" ]]; then
  echo "▸ Подпись DMG ключом Sparkle EdDSA..."
  SPARKLE_ED_SIGNATURE="$("${SPARKLE_SIGN_BIN}" -p "${FINAL_DMG_PATH}" 2>/dev/null | tr -d '[:space:]' || true)"
fi

if [[ "${VERSION}" == *beta* ]]; then
  SPARKLE_CHANNEL="beta"
  SPARKLE_CHANNEL_XML=$'\n      <sparkle:channel>beta</sparkle:channel>'
else
  SPARKLE_CHANNEL="stable"
  SPARKLE_CHANNEL_XML=""
fi

readonly APPCAST_ITEM_PATH="${OUTPUT_DIR}/appcast-item-${VERSION}.xml"
readonly RELEASE_META_PATH="${OUTPUT_DIR}/release-meta-${VERSION}.json"

cat > "${APPCAST_ITEM_PATH}" <<XML
    <item>
      <title>Version ${VERSION}</title>
      <pubDate>${PUB_DATE_RFC2822}</pubDate>
      <sparkle:version>${BUILD_NUMBER}</sparkle:version>
      <sparkle:shortVersionString>${VERSION}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>${MIN_MACOS_VERSION}</sparkle:minimumSystemVersion>${SPARKLE_CHANNEL_XML}
      <sparkle:releaseNotesLink>${CHANGELOG_URL}</sparkle:releaseNotesLink>
      <enclosure
        url="${DMG_DOWNLOAD_URL}"
        sparkle:edSignature="${SPARKLE_ED_SIGNATURE}"
        length="${DMG_BYTES}"
        type="application/octet-stream"
      />
    </item>
XML

cat > "${RELEASE_META_PATH}" <<JSON
{
  "version": "${VERSION}",
  "build": "${BUILD_NUMBER}",
  "channel": "${SPARKLE_CHANNEL}",
  "publishedAt": "${PUB_DATE_RFC2822}",
  "dmgUrl": "${DMG_DOWNLOAD_URL}",
  "byteLength": ${DMG_BYTES},
  "sha256": "${DMG_SHA256}",
  "edSignature": "${SPARKLE_ED_SIGNATURE}"
}
JSON

echo ""
echo "✓ Готово: ${FINAL_DMG_PATH}"
echo "  Версия:  ${VERSION} (build ${BUILD_NUMBER}, channel: ${SPARKLE_CHANNEL})"
echo "  Размер:  ${DMG_SIZE} (${DMG_BYTES} bytes)"
echo "  SHA-256: ${DMG_SHA256}"
if [[ -n "${SPARKLE_ED_SIGNATURE}" ]]; then
  echo "  EdDSA:   ${SPARKLE_ED_SIGNATURE}"
else
  echo "  EdDSA:   (не подписано — выполните swift package resolve или проверьте ключ Sparkle в Keychain)"
fi
echo "  Appcast: ${APPCAST_ITEM_PATH}"
echo "  Meta:    ${RELEASE_META_PATH}"

if [[ "${OPEN_DMG}" == "true" ]]; then
  open "${FINAL_DMG_PATH}"
fi
