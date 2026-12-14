-- Tests for the window layout logic in ../snap.lua, without Hyprland (a stand-in "hl" does nothing).
-- Run: lua ~/.config/hypr/tests/snap_test.lua      (prints "N tests passed", or what failed)

local noop = function() return {} end
local anything = setmetatable({}, { __index = function() return noop end })
hl = {
    dispatch = noop, bind = noop, on = noop, config = noop, exec_cmd = noop, timer = noop, define_submap = noop,
    layout = { register = noop }, get_config = function() return 3 end,
    get_active_window = function() return nil end, get_active_workspace = function() return nil end,
    get_workspace_windows = function() return SHOWN or {} end,   -- the test sets SHOWN when it needs it
    dsp = setmetatable({ window = anything }, { __index = function() return noop end }),
}
local S = dofile(os.getenv("HOME") .. "/.config/hypr/snap.lua")

local A = { x = 5, y = 40, w = 1526, h = 915 }          -- your screen's usable area
local WS = { id = 1 }
local windows = {}
local function win(name)
    windows[name] = windows[name] or { address = name, floating = false, fullscreen = 0, workspace = WS }
    return windows[name]
end
local function reset()
    for _, w in pairs(windows) do S.restore(w) end
    S.ratios[1] = nil
end

-- the plan for these windows, as name → { x1, y1, x2, y2 } (rounded)
local function plan(names)
    local targets = {}
    for i, n in ipairs(names) do targets[i] = { index = i, window = win(n) } end
    local out = {}
    for _, p in ipairs(S.plan(A, targets)) do
        local r = p.r
        out[p.t.window.address] = { math.floor(r.x + 0.5), math.floor(r.y + 0.5),
                                    math.floor(r.x + r.w + 0.5), math.floor(r.y + r.h + 0.5) }
    end
    return out
end

local L, M, R = 5, 768, 1531                             -- left edge, middle, right edge
local T, H, B = 40, 498, 955                             -- top, half way, bottom
local passed, failed = 0, 0
local function expect(name, got, want)
    for w, box in pairs(want) do
        local g = got[w]
        local same = g and g[1] == box[1] and g[2] == box[2] and g[3] == box[3] and g[4] == box[4]
        if not same then
            failed = failed + 1
            io.write(string.format("FAIL %s: %s is %s, expected %d,%d..%d,%d\n", name, w,
                g and string.format("%d,%d..%d,%d", g[1], g[2], g[3], g[4]) or "missing", box[1], box[2], box[3], box[4]))
            return
        end
    end
    passed = passed + 1
end

-- nothing snapped: halves along the longer side
reset()
expect("two windows side by side", plan({ "a", "b" }), { a = { L, T, M, B }, b = { M, T, R, B } })
expect("three windows", plan({ "a", "b", "c" }), { a = { L, T, M, B }, b = { M, T, R, H }, c = { M, H, R, B } })

-- a snapped window takes its zone, the others fit in the rest
reset()
S.place(win("c"), "left")
expect("snap left: others share the right", plan({ "a", "b", "c" }), { c = { L, T, M, B }, a = { M, T, R, H }, b = { M, H, R, B } })
S.place(win("a"), "tr")
expect("left + top-right: the last one bottom-right", plan({ "a", "b", "c" }), { c = { L, T, M, B }, a = { M, T, R, H }, b = { M, H, R, B } })

-- a corner keeps the other side whole
for zone, want in pairs({
    tr = { b = { M, T, R, H }, a = { L, T, M, B }, c = { M, H, R, B } },
    tl = { b = { L, T, M, H }, a = { M, T, R, B }, c = { L, H, M, B } },
}) do
    reset()
    S.place(win("b"), zone)
    expect("corner " .. zone .. " keeps the other side whole", plan({ "a", "b", "c" }), want)
end

-- the newest snap wins an overlap; with no room left, the oldest lets go
reset()
S.place(win("a"), "tl")
S.place(win("b"), "left")
expect("newest snap wins", plan({ "a", "b", "c" }), { b = { L, T, M, B } })
assert(S.zone_of(win("a")) == nil, "the overlapped snap is forgotten")
reset()
S.place(win("a"), "left"); S.place(win("b"), "tr"); S.place(win("c"), "br")
local p = plan({ "a", "b", "c", "d" })
expect("no room: oldest (a) lets go", p, { b = { M, T, R, H }, c = { M, H, R, B } })
assert(S.zone_of(win("a")) == nil, "the oldest snap was let go")
passed = passed + 1

-- thirds
reset()
S.place(win("a"), "third1"); S.place(win("b"), "third3")
expect("thirds: the middle is free", plan({ "a", "b", "c" }), { a = { L, T, 514, B }, b = { 1022, T, R, B }, c = { 514, T, 1022, B } })

-- dividers: zones and halves follow them; moving one never flips stacked into side by side
reset()
S.ratios[1] = { x = 0.15, yl = 0.5, yr = 0.3 }
expect("divider at 15 %: still stacked on the right", plan({ "a", "b", "c" }),
    { a = { L, T, 234, B }, b = { 234, T, R, 315 }, c = { 234, 315, R, B } })
S.place(win("a"), "right")
expect("snap right follows the divider", plan({ "a", "b" }), { a = { 234, T, R, B }, b = { L, T, 234, B } })

-- the arrow keys: from a half, up = its top corner, down = its bottom corner; down again = back
reset()
S.arrow("left", win("a")); assert(S.zone_of(win("a")) == "left")
S.arrow("up", win("a")); assert(S.zone_of(win("a")) == "tl")
S.arrow("down", win("a")); assert(S.zone_of(win("a")) == "left")
S.arrow("down", win("a")); assert(S.zone_of(win("a")) == "bl")
S.arrow("down", win("a")); assert(S.zone_of(win("a")) == nil)
passed = passed + 1

-- Super + O: windows that aren't snapped go stacked, and back
reset()
S.toggle_split(win("a"))
expect("Super + O: stacked", plan({ "a", "b" }), { a = { L, T, R, H }, b = { L, H, R, B } })
S.toggle_split(win("a"))
expect("Super + O again: side by side", plan({ "a", "b" }), { a = { L, T, M, B }, b = { M, T, R, B } })

-- Ctrl + direction in adjustment mode: a snapped window trades zones with its neighbour
reset()
S.place(win("a"), "left")
win("a").at, win("a").size = { 8, 43 }, { 754, 909 }
win("b").at, win("b").size = { 774, 43 }, { 754, 909 }
SHOWN = { win("a"), win("b") }
assert(S.swap("right", win("a")) == win("b"), "the neighbour to the right is b")
assert(S.zone_of(win("b")) == "left" and S.zone_of(win("a")) == nil, "b took a's zone")
assert(S.swap("left", win("a")) == nil, "nothing to the left of a")
SHOWN = nil
passed = passed + 1

io.write(failed == 0 and string.format("%d tests passed\n", passed) or string.format("%d failed, %d passed\n", failed, passed))
os.exit(failed == 0 and 0 or 1)
