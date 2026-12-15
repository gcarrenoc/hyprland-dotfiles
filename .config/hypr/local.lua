-- local.lua — this laptop and this person only. Loaded by hyprland.lua; NOT copied by the installer
-- (~/.config/dotfiles/install makes a template instead). Plain Lua with the hl.* API.
-- Each shortcut ends with KEY(section, what it does): see hyprland.lua; the README lists it too (tests/keys_test.lua).

-- the built-in screen: fractional scaling 1.25 → 1536x960 logical
LAPTOP = { output = "eDP-1", mode = "1920x1200@60", position = "0x0", scale = 1.25 }
KB_LAYOUT = "latam"

local app = "uwsm app -- "
local function run(cmd) return hl.dsp.exec_cmd(cmd) end
local M = "SUPER"

hl.bind("CTRL + ALT + P",             run(app .. "google-chrome-stable --profile-directory='Profile 1'"), KEY("Apps", "Chrome — personal profile"))  -- Chrome: personal
hl.bind("CTRL + ALT + W",             run(app .. "google-chrome-stable --profile-directory=Default"), KEY("Apps", "Chrome — University profile"))    -- University
hl.bind(M .. " + period",             run(app .. "flatpak run it.mijorus.smile"), KEY("Apps", "Emoji picker", "Super + ."))   -- emoji picker

-- 1Password
hl.bind("CTRL + SHIFT + Space",       run("1password --quick-access"), KEY("1Password", "Quick Access"))
hl.bind(M .. " + SHIFT + P",          run("1password --toggle"), KEY("1Password", "Show / hide 1Password"))
hl.bind(M .. " + ALT + P",            run("1password --lock"), KEY("1Password", "Lock 1Password"))            -- (Super+Shift+L moves a window right)
