#!/usr/bin/env bash
# ==============================================================================
# Functional regression tests for minimize/restore & Hyprbars mode titlebars
# ==============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MIN_SCRIPT="$REPO_DIR/scripts/omarchy-undercover-minimize"
MAC_LUA="$REPO_DIR/configs/hypr/mac-mode.lua"
WIN_LUA="$REPO_DIR/configs/hypr/windows-mode.lua"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/state/omarchy/undercover" "$TMP/home/omarchy-undercover" \
         "$TMP/home/.config/omarchy-undercover" "$TMP/home/.local/state/omarchy/undercover"

# ---------------------------------------------------------------------------
# 1. Mock hyprctl functional tests for omarchy-undercover-minimize
# ---------------------------------------------------------------------------
cat > "$TMP/bin/hyprctl" <<'EOF'
#!/usr/bin/env python3
import json, os, re, sys

db_path = os.environ["MOCK_HYPR_DB"]
with open(db_path) as f:
    db = json.load(f)

def save():
    with open(db_path, "w") as f:
        json.dump(db, f)

args = sys.argv[1:]
if args == ["activewindow", "-j"]:
    act = db.get("active", "")
    w = next((c for c in db["clients"] if c["address"] == act and c["workspace"]["id"] > 0), {})
    print(json.dumps(w))
elif args == ["clients", "-j"]:
    print(json.dumps(db["clients"]))
elif args == ["activeworkspace", "-j"]:
    print(json.dumps({"id": db.get("active_ws", 1)}))
elif args[0] == "eval":
    m = re.search(r'workspace\s*=\s*"([^"]+)"', args[1])
    if m and m.group(1).isdigit():
        db["active_ws"] = int(m.group(1))
        save()
    print("ok")
elif args[0] == "dispatch":
    expr = " ".join(args[1:])
    m = re.search(r'hl\.dsp\.window\.move\(\{\s*window\s*=\s*"address:([^"]+)",\s*workspace\s*=\s*"([^"]+)"', expr)
    if m:
        addr, ws = m.group(1).lower(), m.group(2)
        for c in db["clients"]:
            if c["address"].lower() == addr:
                c["workspace"] = {"id": -98, "name": "special:minimized"} if ws == "special:minimized" else {"id": int(ws), "name": str(ws)}
                if db.get("active", "").lower() == addr and ws == "special:minimized":
                    db["active"] = ""
        save()
        print("ok")
        sys.exit(0)
    m = re.search(r'hl\.dsp\.window\.tag\(\{\s*tag\s*=\s*"([+-])([^"]+)",\s*window\s*=\s*"address:([^"]+)"', expr)
    if m:
        op, tag, addr = m.group(1), m.group(2), m.group(3).lower()
        for c in db["clients"]:
            if c["address"].lower() == addr:
                tags = c.setdefault("tags", [])
                if op == "+" and tag not in tags:
                    tags.append(tag)
                elif op == "-" and tag in tags:
                    tags.remove(tag)
        save()
        print("ok")
        sys.exit(0)
    m = re.search(r'hl\.dsp\.focus\(\{\s*window\s*=\s*"address:([^"]+)"', expr)
    if m:
        addr = m.group(1).lower()
        db["active"] = addr
        for c in db["clients"]:
            if c["address"].lower() == addr and c["workspace"]["id"] > 0:
                db["active_ws"] = c["workspace"]["id"]
        save()
        print("ok")
        sys.exit(0)
    print("ok")
else:
    print("ok")
EOF
chmod +x "$TMP/bin/hyprctl"

export PATH="$TMP/bin:$PATH"
export XDG_STATE_HOME="$TMP/state"
export MOCK_HYPR_DB="$TMP/db.json"

cat > "$MOCK_HYPR_DB" <<'EOF'
{
  "active": "0xaaa",
  "active_ws": 1,
  "clients": [
    {"address": "0xaaa", "mapped": true, "workspace": {"id": 1, "name": "1"}, "tags": []},
    {"address": "0xbbb", "mapped": true, "workspace": {"id": 2, "name": "2"}, "tags": []},
    {"address": "0xccc", "mapped": true, "workspace": {"id": 3, "name": "3"}, "tags": []},
    {"address": "0xddd", "mapped": true, "workspace": {"id": -98, "name": "special:minimized"}, "tags": ["omarchy-minimized-from-4"]}
  ]
}
EOF

python3 - "$MIN_SCRIPT" <<'PY'
import json, os, subprocess, sys
script = sys.argv[1]
db_path = os.environ["MOCK_HYPR_DB"]
def load():
    with open(db_path) as f: return json.load(f)
def set_active(addr, ws):
    d = load(); d["active"] = addr; d["active_ws"] = ws
    with open(db_path, "w") as f: json.dump(d, f)
def ws_of(addr):
    return next(c["workspace"]["id"] for c in load()["clients"] if c["address"] == addr)
def tags_of(addr):
    return next(c["tags"] for c in load()["clients"] if c["address"] == addr)

subprocess.run([script], check=True)
assert ws_of("0xaaa") == -98 and "omarchy-minimized-from-1" in tags_of("0xaaa")

# Minimizing B while A is minimized must minimize B and leave A minimized
set_active("0xbbb", 2)
subprocess.run([script], check=True)
assert ws_of("0xbbb") == -98 and ws_of("0xaaa") == -98 and "omarchy-minimized-from-2" in tags_of("0xbbb")

# Passing an unminimized address must minimize that window
subprocess.run([script, "0xccc"], check=True)
assert ws_of("0xccc") == -98 and "omarchy-minimized-from-3" in tags_of("0xccc")

