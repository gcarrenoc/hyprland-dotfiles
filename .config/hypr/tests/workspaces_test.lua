-- Tests for the workspace row in ../workspaces.lua, without Hyprland: a small stand-in "hl" keeps
-- workspaces and windows in tables and does what the dispatches ask.
-- Run: lua ~/.config/hypr/tests/workspaces_test.lua      (prints "N tests passed", or what failed)
-- One screen only (the row renumbers there); the state file goes to a temporary folder, never yours.

local DIR = (arg and arg[0] or ""):match("^(.*)/tests/[^/]*$") or (os.getenv("HOME") .. "/.config/hypr")
local TMP = os.tmpname(); os.remove(TMP); os.execute("mkdir -p '" .. TMP .. "/.cache'")
local real_getenv = os.getenv
os.getenv = function(k) if k == "HOME" then return TMP end return real_getenv(k) end

-- ── the stand-in ────────────────────────────────────────────────────────────────────────────────
local on_ws, active, focused, rules, handlers, timers, notes
local MON = "eDP-1"

local function reset_world()
    on_ws, active, focused, rules, handlers, timers, notes = {}, 1, nil, {}, {}, {}, {}
end
reset_world()

local function ws_of(addr)
    for id, list in pairs(on_ws) do
        for k, a in ipairs(list) do if a == addr then return id, k end end
    end
end

local function emit(event) for _, f in ipairs(handlers[event] or {}) do f() end end

