-- Checks that README.md and the shortcuts agree, without Hyprland: loads hyprland.lua with a stand-in "hl"
-- that only writes down each hl.bind, then compares with the README's shortcut tables.
-- Run: lua ~/.config/hypr/tests/keys_test.lua      (prints "N shortcuts match the README", or what differs)
--
--   • every shortcut has a description: KEY("Section", "What it does") in hyprland.lua / local.lua / snap.lua
--   • every described shortcut is in the README, in that section, with those keys, its text starting with those words
--   • every row of keys in the README (`in backticks`, under "## Shortcuts") is a real shortcut
-- Not compared: the keys inside adjustment mode (explained in the Super + Enter row), the mouse buttons the
-- config only listens to, rows in plain text (drags, gestures) and the PDF viewer's own keys.

local DIR = (arg and arg[0] or ""):match("^(.*)/tests/[^/]*$") or (os.getenv("HOME") .. "/.config/hypr")

-- never write anything while loading the config (workspaces.lua saves its count on load)
local real_open = io.open
io.open = function(path, mode)                    -- luacheck: ignore
    if mode and mode:find("[wa+]") then return nil end
    return real_open(path, mode)
end

-- ── the stand-in: binds are written down, everything else does nothing ─────────────────────────────
local binds, submap = {}, nil
local any                                         -- answers anything: any.x.y(…), any:z(…) → any
any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
hl = setmetatable({
    bind = function(keys, _, opts) binds[#binds + 1] = { keys = keys, opts = opts or {}, submap = submap } end,
    define_submap = function(name, fn) submap = name; fn(); submap = nil end,
    get_active_window = function() return nil end, get_active_workspace = function() return nil end,
    get_workspaces = function() return {} end, get_monitors = function() return {} end,
    get_workspace_windows = function() return {} end, get_config = function() return 3 end,
    get_cursor_pos = function() return nil end, get_monitor_at_cursor = function() return nil end,
}, { __index = function() return any end })

local ok, err = pcall(dofile, DIR .. "/hyprland.lua")
io.open = real_open                               -- luacheck: ignore
if not ok then print("hyprland.lua didn't load: " .. tostring(err)); os.exit(1) end

-- ── what the config says ────────────────────────────────────────────────────────────────────────
local NAMES = { SUPER = "Super", SHIFT = "Shift", CTRL = "Ctrl", ALT = "Alt", Return = "Enter", KP_Enter = "Enter",
                period = ".", plus = "+", ["mouse:272"] = "left-drag", ["mouse:273"] = "right-drag",
                left = "←", right = "→", up = "↑", down = "↓" }
local function display(keys)                      -- "SUPER + SHIFT + q" → "Super + Shift + Q"
    local parts = {}
    for raw in keys:gmatch("[^+]+") do
        local part = raw:match("^%s*(.-)%s*$")
        parts[#parts + 1] = NAMES[part] or (#part == 1 and part:upper()) or part
    end
    return table.concat(parts, " + ")
end

local problems, from_config = {}, {}
local function problem(s) problems[#problems + 1] = s end

for _, b in ipairs(binds) do
    if not b.submap and not b.opts.transparent and not b.opts.non_consuming then
        local d = b.opts.description
        if not d then
            problem("no description (add KEY(...)): " .. b.keys)
        else
            local section, action, keys = d:match("^(.-) | (.-) | (.*)$")
            if not section then section, action = d:match("^(.-) | (.*)$") end
            if section then
                from_config[#from_config + 1] = { section = section, action = action, keys = keys or display(b.keys) }
            end
        end
    end
end

-- ── what the README says ────────────────────────────────────────────────────────────────────────
local function clean(s) return (s:gsub("\\|", "|"):gsub("%*%*", ""):gsub("`", ""):match("^%s*(.-)%s*$")) end
local from_readme = {}
local h2, h3 = nil, nil
for line in io.lines(DIR .. "/README.md") do
    local two = line:match("^## (.*)") ; local three = line:match("^### (.*)")
    if two then h2, h3 = two, nil elseif three then h3 = three
    elseif h2 == "Shortcuts" and h3 and not h3:find("Zathura") and line:match("^|") and not line:match("^|%s*%-") then
        local cells = {}
        for cell in (line:gsub("\\|", "\1")):gmatch("|([^|]*)") do cells[#cells + 1] = cell:gsub("\1", "\\|") end
        local keys = cells[1] and cells[1]:match("^%s*`")  and clean(cells[1])
        if keys and keys ~= "Keys" then from_readme[#from_readme + 1] = { section = h3, keys = keys, action = clean(cells[2] or "") } end
    end
end

-- ── compare ─────────────────────────────────────────────────────────────────────────────────────
local function starts(text, words)                -- "Close window (…)" starts with "Close window"
    return text:sub(1, #words) == words and not text:sub(#words + 1, #words + 1):match("[%w]")
end
for _, c in ipairs(from_config) do
    local found
    for _, r in ipairs(from_readme) do if r.keys == c.keys and r.section == c.section then found = r end end
    if not found then
        problem(("not in the README under \"%s\": %s — %s"):format(c.section, c.keys, c.action))
    elseif not starts(found.action, c.action) then
        problem(("README says \"%s\" for %s; the config says \"%s\""):format(found.action:sub(1, 60), c.keys, c.action))
    end
end
for _, r in ipairs(from_readme) do
    local found
    for _, c in ipairs(from_config) do if r.keys == c.keys and r.section == c.section then found = true end end
    if not found then problem(("in the README under \"%s\" but no such shortcut: %s"):format(r.section, r.keys)) end
end

if #problems > 0 then
    print(#problems .. " differences between the shortcuts and README.md:")
    for _, p in ipairs(problems) do print("  " .. p) end
    os.exit(1)
end
print(#from_config .. " shortcuts match the README")
