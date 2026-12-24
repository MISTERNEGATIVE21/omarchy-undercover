#!/usr/bin/env bash
# =============================================================================
# Test: Installer ~/.local/bin Ownership Safety & Non-Destructive Uninstall
# Verifies:
#   1. install.sh / --install checks ownership before touching ~/.local/bin and
#      preserves existing user scripts, foreign symlinks, and directories.
#   2. restore_config_dir() merges safely without rm -rf of user directories.
#   3. Mode switches & --uninstall preserve untouched config dirs, files added
#      since backup, post-backup user changes, and historical backup state.
#   4. --uninstall when in camouflage restores the latest pre-camouflage state
#      (not stale Day-1 baseline) for undercover-managed files only.
#   5. --purge removes plugin & state while preserving user desktop configs.
# =============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT

export HOME="$SANDBOX/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_STATE_HOME="$HOME/.local/state"
export XDG_CACHE_HOME="$HOME/.cache"
export XDG_RUNTIME_DIR="$SANDBOX/runtime"

STAGED_REPO="$SANDBOX/repo"
MOCK_BIN="$SANDBOX/mock_bin"
mkdir -p "$HOME/.local/bin" "$HOME/.config/omarchy" "$XDG_RUNTIME_DIR" "$STAGED_REPO" "$MOCK_BIN"

# Stage a lightweight copy of the plugin repo inside the sandbox
cp -a "$REPO_DIR/manifest.json" "$REPO_DIR/settings.conf" "$REPO_DIR/Widget.qml" "$REPO_DIR/Panel.qml" "$REPO_DIR/Service.qml" "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh" "$STAGED_REPO/"
cp -a "$REPO_DIR/scripts" "$STAGED_REPO/"
mkdir -p "$STAGED_REPO/configs"
cp -a "$REPO_DIR/configs/hypr" "$REPO_DIR/configs/shell" "$REPO_DIR/configs/fontconfig" "$REPO_DIR/configs/waybar" "$STAGED_REPO/configs/"
mkdir -p "$STAGED_REPO/configs/omarchy-theme"
for t in macos-dark macos-light windows11-dark windows11-light; do
  mkdir -p "$STAGED_REPO/configs/omarchy-theme/$t"
done

# Stub host desktop commands so tests never touch the live desktop session
for cmd in omarchy omarchy-shell omarchy-theme-set omarchy-theme-set-gnome hyprctl gsettings fc-cache killall pkill swaybg omarchy-notification-send notify-send omarchy-toggle omarchy-restart-hyprctl omarchy-restart-shell omarchy-restart-mako makoctl setsid; do
  cat > "$MOCK_BIN/$cmd" << 'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$MOCK_BIN/$cmd"
done
export PATH="$MOCK_BIN:$PATH"

echo "=== 1. Setting up pre-existing ~/.local/bin entries (user & foreign & undercover-owned) ==="
cat > "$HOME/.local/bin/yui" << 'EOF'
#!/usr/bin/env bash
echo "USER_CUSTOM_YUI"
EOF
chmod +x "$HOME/.local/bin/yui"

cat > "$HOME/.local/bin/omarchy-weather" << 'EOF'
#!/usr/bin/env bash
echo "USER_CUSTOM_WEATHER"
EOF
chmod +x "$HOME/.local/bin/omarchy-weather"

# User-owned bump-version regular file must also stay untouched
cat > "$HOME/.local/bin/bump-version" << 'EOF'
#!/usr/bin/env bash
echo "USER_BUMP_VERSION"
EOF
chmod +x "$HOME/.local/bin/bump-version"

# Foreign symlink pointing outside omarchy-undercover
mkdir -p "$SANDBOX/foreign/bin"
cat > "$SANDBOX/foreign/bin/my-browser" << 'EOF'
#!/usr/bin/env bash
echo "FOREIGN_BROWSER"
EOF
chmod +x "$SANDBOX/foreign/bin/my-browser"
ln -s "$SANDBOX/foreign/bin/my-browser" "$HOME/.local/bin/omarchy-browser"