# Passing a minimized address must restore to its saved workspace
set_active("", 3)
subprocess.run([script, "0xaaa"], check=True)
assert ws_of("0xaaa") == 1 and "omarchy-minimized-from-1" not in tags_of("0xaaa")
assert ws_of("0xbbb") == -98 and ws_of("0xccc") == -98

# No active window + no args restores last minimized window
set_active("", 2)
subprocess.run([script], check=True)
assert ws_of("0xccc") == 3 and ws_of("0xbbb") == -98

# Restore externally minimized window using only its omarchy-minimized-from-* tag
subprocess.run([script, "restore", "0xddd"], check=True)
assert ws_of("0xddd") == 4 and "omarchy-minimized-from-4" not in tags_of("0xddd")

# Fallback restore when state file is absent
os.remove(os.path.join(os.environ["XDG_STATE_HOME"], "omarchy/undercover/minimize_state"))
set_active("", 1)
subprocess.run([script, "restore"], check=True)
assert ws_of("0xbbb") == 2
PY

# ---------------------------------------------------------------------------
# 2. Lua functional tests for mac-mode.lua & windows-mode.lua
# ---------------------------------------------------------------------------
if command -v lua >/dev/null 2>&1; then
  HOME="$TMP/home" XDG_STATE_HOME="$TMP/home/.local/state" XDG_CONFIG_HOME="$TMP/home/.config" \
    lua - "$MAC_LUA" "$WIN_LUA" <<'LUA'
local mac_lua, win_lua = arg[1], arg[2]
local home = os.getenv("HOME")
local function write(p, s)
  local f = assert(io.open(p, "w")); f:write(s); f:close()
end

-- Seed stale 'omarchy' in legacy paths to verify XDG paths win
write(home .. "/omarchy-undercover/state", "omarchy\n")
write(home .. "/omarchy-undercover/settings.conf", "MODE=omarchy\nTHEME_VARIANT=dark\n")

local function run_mode(mode_state, mode_setting, lua_file, call_wm_apply)
  write(home .. "/.local/state/omarchy/undercover/state", mode_state .. "\n")
  write(home .. "/.config/omarchy-undercover/settings.conf", "MODE=" .. mode_setting .. "\nTHEME_VARIANT=dark\n")

  local added_buttons, last_hb, tagged_rules = {}, nil, {}
  local wm = {}
  wm.apply = function()
    hl.config({
      plugin = {
        hyprbars = {
          enabled = true,
          workspace_tag = "omarchy-titlebar",
          bar_height = 30,
          bar_buttons_alignment = "right",
          bar_app_icon = true,
          bar_title_enabled = false,
          button_rounding = 0,
          bar_text_align = "left",
          icon_on_hover = false,
        }
      }
    })
    for _, shape in ipairs({"close", "tile", "maximize", "minimize"}) do
      hl.plugin.hyprbars.add_button({ icon = shape, shape = shape, bg_color = "rgba(00000000)" })
    end
  end
  package.loaded["default.hypr.workspace-modes"] = wm

  _G.hl = {
    config = function(tbl)
      if tbl and tbl.plugin and tbl.plugin.hyprbars then last_hb = tbl.plugin.hyprbars end
    end,
    get_config = function(k)
      if k == "plugin.hyprbars.bar_app_icon" then return true end
      return nil
    end,
    env = function() end,
    curve = function() end,
    animation = function() end,
    bind = function() end,
    unbind = function() end,
    keyword = function() end,
    layer_rule = function() end,
    window_rule = function(r) table.insert(tagged_rules, r) end,
    on = function() end,
    get_windows = function() return {} end,
    dispatch = function() end,
    dsp = setmetatable({}, { __index = function() return setmetatable({}, { __index = function() return function() return {} end end, __call = function() return {} end }) end }),
    plugin = {
      load = function() end,
      hyprbars = { add_button = function(spec) table.insert(added_buttons, spec) end },
    },
  }
  _G.o = { exec_on_start = function() end, rebind = function() end, window = function() end }

  dofile(lua_file)
  if call_wm_apply then
    wm.apply()
    wm.apply()
  end
  return last_hb, added_buttons, tagged_rules
end

local hb, btns, rules = run_mode("mac-dark", "mac", mac_lua, true)
assert(hb and hb.bar_buttons_alignment == "left" and hb.button_rounding == 10 and hb.bar_text_align == "center" and hb.icon_on_hover == true and hb.bar_title_enabled == true and hb.bar_app_icon == false and hb.workspace_tag == "omarchy-titlebar")
assert(#btns == 3 and btns[1].bg_color == "rgb(ff5f56)" and btns[2].bg_color == "rgb(ffbd2e)" and btns[3].bg_color == "rgb(27c93f)")
assert(btns[2].action:find("omarchy%-undercover%-minimize' minimize %%WINDOW%%"))
for _, r in ipairs(rules) do assert(r.tag ~= "+omarchy-floating-workspace") end

local whb, wbtns, wrules = run_mode("win11-dark", "windows", win_lua, true)
assert(whb and whb.bar_buttons_alignment == "right" and whb.button_rounding == 0 and whb.bar_text_align == "left" and whb.icon_on_hover == false and whb.workspace_tag == "omarchy-titlebar")
assert(#wbtns == 3 and wbtns[1].icon == "×" and wbtns[2].icon == "□" and wbtns[3].icon == "−")
assert(wbtns[3].action:find("omarchy%-undercover%-minimize' minimize %%WINDOW%%"))
for _, r in ipairs(wrules) do assert(r.tag ~= "+omarchy-floating-workspace") end

local ohb, obtns = run_mode("omarchy", "mac", mac_lua, false)
assert(ohb == nil and #obtns == 0)

local owin, owbtns = run_mode("omarchy", "windows", win_lua, false)
assert(owin == nil and #owbtns == 0)
LUA
fi

echo "PASS: Minimize/restore and Hyprbars mode titlebar functional tests passed."
