#!/usr/bin/env bash
# =============================================================================
# Test: Third-Party Plugin & Custom Layout Preservation Across Mode Switches
# Also verifies Widget.qml defaults to Omarchy mode when state file is missing
# =============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SANDBOX_HOME=$(mktemp -d)
trap 'rm -rf "$SANDBOX_HOME"' EXIT

export HOME="$SANDBOX_HOME"
export STATE_DIR="$HOME/.local/state/omarchy/undercover"
export CONFIG_DIR="$HOME/.config/omarchy/plugins/omarchy-undercover"
export BACKUP_DIR="$STATE_DIR/backups"
export BASELINE_FILE="$STATE_DIR/baseline"

mkdir -p "$HOME/.config/omarchy" "$STATE_DIR" "$CONFIG_DIR" "$BACKUP_DIR"

echo "=== 1. Setting up customized user shell.json with 3rd-party plugins ==="
cat << 'EOF' > "$HOME/.config/omarchy/shell.json"
{
  "version": 1,
  "bar": {
    "position": "top",
    "transparent": false,
    "centerAnchor": "omarchy.clock",
    "layout": {
      "left": [
        { "id": "custom-launcher" },
        { "id": "omarchy.workspaces" }
      ],
      "center": [
        { "id": "omarchy.clock" },
        { "id": "custom-pomodoro-timer" }
      ],
      "right": [
        { "id": "omarchy.tray" },
        { "id": "custom-weather-card" },
        { "id": "omarchy-undercover" }
      ]
    }
  },
  "plugins": [
    "custom-launcher",
    "custom-pomodoro-timer",
    "custom-weather-card",
    "omarchy-undercover"
  ]
}
EOF

