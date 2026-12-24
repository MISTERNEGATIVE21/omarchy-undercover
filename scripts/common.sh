#!/usr/bin/env bash
#
# Omarchy Undercover - Core Utilities & Rollback Engine
# SPDX-License-Identifier: GPL-3.0-or-later
#
# omarchy:summary=Core transactional engine and utility functions for Omarchy Undercover
# omarchy:args=[internal-library]

# ponytail: simple include guard prevents re-sourcing 500+ lines
[[ -n "${_UNDERCOVER_COMMON_SH_LOADED:-}" ]] && return 0
_UNDERCOVER_COMMON_SH_LOADED=1

if [[ -z "${SCRIPT_DIR:-}" || ! -f "${SCRIPT_DIR}/common.sh" ]]; then
    _C_SRC="${BASH_SOURCE[0]}"
    while [ -h "$_C_SRC" ]; do
        _C_DIR="$(cd -P "$(dirname "$_C_SRC")" && pwd)"
        _C_SRC="$(readlink "$_C_SRC")"
        [[ $_C_SRC != /* ]] && _C_SRC="$_C_DIR/$_C_SRC"
    done
    SCRIPT_DIR="$(cd -P "$(dirname "$_C_SRC")" && pwd)"
    unset _C_SRC _C_DIR
fi

if [[ -n "${SCRIPT_DIR:-}" && -d "${SCRIPT_DIR}" ]]; then
    if [[ ":$PATH:" != *":${SCRIPT_DIR}:"* ]]; then
        PATH="${SCRIPT_DIR}:${PATH}"
    fi
    if [[ ! -e "$HOME/.local/bin/omarchy-undercover" && ! -L "$HOME/.local/bin/omarchy-undercover" && -f "${SCRIPT_DIR}/omarchy-undercover" ]]; then
        mkdir -p "$HOME/.local/bin"
        ln -s "${SCRIPT_DIR}/omarchy-undercover" "$HOME/.local/bin/omarchy-undercover" 2>/dev/null || true
    fi
fi

# Standard output helpers
msg() {
    echo -e "\e[32m✔\e[0m  $1"
    notify_omarchy "Omarchy Undercover" "$1" "󰖔" "normal"
}

warn() {
    echo -e "\e[33m⚠\e[0m  $1" >&2
    notify_omarchy "Omarchy Undercover Warning" "$1" "󰀦" "normal"
}

error() {
    echo -e "\e[31m✖\e[0m  $1" >&2
    notify_omarchy "Omarchy Undercover Error" "$1" "󰅙" "critical"
    exit 1
}

command_exists() { command -v "$1" &>/dev/null; }

# Prevents Quickshell logging from exhausting tmpfs $XDG_RUNTIME_DIR (/run/user/1000)
cleanup_runtime_dir() {
    local rtd="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    if [[ -d "$rtd/quickshell/by-id" ]]; then
        find "$rtd/quickshell/by-id" -type f \( -name "log.log" -o -name "log.qslog" \) -size +10M -exec truncate -s 0 {} + 2>/dev/null || true
    fi
}

# Omarchy Native Notification Helper
notify_omarchy() {
    local headline="$1"
    local body="${2:-}"
    local glyph="${3:-󰖔}"
    local urgency="${4:-normal}"

    if command_exists omarchy-notification-send; then
        omarchy-notification-send "$headline" "$body" -g "$glyph" -u "$urgency" 2>/dev/null || true
    elif command_exists notify-send; then
        notify-send -u "$urgency" "$headline" "$body" 2>/dev/null || true
    fi
}

# ---------------------------------------------------------------------------
# Omarchy Version & Shell Backend Auto-Detection
# ---------------------------------------------------------------------------

detect_omarchy_version() {
    local ver=""
    if command_exists omarchy; then
        ver=$(omarchy version 2>/dev/null | head -n 1 || true)
    fi
    if [[ -z "$ver" && -f "/usr/share/omarchy/version" ]]; then
        ver=$(cat "/usr/share/omarchy/version" 2>/dev/null | head -n 1 || true)
    fi
    if [[ -z "$ver" && -n "${OMARCHY_PATH:-}" && -f "${OMARCHY_PATH}/version" ]]; then
        ver=$(cat "${OMARCHY_PATH}/version" 2>/dev/null | head -n 1 || true)
    fi

    if [[ -n "$ver" ]]; then
        echo "$ver"
    else
        echo "legacy"
    fi
}

get_omarchy_major_version() {
    local full_ver
    full_ver=$(detect_omarchy_version)
    if [[ "$full_ver" =~ ^([0-9]+) ]]; then
        echo "${BASH_REMATCH[1]}"
    else
        echo "0"
    fi
}

is_quickshell_supported() {
    local major
    major=$(get_omarchy_major_version)
    if (( major >= 4 )); then
        return 0
    fi
    if command_exists omarchy-shell || command_exists quickshell; then
        if [[ -d "/usr/share/omarchy/shell" || -f "$HOME/.config/omarchy/shell.json" ]]; then
            return 0
        fi
    fi
    return 1
}

detect_shell_backend() {
    local pref
    pref=$(read_setting "SHELL_BACKEND" "auto")

    case "$pref" in
        quickshell|qs|omarchy-shell)
            echo "quickshell"
            return 0
            ;;
        waybar|legacy)
            echo "waybar"
            return 0
            ;;
        auto|*)
            if is_quickshell_supported; then
                echo "quickshell"
            elif command_exists waybar; then
                echo "waybar"
            elif is_quickshell_supported; then
                echo "quickshell"
            else
                echo "waybar"
            fi
            return 0
            ;;
    esac
}

# ---------------------------------------------------------------------------
# Omarchy System Reload & Bar Helpers
# ---------------------------------------------------------------------------

omarchy_reload_waybar() {
    # 1. Kill any existing waybar processes
    pkill -9 -x waybar 2>/dev/null || true
    local retry=0
    while pgrep -x waybar >/dev/null && [[ $retry -lt 8 ]]; do
        sleep 0.05
        ((retry++))
    done
    pkill -9 -x waybar 2>/dev/null || true
    sleep 0.15

    # 2. Launch single instance
    local log_dir="${XDG_RUNTIME_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}}/omarchy-undercover"
    mkdir -p -m 0700 "$log_dir" 2>/dev/null || true
    nohup waybar >"$log_dir/waybar.log" 2>&1 &
    disown 2>/dev/null || true

    # 3. Strict Self-Check: Enforce singleton
    sleep 0.35
    local pids=($(pgrep -x waybar))
    if [[ ${#pids[@]} -gt 1 ]]; then
        for ((i=1; i<${#pids[@]}; i++)); do
            kill -9 "${pids[$i]}" 2>/dev/null || true
        done
    elif [[ ${#pids[@]} -eq 0 ]]; then
        nohup waybar >"$log_dir/waybar.log" 2>&1 &
        disown 2>/dev/null || true
    fi
}

omarchy_reload_quickshell() {
    # Kill any leftover waybar processes so they do not overlap with quickshell
    pkill -9 -x waybar 2>/dev/null || true

    # Terminate any duplicate omarchy-launch-shell supervisors to prevent double bars
    local supervisors=()
    supervisors=($(pgrep -f "omarchy-launch-shell" 2>/dev/null || true))
    if (( ${#supervisors[@]} > 1 )); then
        pkill -TERM -f "omarchy-launch-shell" 2>/dev/null || true
        sleep 0.3
        pkill -9 -f "omarchy-launch-shell" 2>/dev/null || true
        while timeout 2 quickshell kill -p "/usr/share/omarchy/shell" --any-display >/dev/null 2>&1; do :; done
        pkill -9 -f "quickshell.*omarchy/shell" 2>/dev/null || true
        if command_exists omarchy; then
            omarchy restart shell 2>/dev/null || true
        elif command_exists omarchy-restart-shell; then
            omarchy-restart-shell 2>/dev/null || true
        fi
        return 0
    fi

    if command_exists omarchy-shell && omarchy-shell shell ping >/dev/null 2>&1; then
        omarchy-shell shell reloadConfig >/dev/null 2>&1 || true
    else
        # When restarting, terminate old supervisor first so dispatch does not leak duplicates
        pkill -TERM -f "omarchy-launch-shell" 2>/dev/null || true
        sleep 0.2
        if command_exists omarchy; then
            omarchy restart shell 2>/dev/null || true
        elif command_exists omarchy-restart-shell; then
            omarchy-restart-shell 2>/dev/null || true
        fi
    fi
}

omarchy_reload_bar() {
    local backend
    backend=$(detect_shell_backend)
    if [[ "$backend" == "quickshell" ]]; then
        omarchy_reload_quickshell
    else
        omarchy_reload_waybar
    fi
}

omarchy_toggle_bar() {
    local backend
    backend=$(detect_shell_backend)
    if [[ "$backend" == "quickshell" ]]; then
        if command_exists omarchy; then
            omarchy toggle bar 2>/dev/null || true
        elif command_exists omarchy-toggle-bar; then
            omarchy-toggle-bar 2>/dev/null || true
        elif command_exists omarchy-toggle; then
            omarchy-toggle bar-off toggle 2>/dev/null || true
        else
            pkill -SIGUSR1 -x waybar 2>/dev/null || true
        fi
    else
        pkill -SIGUSR1 -x waybar 2>/dev/null || true
    fi
}

omarchy_reload_hyprland() {
    if command_exists omarchy-restart-hyprctl; then
        omarchy-restart-hyprctl 2>/dev/null || true
    elif command_exists hyprctl; then
        hyprctl reload 2>/dev/null || true
    fi
}

omarchy_reload_mako() {
    if command_exists omarchy-restart-mako; then
        omarchy-restart-mako 2>/dev/null || true
    elif command_exists makoctl; then
        makoctl reload 2>/dev/null || true
    fi
}

# Set the GNOME/GTK interface theme, falling back to direct gsettings when the
# Omarchy theme helper is unavailable or silently fails.
omarchy_set_gnome_theme() {
    local theme="$1"
    local icon_theme="$2"
    local cursor_theme="$3"
    local cursor_size="${4:-24}"

    if command_exists omarchy-theme-set-gnome; then
        omarchy-theme-set-gnome "$theme" 2>/dev/null || true
    fi

    if command_exists gsettings; then
        [[ -n "$theme" ]] && gsettings set org.gnome.desktop.interface gtk-theme "$theme" 2>/dev/null || true
        [[ -n "$icon_theme" ]] && gsettings set org.gnome.desktop.interface icon-theme "$icon_theme" 2>/dev/null || true
        [[ -n "$cursor_theme" ]] && gsettings set org.gnome.desktop.interface cursor-theme "$cursor_theme" 2>/dev/null || true
        [[ -n "$cursor_size" ]] && gsettings set org.gnome.desktop.interface cursor-size "$cursor_size" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" 2>/dev/null || true
    fi

    if command_exists hyprctl; then
        hyprctl setcursor "$cursor_theme" "$cursor_size" 2>/dev/null || true
    fi
}

# Backup/Restore Helpers
backup_config_dir() {
    local dir_name="$1"
    local backup_target_dir="$2"
    local source_dir="$HOME/.config/$dir_name"

    mkdir -p "$backup_target_dir"
    if [[ -d "$source_dir" ]]; then
        if [[ "$backup_target_dir" == "$source_dir"* ]]; then
            mkdir -p "$backup_target_dir/$dir_name"
            for item in "$source_dir"/*; do
                local base
                base="$(basename "$item")"
                if [[ "$base" != "plugins" && "$base" != "backups" ]]; then
                    cp -a "$item" "$backup_target_dir/$dir_name/" 2>/dev/null || true
                fi
            done
        else
            cp -a "$source_dir" "$backup_target_dir/$dir_name"
        fi
    else
        touch "$backup_target_dir/.absent_$dir_name"
    fi
}

restore_config_dir() {
    local dir_name="$1"
    local backup_target_dir="$2"

    # Directory traversal defense: ensure dir_name is a clean relative basename
    if [[ -z "$dir_name" || "$dir_name" == *".."* || "$dir_name" == *"/"* || "$dir_name" == *"\\"* ]]; then
        return 1
    fi

    local source_dir="$HOME/.config/$dir_name"

    if [[ -f "$backup_target_dir/.absent_$dir_name" ]]; then
        # Never rm -rf an entire user configuration directory; remove only if empty.
        rmdir "$source_dir" 2>/dev/null || true
    elif [[ -d "$backup_target_dir/$dir_name" ]]; then
        # Merge backed-up files into $source_dir without deleting files added since the backup.
        mkdir -p "$source_dir"
        cp -a --remove-destination "$backup_target_dir/$dir_name/." "$source_dir/" 2>/dev/null || true
    fi
}

# Exact bar-widget IDs shipped in widgets/*.qml (never match arbitrary mac-/win11- prefixes)
UNDERCOVER_WIDGET_IDS_JQ='["mac-apple","mac-appmenu","mac-battery","mac-bluetooth","mac-clock","mac-controlcenter","mac-dock","mac-hiddenbar","mac-siri","mac-sound","mac-spotlight","mac-stagemanager","mac-wifi","win11-actioncenter","win11-clock","win11-copilot","win11-search","win11-showdesktop","win11-start","win11-taskbar","win11-taskview","win11-weather"]'

# Return 0 only if shell.json contains an actual omarchy-undercover bar widget entry.
shell_json_has_camouflage_widgets() {
    local shell_json="$1"
    [[ -f "$shell_json" ]] || return 1
    command_exists jq || return 1

    jq -e --argjson ids "$UNDERCOVER_WIDGET_IDS_JQ" '
        [(.bar.layout // {})[]? | arrays | .[]? | objects
         | select(
             ((.id // "") as $id | $ids | index($id)) != null
             and ((.source // "") == "" or ((.source // "") | test("(omarchy-undercover|plugins/undercover)/widgets/")))
           )]
        | length > 0
    ' "$shell_json" >/dev/null 2>&1
}

# Strip only actual omarchy-undercover camouflage widget objects from .bar.layout,
# leaving all unrelated plugins, string arrays, and third-party IDs intact.
shell_json_strip_camouflage_widgets() {
    local src="$1"
    local dst="$2"
    [[ -f "$src" ]] || return 1
    command_exists jq || return 1

    jq --argjson ids "$UNDERCOVER_WIDGET_IDS_JQ" '
        ([(.bar.layout // {})[]? | arrays | .[]? | objects
          | select(
              ((.id // "") as $id | $ids | index($id)) != null
              and ((.source // "") == "" or ((.source // "") | test("(omarchy-undercover|plugins/undercover)/widgets/")))
            )] | length > 0) as $tainted
        | .bar.layout = (
            (.bar.layout // {}) | with_entries(
              if (.value | type) == "array" then
                .value |= map(
                  if (type == "object")
                     and (((.id // "") as $id | $ids | index($id)) != null)
                     and ((.source // "") == "" or ((.source // "") | test("(omarchy-undercover|plugins/undercover)/widgets/")))
                  then empty
                  else . end
                )
              else . end
            )
          )
        | if $tainted then
            .bar.transparent = false
            | .bar.position = "top"
            | if (.bar.centerAnchor // "") == "" then .bar.centerAnchor = "omarchy.clock" else . end
          else
            .
          end
    ' "$src" > "$dst" 2>/dev/null
}

# Snapshot a single managed config file relative to base_dir (default: ~/.config)
snapshot_managed_file() {
    local rel_path="$1"
    local snapshot_dir="$2"
    local base_dir="${3:-$HOME/.config}"

    if [[ -z "$rel_path" || "$rel_path" == /* || "$rel_path" == *".."* || "$rel_path" == *"\\"* ]]; then
        return 1
    fi

    local src="$base_dir/$rel_path"
    local marker_name="${rel_path//\//_}"
    local absent_dir="$snapshot_dir/.absent"

    if [[ -e "$src" || -L "$src" ]]; then
        mkdir -p "$snapshot_dir/$(dirname "$rel_path")"
        cp -a --remove-destination "$src" "$snapshot_dir/$rel_path"
        rm -f "$absent_dir/$marker_name"
    else
        mkdir -p "$absent_dir"
        touch "$absent_dir/$marker_name"
        rm -f "$snapshot_dir/$rel_path"
    fi
}

# Restore a single managed config file from snapshot_dir (or optional fallback_dir),
# without deleting or overwriting unrelated files in the parent directory.
restore_managed_file() {
    local rel_path="$1"
    local snapshot_dir="$2"
    local base_dir="${3:-$HOME/.config}"
    local fallback_dir="${4:-}"
    local fallback_rel="${5:-$rel_path}"

    if [[ -z "$rel_path" || "$rel_path" == /* || "$rel_path" == *".."* || "$rel_path" == *"\\"* ]]; then
        return 1
    fi

    local dst="$base_dir/$rel_path"
    local marker_name="${rel_path//\//_}"

    if [[ -n "$snapshot_dir" && ( -e "$snapshot_dir/$rel_path" || -L "$snapshot_dir/$rel_path" ) ]]; then
        mkdir -p "$(dirname "$dst")"
        cp -a --remove-destination "$snapshot_dir/$rel_path" "$dst"
        return 0
    elif [[ -n "$snapshot_dir" && -f "$snapshot_dir/.absent/$marker_name" ]]; then
        rm -f "$dst"
        local parent
        parent=$(dirname "$dst")
        if [[ "$parent" != "$base_dir" && "$parent" != "/" ]]; then
            rmdir "$parent" 2>/dev/null || true
        fi
        return 0
    fi

    if [[ -n "$fallback_dir" && ( -e "$fallback_dir/$fallback_rel" || -L "$fallback_dir/$fallback_rel" ) ]]; then
        mkdir -p "$(dirname "$dst")"
        cp -a --remove-destination "$fallback_dir/$fallback_rel" "$dst"
        return 0
    fi

    return 1
}

# Return 0 only if dest is a symlink owned by omarchy-undercover.
# Never treats regular files, directories, or unrelated symlinks as owned.
is_undercover_bin_entry() {
    local dest="$1"
    local name="${2:-$(basename "$dest")}"
    local plugin_dir="${3:-}"
    local repo_root="${4:-}"

    [[ -L "$dest" ]] || return 1

    local raw_target resolved_target
    raw_target=$(readlink "$dest" 2>/dev/null || true)
    resolved_target=$(readlink -m "$dest" 2>/dev/null || readlink -f "$dest" 2>/dev/null || true)

    local cand
    for cand in "$raw_target" "$resolved_target"; do
        [[ -n "$cand" ]] || continue
        if [[ -n "$plugin_dir" ]]; then
            local p_real
            p_real=$(readlink -m "$plugin_dir/scripts/$name" 2>/dev/null || true)
            if [[ "$cand" == "$plugin_dir/scripts/$name" || ( -n "$p_real" && "$cand" == "$p_real" ) ]]; then
                return 0
            fi
        fi
        if [[ -n "$repo_root" ]]; then
            local r_real
            r_real=$(readlink -m "$repo_root/scripts/$name" 2>/dev/null || true)
            if [[ "$cand" == "$repo_root/scripts/$name" || ( -n "$r_real" && "$cand" == "$r_real" ) ]]; then
                return 0
            fi
        fi
        case "$cand" in
            */omarchy-undercover/scripts/"$name"|*/plugins/undercover/scripts/"$name"|/usr/share/omarchy-undercover/scripts/"$name")
                return 0
                ;;
        esac
        if [[ "$cand" == */scripts/"$name" ]]; then
            local cand_root
            cand_root=$(dirname "$(dirname "$cand")")
            if [[ -f "$cand_root/manifest.json" ]] && command_exists jq; then
                if [[ "$(jq -r '.id // empty' "$cand_root/manifest.json" 2>/dev/null || true)" == "omarchy-undercover" ]]; then
                    return 0
                fi
            fi
        fi
    done

    return 1
}

