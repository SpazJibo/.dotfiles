-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Omarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Disable all Omarchy default bindings. Add your own in hypr/bindings.lua.
-- omarchy_default_bindings = false
--
-- Or disable only bindings for Omarchy's preinstalled apps/web apps while
-- keeping core window-manager bindings:
-- omarchy_preinstalled_bindings = false

-- Use the local SpazArchy startup cover while retaining upstream autostart.
require("hypr.spazarchy-autostart")

-- Load Omarchy defaults.
require("default.hypr.omarchy")

-- Put your personal overrides in these files. They're loaded after Omarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })

-- Give the main Steam client more room without enlarging its dialogs or games.
o.window({ class = "^steam$", title = "^Steam$" }, { center = true, size = { 1900, 1200 } })

-- Apply topology policy last, after Omarchy's internal-panel toggle rules.
local dock_state = os.getenv("HOME") .. "/.config/hypr/dock-state.lua"
local dock_file = io.open(dock_state, "r")
if dock_file then
  dock_file:close()
  dofile(dock_state)
end