# Dangling foreign symlink
ln -s "/opt/other-plugin/scripts/omarchy-mac-wifi" "$HOME/.local/bin/omarchy-mac-wifi"

# Existing directory colliding with a script name
mkdir -p "$HOME/.local/bin/omarchy-mac-sound/sub"
touch "$HOME/.local/bin/omarchy-mac-sound/keep.txt"

# Stale undercover-owned symlinks (including dangling and internal helper)
ln -s "/old/checkout/omarchy-undercover/scripts/omarchy-mac-dock" "$HOME/.local/bin/omarchy-mac-dock"
ln -s "/old/checkout/omarchy-undercover/scripts/common.sh" "$HOME/.local/bin/common.sh"
ln -s "$STAGED_REPO/scripts/omarchy-undercover" "$HOME/.local/bin/omarchy-undercover"

echo "=== 2. Running --install and verifying ~/.local/bin ownership & preservation ==="
cat > "$HOME/.config/omarchy/shell.json" << 'EOF'
{
  "version": 1,
  "bar": {
    "position": "top",
    "transparent": false,
    "centerAnchor": "omarchy.clock",
    "layout": {
      "left": [{ "id": "omarchy.menu" }],
      "center": [{ "id": "omarchy.clock" }],
      "right": [{ "id": "omarchy.tray" }]
    }
  },
  "plugins": ["custom-user-plugin"]
}
EOF

"$STAGED_REPO/install.sh" --right

PLUGIN_DIR="$HOME/.config/omarchy/plugins/omarchy-undercover"

# Verify user regular scripts preserved verbatim
[[ ! -L "$HOME/.local/bin/yui" ]] || { echo "FAIL: user regular file yui was overwritten with symlink!" >&2; exit 1; }
grep -q "USER_CUSTOM_YUI" "$HOME/.local/bin/yui" || { echo "FAIL: user yui content altered!" >&2; exit 1; }

[[ ! -L "$HOME/.local/bin/omarchy-weather" ]] || { echo "FAIL: user regular file omarchy-weather was overwritten!" >&2; exit 1; }
grep -q "USER_CUSTOM_WEATHER" "$HOME/.local/bin/omarchy-weather" || { echo "FAIL: user omarchy-weather content altered!" >&2; exit 1; }

[[ ! -L "$HOME/.local/bin/bump-version" ]] || { echo "FAIL: user bump-version was overwritten!" >&2; exit 1; }
grep -q "USER_BUMP_VERSION" "$HOME/.local/bin/bump-version" || { echo "FAIL: user bump-version content altered!" >&2; exit 1; }

# Verify foreign symlinks preserved
[[ "$(readlink "$HOME/.local/bin/omarchy-browser")" == "$SANDBOX/foreign/bin/my-browser" ]] || {
  echo "FAIL: foreign symlink omarchy-browser was overwritten!" >&2; exit 1;
}
[[ "$(readlink "$HOME/.local/bin/omarchy-mac-wifi")" == "/opt/other-plugin/scripts/omarchy-mac-wifi" ]] || {
  echo "FAIL: dangling foreign symlink omarchy-mac-wifi was overwritten!" >&2; exit 1;
}

# Verify colliding directory preserved
[[ -d "$HOME/.local/bin/omarchy-mac-sound/sub" && -f "$HOME/.local/bin/omarchy-mac-sound/keep.txt" ]] || {
  echo "FAIL: directory ~/.local/bin/omarchy-mac-sound was disturbed!" >&2; exit 1
}