# Remove only ~/.local/bin symlinks verified to belong to omarchy-undercover.
cleanup_undercover_bin_links() {
    local plugin_dir="${1:-}"
    local repo_root="${2:-}"
    local state_dir="${3:-}"
    local bin_dir="$HOME/.local/bin"

    [[ -d "$bin_dir" ]] || return 0

    local entry name
    for entry in "$bin_dir"/*; do
        [[ -L "$entry" ]] || continue
        name=$(basename "$entry")
        if is_undercover_bin_entry "$entry" "$name" "$plugin_dir" "$repo_root"; then
            rm -f "$entry" 2>/dev/null || true
        fi
    done

    if [[ -n "$state_dir" && -f "$state_dir/installed_bin_links" ]]; then
        while IFS= read -r recorded; do
            [[ -n "$recorded" && -L "$recorded" ]] || continue
            name=$(basename "$recorded")
            if is_undercover_bin_entry "$recorded" "$name" "$plugin_dir" "$repo_root"; then
                rm -f "$recorded" 2>/dev/null || true
            fi
        done < "$state_dir/installed_bin_links"
    fi
}

# Manifest Generator
create_manifest() {
    local backup_dir="$1"
    local timestamp
    timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    local gtk_theme=""
    local icon_theme=""
    local cursor_theme=""

    if command_exists gsettings; then
        gtk_theme=$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null | sed -e "s/^'//" -e "s/'$//")
        icon_theme=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | sed -e "s/^'//" -e "s/'$//")
        cursor_theme=$(gsettings get org.gnome.desktop.interface cursor-theme 2>/dev/null | sed -e "s/^'//" -e "s/'$//")
    fi

    cat <<EOF > "$backup_dir/manifest.json"
{
  "timestamp": "$timestamp",
  "omarchy_version": "$(detect_omarchy_version)",
  "shell_backend": "$(detect_shell_backend)",
  "gtk_theme": "$gtk_theme",
  "icon_theme": "$icon_theme",
  "cursor_theme": "$cursor_theme"
}
EOF
}

# Transactional Rollback Engine
rollback_transaction() {
    warn "Rolling back transaction..."
    if [[ -n "${BACKUP_DIR:-}" && -d "${BACKUP_DIR:-}" ]]; then
        for backup_item in "$BACKUP_DIR"/*; do
            if [[ -e "$backup_item" ]]; then
                item_name=$(basename "$backup_item")
                if [[ -d "$backup_item" ]]; then
                    restore_config_dir "$item_name" "$BACKUP_DIR"
                fi
            fi
        done
    fi
}

# ---------------------------------------------------------------------------
# Settings persistence (resolved inside official Omarchy plugin directory)
# ---------------------------------------------------------------------------
undercover_plugin_dir() {
    local base_dir="${SCRIPT_DIR:-.}"
    if [[ -f "$base_dir/manifest.json" ]]; then
        (cd "$base_dir" && pwd)
    elif [[ -f "$base_dir/../manifest.json" ]]; then
        (cd "$base_dir/.." && pwd)
    elif [[ -d "$HOME/.config/omarchy/plugins/omarchy-undercover" ]]; then
        echo "$HOME/.config/omarchy/plugins/omarchy-undercover"
    elif [[ -d "$HOME/.config/omarchy/plugins/undercover" ]]; then
        echo "$HOME/.config/omarchy/plugins/undercover"
    else
        echo "$HOME/.config/omarchy/plugins/omarchy-undercover"
    fi
}

undercover_config_dir() {
    local cdir="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy-undercover"
    mkdir -p "$cdir" 2>/dev/null || true
    echo "$cdir"
}

undercover_user_dir() {
    undercover_config_dir
}

undercover_state_dir() {
    local sdir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/undercover"
    mkdir -p "$sdir" 2>/dev/null || true
    echo "$sdir"
}

undercover_state_file() {
    echo "$(undercover_state_dir)/state"
}

undercover_settings_file() {
    local cdir
    cdir=$(undercover_config_dir)
    local ucfg="$cdir/settings.conf"
    if [[ ! -f "$ucfg" ]]; then
        local pdir
        pdir=$(undercover_plugin_dir)
        if [[ -f "$pdir/settings.conf" ]]; then
            cp -f "$pdir/settings.conf" "$ucfg" 2>/dev/null || touch "$ucfg" 2>/dev/null || true
        else
            touch "$ucfg" 2>/dev/null || true
        fi
    fi
    echo "$ucfg"
}

read_setting() {
    local key="$1" default="${2:-}"
    local file
    file=$(undercover_settings_file)
    local value="$default"
    if [[ -f "$file" ]]; then
        local found
        found=$(grep -E "^${key}=" "$file" 2>/dev/null | tail -1 | cut -d= -f2-)
        [[ -n "$found" ]] && value="$found"
    fi
    printf '%s' "$value"
}

write_setting() {
    local key="$1" value="$2"
    local file
    file=$(undercover_settings_file)
    mkdir -p "$(dirname "$file")"
    if [[ -f "$file" ]] && grep -qE "^${key}=" "$file"; then
        sed -i -E "s|^${key}=.*|${key}=${value}|" "$file"
    else
        printf '%s=%s\n' "$key" "$value" >> "$file"
    fi
}

# ---------------------------------------------------------------------------
# Hyprland integration (Omarchy toggle and Lua modules)
# ---------------------------------------------------------------------------

enable_undercover_hyprland() {
    local mode="${1:-windows}"
    local toggles_dir="$HOME/.local/state/omarchy/toggles/hypr"
    local plugin_root=""

    if [[ -f "${SCRIPT_DIR}/../manifest.json" ]]; then
        plugin_root="$(cd "${SCRIPT_DIR}/.." && pwd)"
    elif [[ -d "$HOME/omarchy-undercover" ]]; then
        plugin_root="$HOME/omarchy-undercover"
    elif [[ -d "$HOME/.config/omarchy/plugins/omarchy-undercover" ]]; then
        plugin_root="$HOME/.config/omarchy/plugins/omarchy-undercover"
    elif [[ -d "$HOME/.config/omarchy/plugins/undercover" ]]; then
        plugin_root="$HOME/.config/omarchy/plugins/undercover"
    fi

    # Synchronize configs to installed plugin directory so both locations stay aligned
    if [[ -d "$plugin_root" && "$plugin_root" != "$HOME/.config/omarchy/plugins/omarchy-undercover" ]]; then
        mkdir -p "$HOME/.config/omarchy/plugins/omarchy-undercover/configs/hypr"
        cp -f "$plugin_root/configs/hypr/"*.lua "$HOME/.config/omarchy/plugins/omarchy-undercover/configs/hypr/" 2>/dev/null || true
    fi

    mkdir -p "$toggles_dir"

    # Deploy undercover.lua to Omarchy dynamic toggles
    local src_toggle=""
    if [[ -f "$plugin_root/configs/hypr/undercover.lua" ]]; then
        src_toggle="$plugin_root/configs/hypr/undercover.lua"
    elif [[ -f "${SCRIPT_DIR}/../configs/hypr/undercover.lua" ]]; then
        src_toggle="${SCRIPT_DIR}/../configs/hypr/undercover.lua"
    fi
    if [[ -n "$src_toggle" ]]; then
        cp -f "$src_toggle" "$toggles_dir/undercover.lua"
        chmod 644 "$toggles_dir/undercover.lua"
    fi

    # In Omarchy, .conf is deprecated. Hyprland configuration strictly uses Lua modules.
    # Ensure any legacy .conf toggle is purged so Hyprland only evaluates undercover.lua.
    local undercover_conf="$toggles_dir/undercover.conf"
    rm -f "$undercover_conf"

    # Reset and reload titlebars plugin cleanly so button vector (m_vButtons) is initialized fresh
    if command_exists hyprctl; then
        local TITLEBARS="/usr/lib/omarchy-hyprland-titlebars/titlebars.so"
        if [[ -f "$TITLEBARS" ]]; then
            hyprctl plugin unload "$TITLEBARS" >/dev/null 2>&1 || true
            hyprctl plugin load "$TITLEBARS" >/dev/null 2>&1 || true
        fi
        # Reload hyprland cleanly so dynamic toggles and fresh hyprbars settings take effect
        hyprctl reload >/dev/null 2>&1 || true
    fi
}

disable_undercover_hyprland() {
    # In Omarchy mode, keep undercover.lua active in toggles so the toggle keybinding
    # remains available. undercover.lua checks active mode and only binds the toggle shortcut.
    enable_undercover_hyprland "omarchy"
}

uninstall_undercover_hyprland() {
    rm -f "$HOME/.local/state/omarchy/toggles/hypr/undercover.lua" \
          "$HOME/.local/state/omarchy/toggles/hypr/undercover.conf" 2>/dev/null || true
    if command_exists hyprctl; then
        hyprctl reload >/dev/null 2>&1 || true
    fi
}

enable_windows_hyprland() {
    enable_undercover_hyprland "windows"
}

disable_windows_hyprland() {
    disable_undercover_hyprland
}

