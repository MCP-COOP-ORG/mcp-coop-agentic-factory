#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
ARTIFACTS_DIR="$REPO_ROOT/artifacts"
RESULT_BUNDLE="$ARTIFACTS_DIR/FullWorkbenchTour.xcresult"
EXPORT_DIR="$ARTIFACTS_DIR/xcresult-attachments"
OUTPUT_MP4="$ARTIFACTS_DIR/mcp-coop-ui-tour.mp4"
FALLBACK_MOV="$ARTIFACTS_DIR/mcp-coop-ui-tour-fallback.mov"

cd "$REPO_ROOT"
mkdir -p "$ARTIFACTS_DIR"
rm -rf "$RESULT_BUNDLE" "$EXPORT_DIR" "$OUTPUT_MP4" "$FALLBACK_MOV"
mkdir -p "$EXPORT_DIR"

echo "[record-ui-tour] Running FullWorkbenchTourUITest (EN, pacing=1.0)..."
xcodebuild test \
  -project agentic-factory.xcodeproj \
  -scheme AgenticFactoryApp \
  -only-testing:UITests/FullWorkbenchTourUITest \
  -resultBundlePath "$RESULT_BUNDLE" \
  TEST_RUNNER_MCP_COOP_UI_DEMO_SEED=1 \
  TEST_RUNNER_MCP_COOP_UI_LOCALE=en \
  TEST_RUNNER_MCP_COOP_DEMO_PACING=1.0 \
  TEST_RUNNER_MCP_COOP_DEMO_RECORDING=1

echo "[record-ui-tour] Exporting attachments from $RESULT_BUNDLE..."
xcrun xcresulttool export attachments \
  --path "$RESULT_BUNDLE" \
  --output-path "$EXPORT_DIR" >/dev/null 2>&1 || true

RECORDED_MP4="$(find "$EXPORT_DIR" -type f -name '*.mp4' | head -n 1 || true)"

if [[ -n "$RECORDED_MP4" ]]; then
  cp "$RECORDED_MP4" "$OUTPUT_MP4"
else
  RECORDED_MOV="$(find "$EXPORT_DIR" -type f -name '*.mov' | head -n 1 || true)"
  if [[ -n "$RECORDED_MOV" ]]; then
    if command -v avconvert >/dev/null 2>&1; then
      avconvert --source "$RECORDED_MOV" --output "$OUTPUT_MP4" --preset PresetAppleM4V720p >/dev/null 2>&1 || cp "$RECORDED_MOV" "$OUTPUT_MP4"
    else
      cp "$RECORDED_MOV" "$OUTPUT_MP4"
    fi
  else
    echo "[record-ui-tour] No video attachment in xcresult; capturing fallback screen tour..."
    screencapture -v -x "$FALLBACK_MOV" &
    REC_PID=$!
    xcodebuild test-without-building \
      -project agentic-factory.xcodeproj \
      -scheme AgenticFactoryApp \
      -only-testing:UITests/FullWorkbenchTourUITest \
      TEST_RUNNER_MCP_COOP_UI_DEMO_SEED=1 \
      TEST_RUNNER_MCP_COOP_UI_LOCALE=en \
      TEST_RUNNER_MCP_COOP_DEMO_PACING=1.0 \
      TEST_RUNNER_MCP_COOP_DEMO_RECORDING=1 || true
    kill -INT "$REC_PID" >/dev/null 2>&1 || true
    wait "$REC_PID" >/dev/null 2>&1 || true

    if [[ -f "$FALLBACK_MOV" ]]; then
      if command -v avconvert >/dev/null 2>&1; then
        avconvert --source "$FALLBACK_MOV" --output "$OUTPUT_MP4" --preset PresetAppleM4V720p >/dev/null 2>&1 || mv "$FALLBACK_MOV" "$OUTPUT_MP4"
      else
        mv "$FALLBACK_MOV" "$OUTPUT_MP4"
      fi
      rm -f "$FALLBACK_MOV"
    fi
  fi
fi

rm -rf "$EXPORT_DIR"

if [[ ! -f "$OUTPUT_MP4" ]]; then
  echo "[record-ui-tour] ERROR: Failed to produce $OUTPUT_MP4" >&2
  exit 1
fi

SIZE_HUMAN="$(ls -lh "$OUTPUT_MP4" | awk '{print $5}')"
SIZE_BYTES="$(stat -f%z "$OUTPUT_MP4")"
echo "[record-ui-tour] Output: $OUTPUT_MP4 ($SIZE_HUMAN, ${SIZE_BYTES} bytes)"