# Verify undercover-owned symlinks updated to installed plugin dir & stale common.sh removed
[[ "$(readlink "$HOME/.local/bin/omarchy-undercover")" == "$PLUGIN_DIR/scripts/omarchy-undercover" ]] || {
  echo "FAIL: undercover-owned omarchy-undercover symlink was not updated to plugin dir!" >&2; exit 1;
}
[[ "$(readlink "$HOME/.local/bin/omarchy-mac-dock")" == "$PLUGIN_DIR/scripts/omarchy-mac-dock" ]] || {
  echo "FAIL: dangling undercover-owned symlink omarchy-mac-dock was not refreshed!" >&2; exit 1;
}
[[ ! -e "$HOME/.local/bin/common.sh" && ! -L "$HOME/.local/bin/common.sh" ]] || {
  echo "FAIL: stale undercover-owned common.sh symlink was not cleaned up!" >&2; exit 1;
}
echo "✔ Installer strictly preserves user scripts, foreign symlinks, and directories while updating undercover links."

echo "=== 3. Testing restore_config_dir() non-destructive behavior ==="
mkdir -p "$HOME/.config/test_absent_dir" "$HOME/.config/test_merge_dir" "$SANDBOX/test_bkp/test_merge_dir"
echo "user-created-later" > "$HOME/.config/test_absent_dir/later.conf"
touch "$SANDBOX/test_bkp/.absent_test_absent_dir"
echo "from-backup" > "$SANDBOX/test_bkp/test_merge_dir/a.conf"
echo "added-later" > "$HOME/.config/test_merge_dir/b.conf"

bash -c "
  export HOME='$HOME'
  source '$STAGED_REPO/scripts/common.sh'
  restore_config_dir 'test_absent_dir' '$SANDBOX/test_bkp'
  restore_config_dir 'test_merge_dir' '$SANDBOX/test_bkp'
"

[[ -f "$HOME/.config/test_absent_dir/later.conf" ]] || {
  echo "FAIL: restore_config_dir deleted directory containing user files despite .absent marker!" >&2; exit 1;
}
[[ -f "$HOME/.config/test_merge_dir/a.conf" && -f "$HOME/.config/test_merge_dir/b.conf" ]] || {
  echo "FAIL: restore_config_dir deleted extra user file b.conf during restore!" >&2; exit 1;
}
echo "✔ restore_config_dir() merges non-destructively without rm -rf."

echo "=== 4. Testing mode switching + post-backup user changes + --uninstall in Omarchy mode ==="
# Create rich user desktop configuration across all directories
mkdir -p "$HOME/.config/hypr" "$HOME/.config/waybar/scripts" "$HOME/.config/rofi" "$HOME/.config/wofi" \
         "$HOME/.config/mako" "$HOME/.config/alacritty" "$HOME/.config/fontconfig/conf.d" \
         "$HOME/.config/gtk-3.0" "$HOME/.config/gtk-4.0" "$HOME/.config/xsettingsd"

echo "-- hyprland v1" > "$HOME/.config/hypr/hyprland.lua"
echo '{"waybar":"v1"}' > "$HOME/.config/waybar/config.jsonc"
echo "/* waybar style v1 */" > "$HOME/.config/waybar/style.css"
echo "#!/bin/sh" > "$HOME/.config/waybar/scripts/custom.sh"
echo "rofi v1" > "$HOME/.config/rofi/config.rasi"
echo "wofi v1" > "$HOME/.config/wofi/style.css"
echo "mako v1" > "$HOME/.config/mako/config"
echo "alacritty v1" > "$HOME/.config/alacritty/alacritty.toml"
echo "<!-- fontconfig v1 -->" > "$HOME/.config/fontconfig/fonts.conf"
echo "<!-- user rule -->" > "$HOME/.config/fontconfig/conf.d/99-user.conf"
echo -e "[Settings]\ngtk-theme-name=UserThemeV1" > "$HOME/.config/gtk-3.0/settings.ini"
echo "/* user gtk3 css */" > "$HOME/.config/gtk-3.0/gtk.css"
echo "file:///home/user/Docs Docs" > "$HOME/.config/gtk-3.0/bookmarks"
echo -e "[Settings]\ngtk-theme-name=UserThemeV1" > "$HOME/.config/gtk-4.0/settings.ini"
echo 'Net/ThemeName "UserThemeV1"' > "$HOME/.config/xsettingsd/xsettingsd.conf"
echo 'gtk-theme-name="UserThemeV1"' > "$HOME/.gtkrc-2.0"

