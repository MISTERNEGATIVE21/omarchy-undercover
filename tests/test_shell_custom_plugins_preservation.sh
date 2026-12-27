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

echo "=== 10. Testing live plugin settings & enablement changes made during camouflage (mac -> win11 -> omarchy) ==="
cat << 'EOF' > "$HOME/.config/omarchy/shell.json"
{
  "version": 1,
  "idle": {
    "screensaver": 600,
    "lock": 900
  },
  "dock": {
    "position": "bottom",
    "pinned": ["folio"]
  },
  "oldPlugin": {
    "enabled": true
  },
  "bar": {
    "position": "bottom",
    "transparent": false,
    "centerAnchor": "omarchy.clock",
    "layout": {
      "left": [
        { "id": "omarchy.menu" },
        { "id": "omarchy.workspaces" }
      ],
      "center": [
        { "id": "omarchy-undercover" },
        { "id": "omarchy.clock", "format": "HH:mm" }
      ],
      "right": [
        { "id": "omarchy.tray", "showPassive": true },
        { "id": "omarchy.media" }
      ]
    }
  },
  "plugins": [
    "omarchy-undercover",
    "keep.plugin",
    "remove.plugin",
    { "id": "opts.plugin", "mode": "auto", "count": 2 }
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
  source <(sed -n '/^apply_shell_mac()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')
  source <(sed -n '/^project_file()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')
  source <(sed -n '/^ensure_setting()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  save_previous_desktop_state
  apply_shell_mac
"

# Verify macOS entry preserved unrelated settings and plugins while camouflaged
jq -e '.idle.screensaver == 600 and .idle.lock == 900' "$RESTORED_JSON" >/dev/null || { echo "FAIL: apply_shell_mac overwrote idle!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.dock.pinned == ["folio"]' "$RESTORED_JSON" >/dev/null || { echo "FAIL: apply_shell_mac dropped dock settings!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '[.plugins[] | (if type == "object" then .id else . end)] | index("keep.plugin") and index("remove.plugin") and index("opts.plugin")' "$RESTORED_JSON" >/dev/null || { echo "FAIL: apply_shell_mac dropped plugins!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.disabledPlugins | index("omarchy.audio") and index("omarchy.dock")' "$RESTORED_JSON" >/dev/null || { echo "FAIL: apply_shell_mac dropped disabledPlugins!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.bar.layout.right[] | select(.id == "omarchy.tray" and .showPassive == true)' "$RESTORED_JSON" >/dev/null || { echo "FAIL: apply_shell_mac dropped inline widget settings!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }

# Simulate user changes while in macOS camouflage
echo "mac-dark" > "$STATE_DIR/state"
jq '
  .idle.lock = 1200
  | .dock.pinned += ["zen"]
  | .myPlugin = {"theme": "nord"}
  | del(.oldPlugin)
  | .plugins = ((.plugins | map(select((if type == "object" then .id else . end) != "remove.plugin") | if (type == "object" and .id == "opts.plugin") then .mode = "manual" else . end)) + ["added.plugin", {"id": "added.obj", "flag": true}])
  | .disabledPlugins = (((.disabledPlugins // []) - ["omarchy.audio"]) + ["omarchy.weather"] | unique)
  | .bar.layout.right = (.bar.layout.right | map(if .id == "omarchy.tray" then .showPassive = false | .maxIcons = 6 else . end) + [{"id": "thirdparty.note"}])
  | .bar.layout.center = (.bar.layout.center | map(select(.id != "omarchy.media")))
' "$RESTORED_JSON" > "$RESTORED_JSON.edit" && mv "$RESTORED_JSON.edit" "$RESTORED_JSON"

# Switch mac -> win11 while camouflaged (must not overwrite previous_shell.json or absorb edits into applied_shell.json)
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
  source <(sed -n '/^apply_shell_windows()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')
  source <(sed -n '/^apply_waybar_windows()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')
  source <(sed -n '/^project_file()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  save_previous_desktop_state
  apply_shell_windows
"

# Verify win11 kept user edits made in macOS mode
jq -e '.idle.lock == 1200 and .myPlugin.theme == "nord" and (.oldPlugin | not)' "$RESTORED_JSON" >/dev/null || { echo "FAIL: mac->win11 lost top-level edits!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '[.plugins[] | (if type == "object" then .id else . end)] | index("added.plugin") and (index("remove.plugin") | not)' "$RESTORED_JSON" >/dev/null || { echo "FAIL: mac->win11 lost plugin enablement edits!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.bar.layout.right[] | select(.id == "thirdparty.note")' "$RESTORED_JSON" >/dev/null || { echo "FAIL: mac->win11 lost added bar widget!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }

# Make one more edit while in Windows 11 mode
echo "win11-dark" > "$STATE_DIR/state"
jq '.bar.layout.right += [{"id": "win.extra.note"}]' "$RESTORED_JSON" > "$RESTORED_JSON.edit" && mv "$RESTORED_JSON.edit" "$RESTORED_JSON"

# Leave camouflage back to Omarchy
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

jq -e '.idle.screensaver == 600 and .idle.lock == 1200' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore discarded idle edit!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.dock.pinned == ["folio", "zen"]' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore discarded dock edit!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.myPlugin.theme == "nord" and (has("oldPlugin") | not)' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore discarded top-level plugin config add/delete!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '[.plugins[] | (if type == "object" then .id else . end)] | index("omarchy-undercover") and index("keep.plugin") and index("added.plugin") and index("added.obj") and (index("remove.plugin") | not)' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore discarded plugin enable/disable changes!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.plugins[] | select(type == "object" and .id == "opts.plugin" and .mode == "manual" and .count == 2)' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore discarded plugin object setting edit!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.plugins[] | select(type == "object" and .id == "added.obj" and .flag == true)' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore discarded added object plugin!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.disabledPlugins == ["omarchy.weather"]' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore failed to preserve disabledPlugins add/remove and drop managed omarchy.dock!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.bar.position == "bottom" and .bar.transparent == false and .bar.centerAnchor == "omarchy.clock"' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore failed to restore Omarchy bar appearance!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.bar.layout.right[] | select(.id == "omarchy.tray" and .showPassive == false and .maxIcons == 6)' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore discarded inline widget settings edit!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.bar.layout.right[] | select(.id == "thirdparty.note")' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore discarded mac-mode added widget!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.bar.layout.right[] | select(.id == "win.extra.note")' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore discarded win11-mode added widget!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.bar.layout.center[0].id == "omarchy-undercover" and .bar.layout.center[1].id == "omarchy.clock" and .bar.layout.center[1].format == "HH:mm"' "$RESTORED_JSON" >/dev/null || { echo "FAIL: restore lost original Omarchy bar layout or slot!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
if [[ -f "$STATE_DIR/applied_shell.json" ]]; then
  echo "FAIL: applied_shell.json was not cleaned up after restore!" >&2
  exit 1
fi
if jq -e '[.bar.layout[]? | arrays | .[]? | objects | select((.id // "") | test("^(mac|win11)-"))] | length > 0' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: camouflage widgets leaked into restored shell.json!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
echo "✔ All mac->win11->omarchy live edits preserved and camouflage-only changes reverted."

echo "=== 11. Testing omarchy.tray removal in macOS survives mac->win11->omarchy & legacy no-snapshot merge ==="
cat << 'EOF' > "$HOME/.config/omarchy/shell.json"
{
  "version": 1,
  "idle": { "screensaver": 600, "lock": 900 },
  "bar": {
    "position": "top",
    "transparent": false,
    "centerAnchor": "omarchy.clock",
    "layout": {
      "left": [ { "id": "omarchy.menu" } ],
      "center": [ { "id": "omarchy.clock" } ],
      "right": [ { "id": "omarchy-undercover" }, { "id": "omarchy.tray" } ]
    }
  },
  "plugins": [ "omarchy-undercover" ],
  "disabledPlugins": [ "omarchy.dock" ]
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
  source <(sed -n '/^apply_shell_mac()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')
  source <(sed -n '/^project_file()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  save_previous_desktop_state
  apply_shell_mac
"
echo "mac-dark" > "$STATE_DIR/state"
jq '.bar.layout.right = (.bar.layout.right | map(select(.id != "omarchy.tray")))' "$RESTORED_JSON" > "$RESTORED_JSON.edit" && mv "$RESTORED_JSON.edit" "$RESTORED_JSON"
bash -c "
  export HOME='$SANDBOX_HOME'
  export SCRIPT_DIR='$REPO_DIR/scripts'
  export STATE_DIR='$STATE_DIR'
  export STATE_FILE='$STATE_DIR/state'
  export CONFIG_DIR='$CONFIG_DIR'
  export BACKUP_DIR='$BACKUP_DIR'
  export BASELINE_FILE='$BASELINE_FILE'

  source '$REPO_DIR/scripts/common.sh'
  source <(sed -n '/^apply_shell_windows()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')
  source <(sed -n '/^apply_waybar_windows()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')
  source <(sed -n '/^project_file()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')
  source <(sed -n '/^restore_shell_from_baseline()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  apply_shell_windows
  restore_shell_from_baseline '$BASELINE_PATH'
"
if jq -e '[.bar.layout[]? | arrays | .[]? | select((if type == "object" then .id else . end) == "omarchy.tray")] | length > 0' "$RESTORED_JSON" >/dev/null; then
  echo "FAIL: omarchy.tray removal during macOS mode was reverted after win11->omarchy!" >&2
  cat "$RESTORED_JSON" >&2
  exit 1
fi
jq -e '.disabledPlugins | index("omarchy.dock")' "$RESTORED_JSON" >/dev/null || { echo "FAIL: pre-mode disabled omarchy.dock was lost!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }

# Legacy 2-way merge (no applied_shell.json): keeps custom idle over preset 150/300 while merging added plugin/disabledPlugins/top-level/widget settings
rm -f "$STATE_DIR/applied_shell.json"
cp -f "$RESTORED_JSON" "$STATE_DIR/previous_shell.json"
cat << 'EOF' > "$HOME/.config/omarchy/shell.json"
{
  "version": 1,
  "idle": { "screensaver": 150, "lock": 300 },
  "liveOnly": { "v": 42 },
  "bar": {
    "position": "top",
    "transparent": true,
    "centerAnchor": "",
    "layout": {
      "left": [ { "id": "mac-apple" } ],
      "center": [ { "id": "omarchy.media" } ],
      "right": [ { "id": "mac-clock" } ]
    }
  },
  "plugins": [ "omarchy-undercover", "legacy.added.plugin" ],
  "disabledPlugins": [ "omarchy.dock", "omarchy.elsewhen" ]
}
EOF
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
jq -e '.idle.screensaver == 600 and .idle.lock == 900' "$RESTORED_JSON" >/dev/null || { echo "FAIL: legacy 2-way merge overwrote custom idle with preset 150/300!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.liveOnly.v == 42' "$RESTORED_JSON" >/dev/null || { echo "FAIL: legacy 2-way merge dropped liveOnly key!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.plugins | index("legacy.added.plugin")' "$RESTORED_JSON" >/dev/null || { echo "FAIL: legacy 2-way merge dropped added plugin!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.disabledPlugins | index("omarchy.elsewhen") and index("omarchy.dock")' "$RESTORED_JSON" >/dev/null || { echo "FAIL: legacy 2-way merge dropped disabledPlugins change!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
echo "✔ Widget removal, pre-mode disabled omarchy.dock, and legacy 2-way merge all verified."

echo "=== 12. Testing system-default fallback preserves live changes ==="
EMPTY_BACKUP_DIR=$(mktemp -d)
rm -f "$STATE_DIR/previous_shell.json" "$STATE_DIR/applied_shell.json"
cat << 'EOF' > "$HOME/.config/omarchy/shell.json"
{
  "version": 1,
  "liveFallbackKey": true,
  "bar": {
    "position": "top",
    "transparent": true,
    "centerAnchor": "",
    "layout": {
      "left": [ { "id": "mac-apple" } ],
      "center": [],
      "right": [ { "id": "mac-clock" } ]
    }
  },
  "plugins": [ "omarchy-undercover", "fallback.added.plugin" ],
  "disabledPlugins": [ "omarchy.dock", "omarchy.agents" ]
}
EOF
bash -c "
  export HOME='$SANDBOX_HOME'
  export SCRIPT_DIR='$REPO_DIR/scripts'
  export STATE_DIR='$STATE_DIR'
  export STATE_FILE='$STATE_DIR/state'
  export CONFIG_DIR='$CONFIG_DIR'
  export BACKUP_DIR='$EMPTY_BACKUP_DIR'
  export BASELINE_FILE='$BASELINE_FILE'

  source '$REPO_DIR/scripts/common.sh'
  source <(sed -n '/^restore_shell_from_baseline()/,/^}/p' '$REPO_DIR/scripts/omarchy-undercover')

  restore_shell_from_baseline ''
"
rm -rf "$EMPTY_BACKUP_DIR"
jq -e '.liveFallbackKey == true' "$RESTORED_JSON" >/dev/null || { echo "FAIL: system-default fallback dropped liveFallbackKey!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.plugins | index("fallback.added.plugin")' "$RESTORED_JSON" >/dev/null || { echo "FAIL: system-default fallback dropped added plugin!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
jq -e '.disabledPlugins == ["omarchy.agents"]' "$RESTORED_JSON" >/dev/null || { echo "FAIL: system-default fallback dropped disabledPlugins edit!" >&2; cat "$RESTORED_JSON" >&2; exit 1; }
echo "✔ System-default fallback preserves live changes."

echo "🎉 PASS: All custom plugin preservation and widget visibility checks passed successfully!"
exit 0