echo "=== 2. Testing backup_original_configs() with undercover already on bar ==="
bash -c "
  export HOME='$SANDBOX_HOME'
  export SCRIPT_DIR='$REPO_DIR/scripts'
  export STATE_DIR='$STATE_DIR'
  export CONFIG_DIR='$CONFIG_DIR'
  export BACKUP_DIR='$BACKUP_DIR'
  export BASELINE_FILE='$BASELINE_FILE'

  source '$REPO_DIR/scripts/common.sh'
  source <(sed -n '/^backup_original_configs()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  backup_original_configs
"

BASELINE_PATH=$(cat "$BASELINE_FILE" 2>/dev/null || echo "")
if [[ -z "$BASELINE_PATH" || ! -f "$BASELINE_PATH/omarchy/shell.json" ]]; then
  echo "FAIL: Baseline shell.json was not created!" >&2
  exit 1
fi

echo "Verifying backed-up baseline shell.json..."
BACKED_UP_JSON="$BASELINE_PATH/omarchy/shell.json"

if ! grep -q "custom-pomodoro-timer" "$BACKED_UP_JSON"; then
  echo "FAIL: Baseline backup wiped user third-party plugins! Content:" >&2
  cat "$BACKED_UP_JSON" >&2
  exit 1
fi

if ! grep -q "custom-launcher" "$BACKED_UP_JSON"; then
  echo "FAIL: Baseline backup missing custom-launcher! Content:" >&2
  cat "$BACKED_UP_JSON" >&2
  exit 1
fi
echo "✔ Baseline successfully preserved user's custom shell.json despite omarchy-undercover presence."

echo "=== 3. Simulating switch to macOS mode (shell.json overwritten by camouflage) ==="
cat << 'EOF' > "$HOME/.config/omarchy/shell.json"
{
  "version": 1,
  "bar": {
    "position": "top",
    "transparent": true,
    "centerAnchor": "",
    "layout": {
      "left": [ { "id": "mac-apple" }, { "id": "mac-appmenu" } ],
      "center": [ { "id": "omarchy.media" } ],
      "right": [ { "id": "mac-battery" }, { "id": "mac-clock" } ]
    }
  },
  "plugins": [ "omarchy-undercover" ]
}
EOF

echo "=== 4. Simulating switch back to Omarchy mode (restoring from baseline) ==="
bash -c "
  export HOME='$SANDBOX_HOME'
  export SCRIPT_DIR='$REPO_DIR/scripts'
  export STATE_DIR='$STATE_DIR'
  export CONFIG_DIR='$CONFIG_DIR'
  export BACKUP_DIR='$BACKUP_DIR'
  export BASELINE_FILE='$BASELINE_FILE'

  source '$REPO_DIR/scripts/common.sh'
  source <(sed -n '/^restore_shell_from_baseline()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  restore_shell_from_baseline '$BASELINE_PATH'
"

RESTORED_JSON="$HOME/.config/omarchy/shell.json"
echo "Verifying restored shell.json..."

# Assert 3rd-party plugins are present
for p in "custom-launcher" "custom-pomodoro-timer" "custom-weather-card" "omarchy-undercover"; do
  if ! jq -e --arg p "$p" '.plugins // [] | index($p)' "$RESTORED_JSON" >/dev/null 2>&1; then
    echo "FAIL: Missing plugin '$p' in restored shell.json plugins array:" >&2
    cat "$RESTORED_JSON" >&2
    exit 1
  fi
done
echo "✔ All third-party plugins preserved in .plugins array."

# Assert custom widgets are present in layout
if ! grep -q "custom-launcher" "$RESTORED_JSON" || ! grep -q "custom-pomodoro-timer" "$RESTORED_JSON"; then
  echo "FAIL: Custom widgets missing from restored bar layout:" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
echo "✔ Custom widgets preserved in .bar.layout."

# Assert no mac-* widgets remain
if grep -q "mac-apple" "$RESTORED_JSON" || grep -q "mac-battery" "$RESTORED_JSON"; then
  echo "FAIL: Tainted mac-* widgets still in restored shell.json:" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
echo "✔ Camouflage widgets cleanly removed."

echo "=== 5. Testing Widget.qml defaults when state file is missing or empty ==="
# Verify Widget.qml static properties and fallback logic
if ! grep -q 'property string activeState: "omarchy"' "$REPO_DIR/Widget.qml"; then
  echo "FAIL: Widget.qml activeState does not default to 'omarchy'!" >&2
  exit 1
fi

if ! grep -q 'property string currentMode: "omarchy"' "$REPO_DIR/Widget.qml"; then
  echo "FAIL: Widget.qml currentMode does not default to 'omarchy'!" >&2
  exit 1
fi

if ! grep -q 'if (!raw) raw = "omarchy"' "$REPO_DIR/Widget.qml"; then
  echo "FAIL: Widget.qml updateFromState() does not default raw to 'omarchy'!" >&2
  exit 1
fi

echo "✔ Widget.qml defaults to omarchy mode and is visible when state file is absent."

echo "=== 6. Testing post-install shell.json changes via save_previous_desktop_state() ==="
# Simulate user installing ssupt/omarchy-audio-control, disabling omarchy.audio,
# placing omarchy-undercover at center index 0, and customizing bar.transparent / bar.position
cat << 'EOF' > "$HOME/.config/omarchy/shell.json"
{
  "version": 1,
  "bar": {
    "position": "bottom",
    "transparent": true,
    "centerAnchor": "omarchy.clock",
    "layout": {
      "left": [
        { "id": "omarchy.menu" },
        { "id": "omarchy.workspaces" }
      ],
      "center": [
        { "id": "omarchy-undercover" },
        { "id": "omarchy.clock" }
      ],
      "right": [
        { "id": "omarchy.tray" },
        { "id": "ssupt.omarchy-audio-control" }
      ]
    }
  },
  "plugins": [
    "omarchy-undercover",
    "ssupt.omarchy-audio-control"
  ],
  "disabledPlugins": [
    "omarchy.audio"
  ]
}
EOF
echo "omarchy" > "$STATE_DIR/state"

bash -c "
  export HOME='$SANDBOX_HOME'
  export SCRIPT_DIR='$REPO_DIR/scripts'
  export STATE_DIR='$STATE_DIR'
  export STATE_FILE='$STATE_DIR/state'
  export CONFIG_DIR='$CONFIG_DIR'
  export BACKUP_DIR='$BACKUP_DIR'
  export BASELINE_FILE='$BASELINE_FILE'

  source '$REPO_DIR/scripts/common.sh'
  source <(sed -n '/^save_previous_desktop_state()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  save_previous_desktop_state
"

if [[ ! -f "$STATE_DIR/previous_shell.json" ]]; then
  echo "FAIL: save_previous_desktop_state() did not snapshot previous_shell.json!" >&2
  exit 1
fi

# Simulate macOS camouflage overwriting shell.json AND entering mac-dark state
echo "mac-dark" > "$STATE_DIR/state"
cat << 'EOF' > "$HOME/.config/omarchy/shell.json"
{
  "version": 1,
  "bar": {
    "position": "top",
    "transparent": true,
    "centerAnchor": "",
    "layout": {
      "left": [ { "id": "mac-apple" }, { "id": "mac-appmenu" } ],
      "center": [ { "id": "omarchy.media" } ],
      "right": [ { "id": "mac-battery" }, { "id": "mac-clock" } ]
    }
  },
  "plugins": [ "omarchy-undercover" ],
  "disabledPlugins": [ "omarchy.dock" ]
}
EOF

# Switching mac -> win11 while in camouflage must NOT overwrite previous_shell.json
bash -c "
  export HOME='$SANDBOX_HOME'
  export SCRIPT_DIR='$REPO_DIR/scripts'
  export STATE_DIR='$STATE_DIR'
  export STATE_FILE='$STATE_DIR/state'
  export CONFIG_DIR='$CONFIG_DIR'
  export BACKUP_DIR='$BACKUP_DIR'
  export BASELINE_FILE='$BASELINE_FILE'

  source '$REPO_DIR/scripts/common.sh'
  source <(sed -n '/^save_previous_desktop_state()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  save_previous_desktop_state
"

if grep -q "mac-apple" "$STATE_DIR/previous_shell.json"; then
  echo "FAIL: save_previous_desktop_state() overwrote previous_shell.json with camouflage config!" >&2
  exit 1
fi

# Restore back to Omarchy (stale baseline still exists, previous_shell.json must win)
bash -c "
  export HOME='$SANDBOX_HOME'
  export SCRIPT_DIR='$REPO_DIR/scripts'
  export STATE_DIR='$STATE_DIR'
  export STATE_FILE='$STATE_DIR/state'
  export CONFIG_DIR='$CONFIG_DIR'
  export BACKUP_DIR='$BACKUP_DIR'
  export BASELINE_FILE='$BASELINE_FILE'

  source '$REPO_DIR/scripts/common.sh'
  source <(sed -n '/^restore_shell_from_baseline()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  restore_shell_from_baseline '$BASELINE_PATH'
"

if ! jq -e '.plugins | index("ssupt.omarchy-audio-control")' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: Post-install plugin ssupt.omarchy-audio-control was lost on restore!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if ! jq -e '.disabledPlugins | index("omarchy.audio")' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: disabledPlugins entry for omarchy.audio was lost on restore!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if [[ "$(jq -r '.bar.layout.center[0].id' "$RESTORED_JSON")" != "omarchy-undercover" ]]; then
  echo "FAIL: omarchy-undercover exact bar slot (center[0]) was not preserved!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if [[ "$(jq -r '.bar.position' "$RESTORED_JSON")" != "bottom" || "$(jq -r '.bar.transparent' "$RESTORED_JSON")" != "true" ]]; then
  echo "FAIL: User's Omarchy bar.position/bar.transparent were overwritten on clean snapshot restore!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if jq -e '.disabledPlugins // [] | index("omarchy-undercover")' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: omarchy-undercover ended up in disabledPlugins after restore!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
echo "✔ Post-install plugin changes, bar settings, and exact omarchy-undercover position preserved."

echo "=== 7. Testing tainted mac- shell.json sanitization keeps omarchy-undercover & unrelated mac-/win11- plugins ==="
cat << 'EOF' > "$HOME/.config/omarchy/shell.json.tainted"
{
  "version": 1,
  "bar": {
    "position": "top",
    "transparent": true,
    "centerAnchor": "",
    "layout": {
      "left": [ { "id": "omarchy.menu" }, { "id": "mac-apple" }, { "id": "win11-notes" } ],
      "center": [ { "id": "omarchy-undercover" }, { "id": "omarchy.clock" } ],
      "right": [ { "id": "mac-battery" }, { "id": "mac-apple", "source": "~/.config/omarchy/plugins/other/Apple.qml" }, { "id": "omarchy.tray" } ]
    }
  },
  "plugins": [ "omarchy-undercover", "mac-helper", "win11-notes" ],
  "disabledPlugins": [ "omarchy-undercover" ]
}
EOF
cp -f "$HOME/.config/omarchy/shell.json.tainted" "$STATE_DIR/previous_shell.json"

bash -c "
  export HOME='$SANDBOX_HOME'
  export SCRIPT_DIR='$REPO_DIR/scripts'
  export STATE_DIR='$STATE_DIR'
  export STATE_FILE='$STATE_DIR/state'
  export CONFIG_DIR='$CONFIG_DIR'
  export BACKUP_DIR='$BACKUP_DIR'
  export BASELINE_FILE='$BASELINE_FILE'

  source '$REPO_DIR/scripts/common.sh'
  source <(sed -n '/^restore_shell_from_baseline()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  restore_shell_from_baseline ''
"

if jq -e '[.bar.layout[]? | arrays | .[]? | objects | select((.id == "mac-apple" and (.source // "") == "") or .id == "mac-battery")] | length > 0' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: undercover camouflage widget entries survived sanitization!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if ! jq -e '.plugins | index("mac-helper") and index("win11-notes")' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: sanitize stripped unrelated third-party mac-helper/win11-notes plugin IDs!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if ! jq -e '[.bar.layout.left[]?.id] | index("win11-notes")' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: sanitize stripped unrelated third-party win11-notes widget!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if ! jq -e '[.bar.layout.right[]? | select(.id == "mac-apple" and .source == "~/.config/omarchy/plugins/other/Apple.qml")] | length == 1' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: sanitize stripped non-undercover widget sharing id mac-apple with external source!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if ! jq -e '.plugins | index("omarchy-undercover")' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: sanitize stripped omarchy-undercover from plugins!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if jq -e '.disabledPlugins // [] | index("omarchy-undercover")' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: omarchy-undercover remained in disabledPlugins!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if [[ "$(jq -r '.bar.layout.center[0].id' "$RESTORED_JSON")" != "omarchy-undercover" ]]; then
  echo "FAIL: sanitize stripped or moved omarchy-undercover widget!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
if [[ "$(jq -r '.bar.transparent' "$RESTORED_JSON")" != "false" ]]; then
  echo "FAIL: tainted mac- shell.json did not reset bar.transparent to false!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
echo "✔ Tainted sanitization strips only exact undercover widgets, preserves unrelated mac-/win11- plugins, and keeps omarchy-undercover enabled in place."

echo "=== 8. Testing mac-dock FileView does not use nonexistent .exists property ==="
if grep -qE "(stateWatcher|settingsWatcher)\.exists" "$REPO_DIR/configs/quickshell/mac-dock/shell.qml" "$REPO_DIR/widgets/mac-dock.qml"; then
  echo "FAIL: mac-dock still references nonexistent FileView.exists!" >&2
  exit 1
fi
echo "✔ mac-dock uses explicit onLoadFailed fallback tracking."

echo "=== 9. Testing UNDERCOVER_FORCE_BASELINE=1 restores install-time baseline ==="
bash -c "
  export HOME='$SANDBOX_HOME'
  export SCRIPT_DIR='$REPO_DIR/scripts'
  export STATE_DIR='$STATE_DIR'
  export STATE_FILE='$STATE_DIR/state'
  export CONFIG_DIR='$CONFIG_DIR'
  export BACKUP_DIR='$BACKUP_DIR'
  export BASELINE_FILE='$BASELINE_FILE'
  export UNDERCOVER_FORCE_BASELINE=1

  source '$REPO_DIR/scripts/common.sh'
  source <(sed -n '/^restore_shell_from_baseline()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  restore_shell_from_baseline '$BASELINE_PATH'
"
if ! jq -e '.plugins | index("custom-pomodoro-timer")' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: UNDERCOVER_FORCE_BASELINE=1 did not restore install-time baseline!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
echo "✔ UNDERCOVER_FORCE_BASELINE=1 correctly restores install-time baseline."

echo "🎉 PASS: All custom plugin preservation and widget visibility checks passed successfully!"
exit 0