# Switch to macOS mode (takes Day-1 baseline + snapshots v1) then back to Omarchy
"$PLUGIN_DIR/scripts/omarchy-undercover" -mac
"$PLUGIN_DIR/scripts/omarchy-undercover" --disable

# Verify untouched directories/files stayed v1
grep -qF "hyprland v1" "$HOME/.config/hypr/hyprland.lua" || { echo "FAIL: hyprland.lua altered on mode roundtrip!" >&2; exit 1; }
grep -qF "/* user gtk3 css */" "$HOME/.config/gtk-3.0/gtk.css" || { echo "FAIL: gtk.css lost on mode roundtrip!" >&2; exit 1; }
grep -qF "<!-- user rule -->" "$HOME/.config/fontconfig/conf.d/99-user.conf" || { echo "FAIL: fontconfig conf.d lost!" >&2; exit 1; }
[[ -f "$HOME/.config/waybar/scripts/custom.sh" ]] || { echo "FAIL: waybar custom script lost!" >&2; exit 1; }

# User now modifies their Omarchy configs AFTER the baseline backup (v2)
echo "-- hyprland v2 (user edits after backup)" > "$HOME/.config/hypr/hyprland.lua"
echo '{"waybar":"v2"}' > "$HOME/.config/waybar/config.jsonc"
echo "/* user new extra css */" > "$HOME/.config/waybar/extra.css"
echo "rofi v2" > "$HOME/.config/rofi/config.rasi"
echo "wofi v2" > "$HOME/.config/wofi/style.css"
echo "mako v2" > "$HOME/.config/mako/config"
echo "alacritty v2" > "$HOME/.config/alacritty/alacritty.toml"
echo "<!-- fontconfig v2 -->" > "$HOME/.config/fontconfig/fonts.conf"
echo -e "[Settings]\ngtk-theme-name=UserThemeV2" > "$HOME/.config/gtk-3.0/settings.ini"
echo -e "[Settings]\ngtk-theme-name=UserThemeV2" > "$HOME/.config/gtk-4.0/settings.ini"
echo 'Net/ThemeName "UserThemeV2"' > "$HOME/.config/xsettingsd/xsettingsd.conf"
echo 'gtk-theme-name="UserThemeV2"' > "$HOME/.gtkrc-2.0"

# Run --uninstall while in normal Omarchy mode
"$PLUGIN_DIR/scripts/omarchy-undercover" --uninstall

# Verify ALL v2 user changes are preserved (not reverted to Day-1 baseline!)
grep -q "hyprland v2" "$HOME/.config/hypr/hyprland.lua" || { echo "FAIL: --uninstall overwrote hyprland.lua with old baseline!" >&2; exit 1; }
grep -q "v2" "$HOME/.config/waybar/config.jsonc" || { echo "FAIL: --uninstall overwrote waybar/config.jsonc with old baseline!" >&2; exit 1; }
[[ -f "$HOME/.config/waybar/extra.css" ]] || { echo "FAIL: --uninstall deleted waybar/extra.css!" >&2; exit 1; }
grep -q "rofi v2" "$HOME/.config/rofi/config.rasi" || { echo "FAIL: --uninstall overwrote rofi/config.rasi!" >&2; exit 1; }
grep -q "wofi v2" "$HOME/.config/wofi/style.css" || { echo "FAIL: --uninstall overwrote wofi/style.css!" >&2; exit 1; }
grep -q "mako v2" "$HOME/.config/mako/config" || { echo "FAIL: --uninstall overwrote mako/config!" >&2; exit 1; }
grep -q "alacritty v2" "$HOME/.config/alacritty/alacritty.toml" || { echo "FAIL: --uninstall overwrote alacritty.toml!" >&2; exit 1; }
grep -q "fontconfig v2" "$HOME/.config/fontconfig/fonts.conf" || { echo "FAIL: --uninstall overwrote fontconfig/fonts.conf!" >&2; exit 1; }
grep -q "UserThemeV2" "$HOME/.config/gtk-3.0/settings.ini" || { echo "FAIL: --uninstall overwrote gtk-3.0/settings.ini!" >&2; exit 1; }
grep -q "UserThemeV2" "$HOME/.config/gtk-4.0/settings.ini" || { echo "FAIL: --uninstall overwrote gtk-4.0/settings.ini!" >&2; exit 1; }
grep -q "UserThemeV2" "$HOME/.config/xsettingsd/xsettingsd.conf" || { echo "FAIL: --uninstall overwrote xsettingsd.conf!" >&2; exit 1; }
grep -q "UserThemeV2" "$HOME/.gtkrc-2.0" || { echo "FAIL: --uninstall overwrote .gtkrc-2.0!" >&2; exit 1; }