local function move(addr, to, follow)
    local from, k = ws_of(addr)
    if not from or from == to then return end
    table.remove(on_ws[from], k)
    on_ws[to] = on_ws[to] or {}
    table.insert(on_ws[to], addr)
    if follow then active = to; focused = addr
    elseif focused == addr then focused = on_ws[from][#on_ws[from]] end   -- focus stays on this workspace
    emit("window.move_to_workspace")
end

local function exists(id)       -- Hyprland keeps a workspace while it has windows, is shown, or has a persistent rule
    return (on_ws[id] and #on_ws[id] > 0) or id == active or (rules[id] and rules[id].enabled)
end

hl = {
    workspace_rule = function(r)
        local rule = { enabled = r.enabled }
        function rule:set_enabled(b) self.enabled = b end
        rules[tonumber(r.workspace)] = rule
        return rule
    end,
    get_active_workspace = function() return { id = active, monitor = { name = MON } } end,
    get_workspace_windows = function(id)
        local out = {}
        for _, a in ipairs(on_ws[id] or {}) do out[#out + 1] = { address = a } end
        return out
    end,
    get_workspaces = function()
        local out = {}
        for id = 1, 20 do
            if exists(id) then
                out[#out + 1] = { id = id, windows = #(on_ws[id] or {}), special = false, monitor = { name = MON } }
            end
        end
        return out
    end,
    get_monitors = function() return { { name = MON, is_mirror = false, active_workspace = { id = active } } } end,
    dsp = {
        window = { move = function(o) return { kind = "move", o = o } end },
        focus = function(o) return { kind = "focus", o = o } end,
    },
    dispatch = function(a)
        if a.kind == "focus" then
            active = a.o.workspace
            local list = on_ws[active] or {}
            focused = list[#list]
            emit("workspace.active")
        elseif a.kind == "move" then
            local addr = a.o.window and a.o.window:match("^address:(.*)$") or focused
            if addr then move(addr, a.o.workspace, a.o.follow ~= false) end
        end
    end,
    exec_cmd = function(cmd) notes[#notes + 1] = cmd end,
    timer = function(f) timers[#timers + 1] = f end,
    on = function(event, f) handlers[event] = handlers[event] or {}; table.insert(handlers[event], f) end,
}

local function settle()              -- run what was scheduled (the 150 ms prune) until nothing is left
    for _ = 1, 10 do
        if #timers == 0 then return end
        local now = timers; timers = {}
        for _, f in ipairs(now) do f() end
    end
end

-- a fresh row: layout = { {"a"}, {"b", "c"}, {} } → workspace 1 has a, 2 has b and c, 3 is empty;
-- here = the workspace you're on; the saved count is the number of entries
local W
local function world(layout, here)
    reset_world()
    for id, list in ipairs(layout) do on_ws[id] = { table.unpack(list) } end
    local f = io.open(TMP .. "/.cache/hypr-workspaces", "w"); f:write(#layout, "\n"); f:close()
    W = dofile(DIR .. "/workspaces.lua")
    hl.dispatch(hl.dsp.focus({ workspace = here or 1 }))
    settle()
end

-- what the row looks like now, as text: "a | b c | ·" (· = empty), with [ ] around the one you're on
local function row()
    local parts, top = {}, 0
    for id = 1, 20 do if exists(id) then top = id end end
    for id = 1, top do
        local s = (on_ws[id] and #on_ws[id] > 0) and table.concat(on_ws[id], " ") or "·"
        parts[#parts + 1] = id == active and "[" .. s .. "]" or s
    end
    return table.concat(parts, " | ")
end

local function saved()
    local f = io.open(TMP .. "/.cache/hypr-workspaces"); local n = f and tonumber(f:read("*l")); if f then f:close() end
    return n
end

-- ── the tests ───────────────────────────────────────────────────────────────────────────────────
local passed, failed = 0, {}
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed[#failed + 1] = name .. ": " .. tostring(err) end
end
local function is(got, want, what)
    if got ~= want then error((what or "row") .. ": got " .. tostring(got) .. ", want " .. tostring(want), 2) end
end

test("Super+N goes to an existing workspace", function()
    world({ { "a" }, { "b" }, { "c" } }, 1)
    W.go(3); settle()
    is(row(), "a | b | [c]")
end)

test("Super+N past the end adds only one workspace", function()
    world({ { "a" }, { "b" } }, 2)
    W.go(7); settle()
    is(row(), "a | b | [·]")
    is(saved(), 3, "saved count")
end)

test("next at the end adds a workspace, but not from an empty one", function()
    world({ { "a" }, { "b" } }, 2)
    W.step(1); settle()
    is(row(), "a | b | [·]")
    W.step(1); settle()
    is(row(), "a | b | [·]", "second step")
end)

test("previous on the first workspace does nothing", function()
    world({ { "a" }, { "b" } }, 1)
    W.step(-1); settle()
    is(row(), "[a] | b")
end)

test("an empty workspace you leave disappears and the rest shift down", function()
    world({ { "a" }, {}, { "c" } }, 2)
    W.go(1); settle()
    is(row(), "[a] | c")
    is(saved(), 2, "saved count")
end)

test("Super+Shift+N sends the window and stays", function()
    world({ { "a", "x" }, { "b" } }, 1)
    W.send(2); settle()
    is(row(), "[a] | b x")
end)

test("Super+Shift+N past the end sends to one new workspace", function()
    world({ { "a", "x" }, { "b" } }, 1)
    W.send(9); settle()
    is(row(), "[a] | b | x")
end)

test("sending the only window away removes the workspace it leaves, once you go", function()
    world({ { "a" }, { "x" }, { "c" } }, 2)
    W.send(3); settle()
    is(row(), "a | [·] | c x", "still on the empty one")
    W.go(1); settle()
    is(row(), "[a] | c x")
end)

test("Super+Shift+L carries the window to the next workspace and follows", function()
    world({ { "a", "x" }, { "b" } }, 1)
    W.carry(1); settle()
    is(row(), "a | [b x]")
end)

test("Super+Shift+H carries the window back", function()
    world({ { "a" }, { "b", "x" } }, 2)
    W.carry(-1); settle()
    is(row(), "[a x] | b")
end)

test("carrying from the last workspace opens a new one", function()
    world({ { "a" }, { "b", "x" } }, 2)
    W.carry(1); settle()
    is(row(), "a | b | [x]")
end)

test("a window alone at the end isn't carried further", function()
    world({ { "a" }, { "x" } }, 2)
    W.carry(1); settle()
    is(row(), "a | [x]")
end)

test("carrying left from the first workspace does nothing", function()
    world({ { "x" }, { "b" } }, 1)
    W.carry(-1); settle()
    is(row(), "[x] | b")
end)

test("the last window carried away leaves no gap", function()
    world({ { "a" }, { "x" }, { "c" } }, 2)
    W.carry(1); settle()
    is(row(), "a | [c x]")
end)

test("Super++ inserts an empty workspace after this one; the rest shift up", function()
    world({ { "a" }, { "b" }, { "c" } }, 1)
    W.insert(1); settle()
    is(row(), "a | [·] | b | c")
    is(saved(), 4, "saved count")
end)

test("Super++ on an empty workspace does nothing", function()
    world({ { "a" }, {} }, 2)
    W.insert(1); settle()
    is(row(), "a | [·]")
end)

test("Super+Ctrl+Q removes this workspace; its windows go to the previous one", function()
    world({ { "a" }, { "b" }, { "c" } }, 2)
    W.remove(); settle()
    is(row(), "[a b] | c")
    is(saved(), 2, "saved count")
end)

test("removing the first workspace sends its windows to the next one", function()
    world({ { "a" }, { "b" }, { "c" } }, 1)
    W.remove(); settle()
    is(row(), "[b a] | c")
end)

test("the only workspace can't be removed", function()
    world({ { "a" } }, 1)
    W.remove(); settle()
    is(row(), "[a]")
end)

test("at most 10 workspaces, with a notice", function()
    local ten = {}
    for i = 1, 10 do ten[i] = { "w" .. i } end
    world(ten, 10)
    W.step(1); settle()
    is(active, 10, "still on")
    is(saved(), 10, "saved count")
    is(#notes, 1, "notices")
end)

test("a window opened beyond the row extends it", function()
    world({ { "a" } }, 1)
    on_ws[3] = { "late" }
    emit("window.open")
    is(saved(), 3, "saved count")
end)

os.execute("rm -rf '" .. TMP .. "'")
if #failed > 0 then
    print(#failed .. " failed, " .. passed .. " passed:")
    for _, f in ipairs(failed) do print("  " .. f) end
    os.exit(1)
end
print(passed .. " tests passed")
