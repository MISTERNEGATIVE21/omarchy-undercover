#!/usr/bin/env bash
# ==============================================================================
# Test mode switching options and settings presets (macOS & Windows 11)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

UNDERCOVER="$REPO_ROOT/scripts/omarchy-undercover"
SETTINGS_GTK="$REPO_ROOT/scripts/omarchy-undercover-settings"
SETTINGS_QML="$REPO_ROOT/configs/quickshell/mac-settings/shell.qml"

echo "Checking omarchy-undercover CLI help..."
help_output=$("$UNDERCOVER" --help 2>&1 || true)
echo "$help_output" | grep -qi -- "-mac" || { echo "ERROR: '-mac' not found in undercover help" >&2; exit 1; }
echo "$help_output" | grep -qi -- "-mac-light" || { echo "ERROR: '-mac-light' not found in undercover help" >&2; exit 1; }
if echo "$help_output" | grep -qiE "tahoe|sequoia"; then
  echo "ERROR: dual Apple names (tahoe/sequoia) still present in undercover help" >&2
  exit 1
fi

echo "Checking omarchy-undercover-settings WALLPAPERS list..."
grep -q "macOS-Dark.jpg" "$SETTINGS_GTK" || { echo "ERROR: 'macOS-Dark.jpg' not found in settings GTK" >&2; exit 1; }
grep -q "macOS-Light.jpg" "$SETTINGS_GTK" || { echo "ERROR: 'macOS-Light.jpg' not found in settings GTK" >&2; exit 1; }

echo "Checking mac-settings/shell.qml for unified macOS naming..."
grep -q "macOS (Dark)" "$SETTINGS_QML" || { echo "ERROR: 'macOS (Dark)' not found in mac-settings/shell.qml" >&2; exit 1; }
grep -q "macOS (Light)" "$SETTINGS_QML" || { echo "ERROR: 'macOS (Light)' not found in mac-settings/shell.qml" >&2; exit 1; }
if grep -qiE "tahoe|sequoia" "$SETTINGS_QML"; then
  echo "ERROR: dual Apple names (tahoe/sequoia) still present in mac-settings/shell.qml" >&2
  exit 1
fi

echo "Checking omarchy-undercover persistence flags and --startup hook..."
echo "$help_output" | grep -qi -- "--persistent" || { echo "ERROR: '--persistent' not found in undercover help" >&2; exit 1; }
echo "$help_output" | grep -qi -- "--temporary" || { echo "ERROR: '--temporary' not found in undercover help" >&2; exit 1; }
echo "$help_output" | grep -qi -- "--startup" || { echo "ERROR: '--startup' not found in undercover help" >&2; exit 1; }

source "$REPO_ROOT/scripts/common.sh"
SETTINGS_CONF="$(undercover_settings_file)"

"$UNDERCOVER" --persistent
grep -q "^DISGUISE_PERSISTENT=true" "$SETTINGS_CONF" || { echo "ERROR: DISGUISE_PERSISTENT not set to true in $SETTINGS_CONF" >&2; exit 1; }

"$UNDERCOVER" --temporary
grep -q "^DISGUISE_PERSISTENT=false" "$SETTINGS_CONF" || { echo "ERROR: DISGUISE_PERSISTENT not set to false in $SETTINGS_CONF" >&2; exit 1; }

startup_res=$("$UNDERCOVER" --startup 2>&1 || true)
if [[ "$startup_res" == *"Unknown option"* ]]; then
  echo "ERROR: --startup failed with unknown option: $startup_res" >&2
  exit 1
fi

echo "Mode switching tests passed!"