# Verify backup state was preserved by --uninstall
BASELINE_PATH=$(cat "$XDG_STATE_HOME/omarchy/undercover/baseline" 2>/dev/null || echo "")
[[ -n "$BASELINE_PATH" && -d "$BASELINE_PATH" ]] || {
  echo "FAIL: --uninstall deleted historical backup state!" >&2; exit 1;
}

# Verify shell.json removed omarchy-undercover while keeping custom-user-plugin
jq -e '.plugins | index("custom-user-plugin")' "$HOME/.config/omarchy/shell.json" >/dev/null || {
  echo "FAIL: --uninstall lost custom-user-plugin from shell.json!" >&2; exit 1;
}
if jq -e '.plugins // [] | index("omarchy-undercover")' "$HOME/.config/omarchy/shell.json" >/dev/null; then
  echo "FAIL: omarchy-undercover remained in shell.json plugins after --uninstall!" >&2; exit 1;
fi

# Verify ~/.local/bin cleanup removed undercover symlinks while preserving user/foreign entries
[[ ! -L "$HOME/.local/bin/omarchy-undercover" && ! -L "$HOME/.local/bin/omarchy-mac-dock" ]] || {
  echo "FAIL: undercover symlinks remained in ~/.local/bin after --uninstall!" >&2; exit 1;
}
grep -q "USER_CUSTOM_YUI" "$HOME/.local/bin/yui" || { echo "FAIL: user yui removed on --uninstall!" >&2; exit 1; }
grep -q "USER_CUSTOM_WEATHER" "$HOME/.local/bin/omarchy-weather" || { echo "FAIL: user omarchy-weather removed on --uninstall!" >&2; exit 1; }
[[ "$(readlink "$HOME/.local/bin/omarchy-browser")" == "$SANDBOX/foreign/bin/my-browser" ]] || {
  echo "FAIL: foreign symlink omarchy-browser removed on --uninstall!" >&2; exit 1;
}
[[ -f "$HOME/.local/bin/omarchy-mac-sound/keep.txt" ]] || {
  echo "FAIL: user directory ~/.local/bin/omarchy-mac-sound disturbed on --uninstall!" >&2; exit 1;
}
echo "✔ --uninstall in Omarchy mode preserved all v2 user changes, backups, and non-undercover bin entries."

echo "=== 5. Testing --uninstall while actively in camouflage mode (must restore v2, not Day-1 v1!) ==="
"$STAGED_REPO/install.sh" --left
"$PLUGIN_DIR/scripts/omarchy-undercover" -w11
"$PLUGIN_DIR/scripts/omarchy-undercover" --uninstall

# Must restore v2 (snapshot taken before -w11), NOT stale Day-1 v1!
grep -q "hyprland v2" "$HOME/.config/hypr/hyprland.lua" || { echo "FAIL: hyprland.lua overwritten on camouflage uninstall!" >&2; exit 1; }
grep -q "alacritty v2" "$HOME/.config/alacritty/alacritty.toml" || { echo "FAIL: alacritty.toml overwritten on camouflage uninstall!" >&2; exit 1; }
grep -q "rofi v2" "$HOME/.config/rofi/config.rasi" || { echo "FAIL: rofi/config.rasi overwritten on camouflage uninstall!" >&2; exit 1; }
grep -q "fontconfig v2" "$HOME/.config/fontconfig/fonts.conf" || { echo "FAIL: fontconfig/fonts.conf reverted to v1 instead of v2!" >&2; exit 1; }
grep -q "UserThemeV2" "$HOME/.config/gtk-3.0/settings.ini" || { echo "FAIL: gtk-3.0/settings.ini reverted to v1 instead of v2!" >&2; exit 1; }
grep -q "v2" "$HOME/.config/waybar/config.jsonc" || { echo "FAIL: waybar/config.jsonc reverted to v1 instead of v2!" >&2; exit 1; }
[[ -f "$HOME/.config/waybar/extra.css" ]] || { echo "FAIL: waybar/extra.css deleted on camouflage uninstall!" >&2; exit 1; }
[[ -d "$BASELINE_PATH" ]] || { echo "FAIL: --uninstall deleted backup state!" >&2; exit 1; }
echo "✔ --uninstall from active camouflage restored v2 managed files and preserved all user dirs & backups."

echo "=== 6. Testing --purge cleans state & plugin while preserving user configs ==="
"$STAGED_REPO/install.sh" --right
"$PLUGIN_DIR/scripts/omarchy-undercover" --purge

[[ ! -d "$XDG_STATE_HOME/omarchy/undercover" ]] || { echo "FAIL: --purge did not remove state dir!" >&2; exit 1; }
[[ ! -d "$PLUGIN_DIR" ]] || { echo "FAIL: --purge did not remove plugin dir!" >&2; exit 1; }
grep -q "hyprland v2" "$HOME/.config/hypr/hyprland.lua" || { echo "FAIL: --purge discarded hyprland.lua!" >&2; exit 1; }
grep -q "alacritty v2" "$HOME/.config/alacritty/alacritty.toml" || { echo "FAIL: --purge discarded alacritty.toml!" >&2; exit 1; }
grep -q "UserThemeV2" "$HOME/.config/gtk-3.0/settings.ini" || { echo "FAIL: --purge discarded gtk-3.0/settings.ini!" >&2; exit 1; }
grep -q "USER_CUSTOM_YUI" "$HOME/.local/bin/yui" || { echo "FAIL: --purge deleted user yui script!" >&2; exit 1; }

echo "=== 7. Testing .absent pre-camouflage cleanup & common.sh non-clobber ==="
rm -f "$HOME/.config/fontconfig/fonts.conf" "$HOME/.config/waybar/config.jsonc" "$HOME/.config/waybar/style.css"
"$STAGED_REPO/install.sh" --right
"$PLUGIN_DIR/scripts/omarchy-undercover" -w11
# Windows 11 mode wrote fonts.conf and waybar/config.jsonc; returning/uninstalling must clean only those files
"$PLUGIN_DIR/scripts/omarchy-undercover" --uninstall
[[ ! -e "$HOME/.config/fontconfig/fonts.conf" ]] || { echo "FAIL: camouflage-created fonts.conf was not removed!" >&2; exit 1; }
[[ ! -e "$HOME/.config/waybar/config.jsonc" ]] || { echo "FAIL: camouflage-created waybar/config.jsonc was not removed!" >&2; exit 1; }
grep -qF "<!-- user rule -->" "$HOME/.config/fontconfig/conf.d/99-user.conf" || { echo "FAIL: conf.d/99-user.conf was deleted!" >&2; exit 1; }
[[ -f "$HOME/.config/waybar/extra.css" ]] || { echo "FAIL: waybar/extra.css was deleted!" >&2; exit 1; }

# Verify sourcing common.sh never clobbers a non-executable file or foreign symlink in ~/.local/bin/omarchy-undercover
echo "user-script" > "$HOME/.local/bin/omarchy-undercover"
bash -c "
  export HOME='$HOME'
  unset _UNDERCOVER_COMMON_SH_LOADED
  source '$STAGED_REPO/scripts/common.sh'
"
[[ ! -L "$HOME/.local/bin/omarchy-undercover" ]] && grep -q "user-script" "$HOME/.local/bin/omarchy-undercover" || {
  echo "FAIL: sourcing common.sh overwrote existing ~/.local/bin/omarchy-undercover!" >&2; exit 1;
}

# Verify restore_managed_file never writes through a destination symlink
echo "ORIGINAL_TARGET" > "$SANDBOX/symlink_target.conf"
mkdir -p "$SANDBOX/snap/fontconfig" "$HOME/.config/fontconfig"
echo "SNAPSHOT_VALUE" > "$SANDBOX/snap/fontconfig/fonts.conf"
rm -f "$HOME/.config/fontconfig/fonts.conf"
ln -s "$SANDBOX/symlink_target.conf" "$HOME/.config/fontconfig/fonts.conf"
bash -c "
  export HOME='$HOME'
  source '$STAGED_REPO/scripts/common.sh'
  restore_managed_file 'fontconfig/fonts.conf' '$SANDBOX/snap' '$HOME/.config'
"
grep -q "ORIGINAL_TARGET" "$SANDBOX/symlink_target.conf" || {
  echo "FAIL: restore_managed_file wrote through destination symlink!" >&2; exit 1;
}
grep -q "SNAPSHOT_VALUE" "$HOME/.config/fontconfig/fonts.conf" || {
  echo "FAIL: restore_managed_file did not replace symlink with snapshot file!" >&2; exit 1;
}

# Verify backup_original_configs() and is_camouflage_active() do not treat third-party mac-/win11- IDs as camouflage
cat > "$HOME/.config/omarchy/shell.json" << 'EOF'
{
  "version": 1,
  "bar": {
    "position": "bottom",
    "transparent": true,
    "centerAnchor": "omarchy.clock",
    "layout": {
      "left": [{ "id": "omarchy.menu" }, { "id": "mac-style-switcher" }],
      "center": [{ "id": "omarchy.clock" }],
      "right": [{ "id": "win11-notes" }]
    }
  },
  "plugins": ["mac-style-switcher", "win11-notes"]
}
EOF
rm -f "$XDG_STATE_HOME/omarchy/undercover/state"
bash -c "
  export HOME='$HOME'
  export SCRIPT_DIR='$STAGED_REPO/scripts'
  export STATE_DIR='$XDG_STATE_HOME/omarchy/undercover'
  export STATE_FILE='$XDG_STATE_HOME/omarchy/undercover/state'
  export CONFIG_DIR='$PLUGIN_DIR'
  export BACKUP_DIR='$XDG_STATE_HOME/omarchy/undercover/backups'
  export BASELINE_FILE='$XDG_STATE_HOME/omarchy/undercover/baseline'
  source '$STAGED_REPO/scripts/common.sh'
  source <(sed -n '/^is_camouflage_active()/,/^}/p' '$STAGED_REPO/scripts/omarchy-undercover')
  source <(sed -n '/^backup_original_configs()/,/^}/p' '$STAGED_REPO/scripts/omarchy-undercover')
  if is_camouflage_active; then
    echo 'FAIL: unrelated mac-/win11- third-party plugins falsely triggered is_camouflage_active!' >&2
    exit 1
  fi
  backup_original_configs
  BKP=\$(cat \"\$BASELINE_FILE\")
  jq -e '.plugins | index(\"mac-style-switcher\") and index(\"win11-notes\")' \"\$BKP/omarchy/shell.json\" >/dev/null || {
    echo 'FAIL: backup_original_configs stripped unrelated mac-/win11- plugins!' >&2
    exit 1
  }
"

echo "🎉 PASS: All ~/.local/bin ownership, symlink safety, third-party ID preservation, and non-destructive uninstall tests passed!"
exit 0
