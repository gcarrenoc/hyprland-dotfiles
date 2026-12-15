-- Snap windows like Magnet on macOS, and the others fit around them (2026-12-14).
--
-- Drag a window (Super + drag, or by its own title bar) to the edge of the screen:
--   left / right edge      half of the screen
--   a corner               a quarter
--   top edge               the whole screen (maximized, the others stay arranged underneath)
--   bottom edge            a third (left, middle or right, under the pointer)
-- A frosted preview shows where it will go (scripts/panels/snap_preview.py, in bar-panels).
-- A snapped window stays tiled: it keeps its zone and every other window shares the space that's left.
-- Two snaps that overlap: the newest wins. No space left for the others: the oldest snap lets go.
-- Dragged away from its zone, a window joins the others again. An edge shared with another screen
-- isn't a zone.
--
-- Keys, like Pop!_OS 22.04 (bound at the end of this file and in hyprland.lua):
--   Super + Enter          adjustment mode for the focused window:
--                            H J K L / arrows      move it: halves, then corners (as the snap zones)
--                            Shift + direction     resize (moves the dividers; hold to repeat)
--                            Ctrl + direction      swap with the window that way
--                            0                     sizes back to the middle
--                            Enter / Esc           done / undo everything since Super + Enter
--                          The window gets a white border and the others dim while it's on. It finishes
--                          by itself after 10 s without a key (its keys are taken meanwhile).
--   Super + Ctrl + ← / →   snap to the left / right half
--   Super + O              side by side ↔ stacked (windows that aren't snapped, this workspace)
--   Super + M (hyprland.lua) maximize and back; Super + G float

-- The tiling itself is a Lua layout, "lua:snap" (S.recalculate below): Hyprland gives it the usable
-- area and the tiled windows, it says where each goes (Hyprland adds the gaps and borders).
-- Windows without a zone split the free space in halves, newest last, along the longer side.
--
-- Resizing: each workspace has dividers — one between the left and right side, one across each side.
-- Drag the gap between two tiled windows to move that divider, or Super + right-drag a window (the
-- edges nearest the pointer follow it), or Shift + direction in adjustment mode: left / right move the
-- divider between the sides, up / down the one across the focused window's side (a floating window: narrower / wider,
-- shorter / taller). 0 in adjustment mode puts this workspace's dividers back in the middle.
-- Halves and corners, snapped or not, follow the dividers.
-- (Hyprland's own resize does nothing for a Lua layout: it doesn't tell the layout the new size.)
--
-- Hyprland has no "window is being dragged" event: while the left button is down (the press/release
-- binds in hyprland.lua call S.press / S.release) a timer watches the focused window; if it moves
-- with the pointer, keeping its size, it's being dragged.
--
-- Tests: lua ~/.config/hypr/tests/snap_test.lua (the layout logic, without Hyprland).

local S = {}
local EDGE   = 8      -- logical px from the screen edge that count as "at the edge"
local CORNER = 80     -- px along an edge, from a corner, that count as that corner
local TICK   = 30     -- ms between looks while the button is down
local DROP_DELAY = 40 -- ms after the button is up: Hyprland finishes its own drop first
local MAX_DRAG = 60000 -- ms: a lost "button up" can't keep the timer going longer
local GRAB   = 10     -- px either side of a divider that grab it (the gap between two windows)
local NEAR   = 12     -- px: a window edge this close to a divider sits on it (gap 3 + border 3, rounded up)
local MIN_RATIO, MAX_RATIO = 0.15, 0.85   -- dividers never leave less than this to a side
local STEP   = 0.025  -- how far one Shift + direction (adjustment mode) moves a divider
local ADJUST_IDLE = 10000 -- ms without a key before adjustment mode finishes by itself
local HIGHLIGHT = "rgba(ffffffff)"        -- the adjusted window's border
local DIM = 0.35                          -- how much the other windows dim meanwhile
local FLOAT_STEP = 40 -- px: the same keys on a floating window

-- name → fraction of the usable area: x, y, w, h
local ZONES = {
    left  = { 0, 0, 1/2, 1 },   right  = { 1/2, 0, 1/2, 1 },
    max   = { 0, 0, 1, 1 },
    tl = { 0, 0, 1/2, 1/2 }, tr = { 1/2, 0, 1/2, 1/2 }, bl = { 0, 1/2, 1/2, 1/2 }, br = { 1/2, 1/2, 1/2, 1/2 },
    third1 = { 0, 0, 1/3, 1 }, third2 = { 1/3, 0, 1/3, 1 }, third3 = { 2/3, 0, 1/3, 1 },
}

-- dividers per workspace: x = left | right, yl / yr = top | bottom on the left / right side
local ratios = {}
local DEFAULT = { x = 0.5, yl = 0.5, yr = 0.5 }
-- named workspaces have no number: key them by name, and select them as "name:…"
local function ws_key(ws) return ws and (ws.id or ws.name) or nil end
local function ws_selector(ws) return ws and (ws.id or ("name:" .. tostring(ws.name))) or nil end
S.ws_key = ws_key

local function dividers(id) return ratios[id] or DEFAULT end   -- to read
local function dividers_rw(id)                                 -- to change
    ratios[id] = ratios[id] or { x = DEFAULT.x, yl = DEFAULT.yl, yr = DEFAULT.yr }
    return ratios[id]
end
S.ratios = ratios

-- a zone as fractions of the area, following the workspace's dividers
local function frac(zone, r)
    r = r or DEFAULT
    if zone == "left" then return { 0, 0, r.x, 1 } end
    if zone == "right" then return { r.x, 0, 1 - r.x, 1 } end
    if zone == "tl" then return { 0, 0, r.x, r.yl } end
    if zone == "bl" then return { 0, r.yl, r.x, 1 - r.yl } end
    if zone == "tr" then return { r.x, 0, 1 - r.x, r.yr } end
    if zone == "br" then return { r.x, r.yr, 1 - r.x, 1 - r.yr } end
    return ZONES[zone]
end

local zones = {}      -- address → { zone = name, seq = n }: where a tiled window is snapped
local saved = {}      -- address → where a FLOATING window was before its snap (to put it back)
local seq = 0
local stacked = {}    -- workspace key → true: its windows that aren't snapped start stacked (Super + O)
local drag            -- the drag being watched (nil when the button is up)

local function v2(t)                        -- Hyprland gives {x=,y=} or {width=,height=} or {1,2}
    if type(t) ~= "table" then return 0, 0 end
    return t.x or t.width or t[1] or 0, t.y or t.height or t[2] or 0
end

local function gaps(option)
    local g = hl.get_config(option)
    if type(g) == "table" then return g end
    g = tonumber(g) or 0
    return { top = g, right = g, bottom = g, left = g }
end

-- the screen in logical pixels (what window positions use)
local function bounds(m)
    local mx, my = v2(m.position)
    local w, h = (m.width or 0) / (m.scale or 1), (m.height or 0) / (m.scale or 1)
    if (m.transform or 0) % 2 == 1 then w, h = h, w end
    return mx, my, w, h
end

-- where windows may go: the screen minus the bar and the outer gaps
local function area(m)
    local x, y, w, h = bounds(m)
    local r = type(m.reserved) == "table" and m.reserved or {}
    local o = gaps("general.gaps_out")
    local left, top = (r.left or 0) + (o.left or 0), (r.top or 0) + (o.top or 0)
    local right, bottom = (r.right or 0) + (o.right or 0), (r.bottom or 0) + (o.bottom or 0)
    return x + left, y + top, w - left - right, h - top - bottom
end

-- the window's box for a zone: same gaps between snapped windows as between tiled ones
local function box(m, zone)
    local f = frac(zone, dividers(ws_key(m.active_workspace)))
    local ax, ay, aw, ah = area(m)
    local gi = gaps("general.gaps_in")
    local b = tonumber(hl.get_config("general.border_size")) or 0
    local x1, y1 = ax + f[1] * aw, ay + f[2] * ah
    local x2, y2 = ax + (f[1] + f[3]) * aw, ay + (f[2] + f[4]) * ah
    if f[1] > 0 then x1 = x1 + (gi.left or 0) end
    if f[2] > 0 then y1 = y1 + (gi.top or 0) end
    if f[1] + f[3] < 0.999 then x2 = x2 - (gi.right or 0) end
    if f[2] + f[4] < 0.999 then y2 = y2 - (gi.bottom or 0) end
    -- the window sits inside its border
    return math.floor(x1 + b + 0.5), math.floor(y1 + b + 0.5),
           math.floor(x2 - x1 - 2 * b + 0.5), math.floor(y2 - y1 - 2 * b + 0.5), x1, y1, x2 - x1, y2 - y1
end
S.box = box

-- another screen continues past this side: dragging there goes to it, so no zone
local function shared(m, side)
    local x, y, w, h = bounds(m)
    for _, o in ipairs(hl.get_monitors() or {}) do
        if o.name ~= m.name then
            local ox, oy, ow, oh = bounds(o)
            local overlap_v = oy < y + h and oy + oh > y
            local overlap_h = ox < x + w and ox + ow > x
            if side == "left" and overlap_v and math.abs(ox + ow - x) < 2 then return true end
            if side == "right" and overlap_v and math.abs(ox - (x + w)) < 2 then return true end
            if side == "top" and overlap_h and math.abs(oy + oh - y) < 2 then return true end
            if side == "bottom" and overlap_h and math.abs(oy - (y + h)) < 2 then return true end
        end
    end
    return false
end

-- the zone under the pointer, or nil
local function zone_at(c, m)
    local x, y, w, h = bounds(m)
    local L = c.x - x < EDGE and not shared(m, "left")
    local R = x + w - c.x < EDGE + 1 and not shared(m, "right")
    local T = c.y - y < EDGE and not shared(m, "top")
    local B = y + h - c.y < EDGE + 1 and not shared(m, "bottom")
    local nearT, nearB = c.y - y < CORNER, y + h - c.y < CORNER
    local nearL, nearR = c.x - x < CORNER, x + w - c.x < CORNER
    if (L and nearT) or (T and nearL) then return "tl" end
    if (R and nearT) or (T and nearR) then return "tr" end
    if (L and nearB) or (B and nearL) then return "bl" end
    if (R and nearB) or (B and nearR) then return "br" end
    if L then return "left" end
    if R then return "right" end
    if T then return "max" end
    if B then
        local p = (c.x - x) / w
        return p < 1/3 and "third1" or p < 2/3 and "third2" or "third3"
    end
    return nil
end
S.zone_at = zone_at

local function run(d) hl.dispatch(d) end
local function shell_quote(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
local function sel(w) return "address:" .. w.address end

-- show / hide the preview (bar-panels draws it)
local function preview(m, zone)
    local cmd = "gdbus call --session --dest local.BarPanels --object-path /local/BarPanels "
        .. "--method org.freedesktop.Application.ActivateAction "
    if zone and m.name:match("^[%w%-]+$") then                     -- connector names: eDP-1, HDMI-A-1…
        local _, _, _, _, x, y, w, h = box(m, zone)
        local mx, my = bounds(m)
        cmd = cmd .. string.format("snap-preview \"[<('%s', %d, %d, %d, %d)>]\" '{}'", m.name,
            math.floor(x - mx + 0.5), math.floor(y - my + 0.5), math.floor(w + 0.5), math.floor(h + 0.5))
    else
        cmd = cmd .. "snap-hide '[]' '{}'"
    end
    hl.exec_cmd(cmd)
end

-- ask Hyprland to lay the window's workspace out again (a 1-px resize does it; the layout ignores sizes)
local function refresh(w)
    run(hl.dsp.window.resize({ x = 1, y = 0, relative = true, window = sel(w) }))
end

-- put window w in zone
function S.place(w, zone)
    if not (w and ZONES[zone]) then return end
    local a = w.address
    if (w.fullscreen or 0) == 2 then return end                      -- real fullscreen: leave it
    seq = seq + 1
    if zone == "max" then                                            -- maximize: the others stay underneath
        zones[a] = { zone = "max", seq = seq }
        if (w.fullscreen or 0) ~= 1 then run(hl.dsp.window.fullscreen({ mode = "maximized", window = sel(w) })) end
        return
    end
    if (w.fullscreen or 0) == 1 then run(hl.dsp.window.fullscreen({ mode = "maximized", window = sel(w) })) end
    zones[a] = { zone = zone, seq = seq }
    if w.floating then
        if not saved[a] then
            local x, y = v2(w.at)
            local ww, wh = v2(w.size)
            saved[a] = { x = x, y = y, w = ww, h = wh }
        end
        run(hl.dsp.window.float({ action = "disable", window = sel(w) }))
    end
    refresh(w)
end

-- back to how it was before the snap: with the others again, or floating where it was
function S.restore(w)
    if not w then return end
    local a = w.address
    local s = saved[a]
    zones[a], saved[a] = nil, nil
    if (w.fullscreen or 0) == 1 then run(hl.dsp.window.fullscreen({ mode = "maximized", window = sel(w) })) end
    if s then
        run(hl.dsp.window.float({ action = "enable", window = sel(w) }))
        run(hl.dsp.window.resize({ x = s.w, y = s.h, window = sel(w) }))
        run(hl.dsp.window.move({ x = s.x, y = s.y, window = sel(w) }))
    elseif not w.floating then
        refresh(w)
    end
end

function S.zone_of(w) return w and zones[w.address] and zones[w.address].zone or nil end

-- adjustment mode (Super + Enter), H J K L / arrows: where each direction takes a window from where it is now
local ARROWS = {
    left  = { tl = "tl", tr = "tl", bl = "bl", br = "bl", _ = "left" },
    right = { tl = "tr", tr = "tr", bl = "br", br = "br", _ = "right" },
    up    = { left = "tl", right = "tr", bl = "left", br = "right", tl = false, tr = false, max = false, _ = "max" },
    down  = { tl = "left", tr = "right", left = "bl", right = "br", bl = "restore", br = "restore", max = "restore", _ = false },
}

function S.arrow(dir, w)
    w = w or hl.get_active_window()
    if not w then return end
    local now = S.zone_of(w)
    if now == "max" and (w.fullscreen or 0) ~= 1 then now = nil end  -- un-maximized some other way
    local t = ARROWS[dir]
    local to = t[now or "_"]
    if to == nil then to = t._ end
    if not to then return end
    if to == "restore" then S.restore(w) else S.place(w, to) end
end

-- ── the layout ──────────────────────────────────────────────────────────────────────────────────
local function zone_rect(A, zone, r)
    local f = frac(zone, r)
    return { x = A.x + f[1] * A.w, y = A.y + f[2] * A.h, w = f[3] * A.w, h = f[4] * A.h }
end

local function overlap(a, b)
    local w = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
    local h = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
    return w > 1 and h > 1
end

-- the free part of A (not covered by any of rects), as a few rectangles
local function free_rects(A, rects)
    local xs, ys = { A.x, A.x + A.w }, { A.y, A.y + A.h }
    for _, r in ipairs(rects) do
        xs[#xs + 1], xs[#xs + 2] = r.x, r.x + r.w
        ys[#ys + 1], ys[#ys + 2] = r.y, r.y + r.h
    end
    local function uniq(v)
        table.sort(v)
        local out = {}
        for _, n in ipairs(v) do if #out == 0 or n - out[#out] > 0.5 then out[#out + 1] = n end end
        return out
    end
    xs, ys = uniq(xs), uniq(ys)
    local function covered(cx, cy)
        for _, r in ipairs(rects) do
            if cx > r.x and cx < r.x + r.w and cy > r.y and cy < r.y + r.h then return true end
        end
        return false
    end
    -- free cells, joined across a row, then rows with the same span joined downwards
    local out, open = {}, {}
    for j = 1, #ys - 1 do
        local row, i = {}, 1
        while i < #xs do
            if not covered((xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2) then
                local k = i
                while k + 1 < #xs and not covered((xs[k + 1] + xs[k + 2]) / 2, (ys[j] + ys[j + 1]) / 2) do k = k + 1 end
                row[#row + 1] = { x = xs[i], y = ys[j], w = xs[k + 1] - xs[i], h = ys[j + 1] - ys[j] }
                i = k + 1
            else
                i = i + 1
            end
        end
        local still = {}
        for _, seg in ipairs(row) do
            local joined = false
            for _, o in ipairs(open) do
                if math.abs(o.x - seg.x) < 0.5 and math.abs(o.w - seg.w) < 0.5 and math.abs(o.y + o.h - seg.y) < 0.5 then
                    o.h = o.h + seg.h; still[#still + 1] = o; joined = true; break
                end
            end
            if not joined then out[#out + 1] = seg; still[#still + 1] = seg end
        end
        open = still
    end
    return out
end
-- the same, cut into columns first (keeps the left and right sides whole); used when it needs no more pieces
local function swap(r) return { x = r.y, y = r.x, w = r.h, h = r.w } end
local function free_cols(A, rects)
    local sw = {}
    for i, r in ipairs(rects) do sw[i] = swap(r) end
    local out = {}
    for i, r in ipairs(free_rects(swap(A), sw)) do out[i] = swap(r) end
    return out
end
local function free_space(A, rects)
    local rows, cols = free_rects(A, rects), free_cols(A, rects)
    return #cols <= #rows and cols or rows
end
S.free_rects = free_space

-- where to cut a piece: at a divider when the piece lines up with it, else in the middle
local function cut_at(cur, wide, A, r)
    local near = function(p, q) return math.abs(p - q) < 1 end
    local div = A.x + r.x * A.w
    if wide then
        if near(cur.x, A.x) and near(cur.x + cur.w, A.x + A.w) then return div end
        return cur.x + cur.w / 2
    end
    if near(cur.y, A.y) and near(cur.y + cur.h, A.y + A.h) then
        if near(cur.x, A.x) and near(cur.x + cur.w, div) then return A.y + r.yl * A.h end
        if near(cur.x, div) and near(cur.x + cur.w, A.x + A.w) then return A.y + r.yr * A.h end
    end
    return cur.y + cur.h / 2
end

-- n windows in rect r: each next one splits what's left, along the longer side. Which side is longer
-- is decided as if the dividers were in the middle, so moving a divider never flips side-by-side
-- windows into stacked ones (or back).
local function halves(rect, n, A, r, flip)
    local out, cur = {}, { x = rect.x, y = rect.y, w = rect.w, h = rect.h }
    local even = { x = rect.x, y = rect.y, w = rect.w, h = rect.h }   -- the same piece with dividers at 50 %
    if r ~= DEFAULT then
        local function map(v, a0, len, ratio)                                      -- undo a divider at ratio
            local fpos = (v - a0) / len
            if fpos <= ratio then return a0 + len * 0.5 * fpos / ratio end
            return a0 + len * (0.5 + 0.5 * (fpos - ratio) / (1 - ratio))
        end
        local x1, x2 = map(rect.x, A.x, A.w, r.x), map(rect.x + rect.w, A.x, A.w, r.x)
        local side = (rect.x + rect.w / 2) < A.x + r.x * A.w and r.yl or r.yr
        local y1, y2 = map(rect.y, A.y, A.h, side), map(rect.y + rect.h, A.y, A.h, side)
        even = { x = x1, y = y1, w = x2 - x1, h = y2 - y1 }
    end
    for i = 1, n - 1 do
        local wide = even.w >= even.h
        if flip and i == 1 then wide = not wide end                       -- Super + O
        if wide then even = { x = even.x + even.w / 2, y = even.y, w = even.w / 2, h = even.h }
        else even = { x = even.x, y = even.y + even.h / 2, w = even.w, h = even.h / 2 } end
        local c = cut_at(cur, wide, A, r)
        if wide then
            out[#out + 1] = { x = cur.x, y = cur.y, w = c - cur.x, h = cur.h }
            cur = { x = c, y = cur.y, w = cur.x + cur.w - c, h = cur.h }
        else
            out[#out + 1] = { x = cur.x, y = cur.y, w = cur.w, h = c - cur.y }
            cur = { x = cur.x, y = c, w = cur.w, h = cur.y + cur.h - c }
        end
    end
    out[#out + 1] = cur
    return out
end

-- the plan: target → box. Makes no Hyprland calls (the tests use plain tables), but it does forget
-- snaps that lost their place (overlapped by a newer one, or let go to make room).
function S.plan(A, targets)
    local first = targets[1] and targets[1].window
    local r = dividers(ws_key(first and first.workspace))
    local flip = stacked[ws_key(first and first.workspace)] or false
    local snapped, rest = {}, {}
    for _, t in ipairs(targets) do
        local a = t.window and t.window.address
        local z = a and zones[a]
        if z and ZONES[z.zone] and z.zone ~= "max" then
            snapped[#snapped + 1] = { t = t, a = a, seq = z.seq, r = zone_rect(A, z.zone, r) }
        else
            rest[#rest + 1] = t
        end
    end
    table.sort(snapped, function(p, q) return p.seq > q.seq end)     -- newest first
    local kept = {}
    for _, s in ipairs(snapped) do
        local clash = false
        for _, k in ipairs(kept) do if overlap(s.r, k.r) then clash = true; break end end
        if clash then zones[s.a] = nil; rest[#rest + 1] = s.t else kept[#kept + 1] = s end
    end
    local function rects() local out = {} for i, k in ipairs(kept) do out[i] = k.r end return out end
    local holes = free_space(A, rects())
    while #rest > 0 and #holes == 0 and #kept > 0 do                -- no room: the oldest snap lets go
        local old = table.remove(kept)
        zones[old.a] = nil
        rest[#rest + 1] = old.t
        holes = free_space(A, rects())
    end
    local plan = {}
    for _, k in ipairs(kept) do plan[#plan + 1] = { t = k.t, r = k.r } end
    if #rest == 0 then return plan end
    if #holes == 0 then holes = { A } end
    table.sort(rest, function(p, q) return (p.index or 0) < (q.index or 0) end)
    -- how many windows per free rectangle: one each for the biggest, extra ones where there's most room
    local by_size = {}
    for i, h in ipairs(holes) do by_size[i] = { h = h, n = 0, area = h.w * h.h } end
    table.sort(by_size, function(p, q) return p.area > q.area end)
    for i = 1, #rest do
        local best
        for _, b in ipairs(by_size) do
            if b.n == 0 and i <= #by_size then best = b; break end
        end
        if not best then
            for _, b in ipairs(by_size) do
                if not best or b.area / (b.n + 1) > best.area / (best.n + 1) then best = b end
            end
        end
        best.n = best.n + 1
    end
    table.sort(by_size, function(p, q)                               -- fill them in reading order
        if math.abs(p.h.y - q.h.y) > 0.5 then return p.h.y < q.h.y end
        return p.h.x < q.h.x
    end)
    local i = 1
    for _, b in ipairs(by_size) do
        if b.n > 0 then
            for _, piece in ipairs(halves(b.h, b.n, A, r, flip)) do
                plan[#plan + 1] = { t = rest[i], r = piece }
                i = i + 1
            end
        end
    end
    return plan
end

local warned = false
function S.recalculate(ctx)
    local ok, err = pcall(function()
        for _, p in ipairs(S.plan(ctx.area, ctx.targets)) do p.t:place(p.r) end
    end)
    if not ok then                                                   -- never leave windows unplaced
        for i, t in ipairs(ctx.targets) do t:place(ctx:column(i, #ctx.targets)) end
        if not warned then
            warned = true
            hl.exec_cmd("notify-send -a Hyprland 'Window layout error' " .. shell_quote(err))
        end
    end
end

hl.layout.register("snap", { recalculate = S.recalculate })
hl.config({ general = { layout = "lua:snap" } })

-- ── dragging ────────────────────────────────────────────────────────────────────────────────────
local function finish(d)
    local w = hl.get_window("address:" .. d.addr)
    if not w then return end
    if d.zone then
        S.place(w, d.zone)
        return
    end
    -- dragged away from its zone: it joins the others again (Hyprland already put it back in the tiling)
    local z = zones[w.address]
    if z and z.zone ~= "max" then
        zones[w.address], saved[w.address] = nil, nil
        if not w.floating then refresh(w) end
    end
end

-- ── resizing: moving the dividers ───────────────────────────────────────────────────────────────

local function tiled_on(id)
    local out = {}
    for _, w in ipairs(hl.get_workspace_windows(id) or {}) do
        if not w.floating and not w.hidden then out[#out + 1] = w end
    end
    return out
end

local function edges(w)
    local x, y = v2(w.at)
    local ww, wh = v2(w.size)
    return x, y, x + ww, y + wh
end

local function clamp(v) return math.max(MIN_RATIO, math.min(MAX_RATIO, v)) end

-- a divider under the pointer, with windows on both sides of it: "x", "yl" or "yr"
local function divider_at(c, m)
    local ws = m and m.active_workspace
    if not ws_key(ws) then return nil end
    local wins = tiled_on(ws_selector(ws))
    if #wins < 2 then return nil end
    local ax, ay, aw, ah = area(m)
    local r = dividers(ws_key(ws))
    local div = ax + r.x * aw
    if math.abs(c.x - div) <= GRAB then
        local left, right = false, false
        for _, w in ipairs(wins) do
            local x1, y1, x2, y2 = edges(w)
            if c.y >= y1 - GRAB and c.y <= y2 + GRAB then
                if math.abs(x2 - div) < NEAR then left = true end
                if math.abs(x1 - div) < NEAR then right = true end
            end
        end
        if left and right then return "x" end
    end
    local side = c.x < div and "yl" or "yr"
    local yd = ay + r[side] * ah
    if math.abs(c.y - yd) <= GRAB then
        local above, below = false, false
        for _, w in ipairs(wins) do
            local x1, y1, x2, y2 = edges(w)
            if c.x >= x1 - GRAB and c.x <= x2 + GRAB then
                if math.abs(y2 - yd) < NEAR then above = true end
                if math.abs(y1 - yd) < NEAR then below = true end
            end
        end
        if above and below then return side end
    end
    return nil
end

S.divider_at = divider_at

-- the dividers at the edges of w nearest the pointer (Super + right-drag)
local function dividers_of(w, c, m)
    local id = ws_key(w.workspace)
    if not (id and m) then return {} end
    local ax, ay, aw, ah = area(m)
    local r = dividers(id)
    local x1, y1, x2, y2 = edges(w)
    local div, out = ax + r.x * aw, {}
    if math.abs((c.x > (x1 + x2) / 2 and x2 or x1) - div) < NEAR then out[#out + 1] = "x" end
    local side = (x1 + x2) / 2 < div and "yl" or "yr"
    if math.abs((c.y > (y1 + y2) / 2 and y2 or y1) - (ay + r[side] * ah)) < NEAR then out[#out + 1] = side end
    return out
end

local function start_resize(which, c, m, ws)
    local _, _, aw, ah = area(m)
    local r = dividers(ws_key(ws))
    drag.resize = { which = which, ws = ws_key(ws), selector = ws_selector(ws), aw = aw, ah = ah,
                    cx = c.x, cy = c.y, x = r.x, yl = r.yl, yr = r.yr }   -- the dividers when it started
end

local function do_resize(c)
    local z = drag.resize
    local r, changed = dividers_rw(z.ws), false
    for _, k in ipairs(z.which) do
        local v = k == "x" and clamp(z.x + (c.x - z.cx) / z.aw) or clamp(z[k] + (c.y - z.cy) / z.ah)
        if math.abs(v - r[k]) > 0.001 then r[k] = v; changed = true end
    end
    if changed then
        local w = tiled_on(z.selector)[1]
        if w then refresh(w) end
    end
end

-- Super + Alt + H / J / K / L: move a divider that way (hold to repeat)
function S.nudge(dir, w)
    w = w or hl.get_active_window()
    if not w then return end
    if w.floating then
        local dx = dir == "left" and -FLOAT_STEP or dir == "right" and FLOAT_STEP or 0
        local dy = dir == "up" and -FLOAT_STEP or dir == "down" and FLOAT_STEP or 0
        run(hl.dsp.window.resize({ x = dx, y = dy, relative = true, window = sel(w) }))
        return
    end
    local id = ws_key(w.workspace)
    local m = w.monitor or hl.get_monitor_at_cursor()
    if not (id and m) then return end
    local r = dividers_rw(id)
    if dir == "left" or dir == "right" then
        r.x = clamp(r.x + (dir == "right" and STEP or -STEP))
    else
        local ax, _, aw = area(m)
        local x1, _, x2 = edges(w)
        local side = (x1 + x2) / 2 < ax + r.x * aw and "yl" or "yr"
        r[side] = clamp(r[side] + (dir == "down" and STEP or -STEP))
    end
    refresh(w)
end

-- 0 in adjustment mode: this workspace's dividers back in the middle (snapped windows keep their zone)
function S.reset(w)
    w = w or hl.get_active_window()
    local ws = w and w.workspace or hl.get_active_workspace()
    local id = ws_key(ws)
    if not id then return end
    ratios[id] = nil
    local first = tiled_on(ws_selector(ws))[1]
    if first then refresh(first) end
end

-- Super + O: windows that aren't snapped go side by side ↔ stacked, on this workspace
function S.toggle_split(w)
    w = w or hl.get_active_window()
    local ws = w and w.workspace or hl.get_active_workspace()
    local id = ws_key(ws)
    if not id then return end
    stacked[id] = not stacked[id] or nil
    local first = tiled_on(ws_selector(ws))[1]
    if first then refresh(first) end
end

-- the tiled window next to w in direction dir (nearest centre that way), or nil
local function neighbour(w, dir)
    local x1, y1, x2, y2 = edges(w)
    local cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
    local best, best_d
    for _, o in ipairs(tiled_on(ws_selector(w.workspace))) do
        if o.address ~= w.address then
            local a1, b1, a2, b2 = edges(o)
            local ox, oy = (a1 + a2) / 2, (b1 + b2) / 2
            local dx, dy = ox - cx, oy - cy
            local ahead = (dir == "left" and dx < -1) or (dir == "right" and dx > 1)
                       or (dir == "up" and dy < -1) or (dir == "down" and dy > 1)
            local d = dx * dx + dy * dy
            if ahead and (not best_d or d < best_d) then best, best_d = o, d end
        end
    end
    return best
end

-- Ctrl + direction in adjustment mode: w and its neighbour change places
function S.swap(dir, w)
    w = w or hl.get_active_window()
    if not w or w.floating then return nil end
    local o = neighbour(w, dir)
    if not o then return nil end
    local za, zb = zones[w.address], zones[o.address]
    if za or zb then
        zones[w.address], zones[o.address] = zb, za                    -- snapped: trade zones
    else
        run(hl.dsp.window.move({ direction = dir, window = sel(w) }))   -- not snapped: trade places in the order
    end
    refresh(w)
    return o
end

-- ── adjustment mode (Super + Enter), like Pop!_OS ────────────────────────────────────────────────
local adjust                                  -- { id, ratios, stacked, wins = address → state, moves, timer, dim }

-- the focused window is the one being adjusted: white border, the rest dimmed; then back to the theme
local function highlight(on)
    if on then
        local before = { hl.get_config("decoration.dim_inactive"), hl.get_config("decoration.dim_strength") }
        hl.config({ general = { col = { active_border = HIGHLIGHT } },
                    decoration = { dim_inactive = true, dim_strength = DIM } })
        return before
    end
    if Borders then
        Borders(true)                                                  -- hyprland.lua: the theme's border colours
    else
        local ok, C = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/colors.lua")
        if ok and C then hl.config({ general = { col = { active_border = { colors = C.active, angle = 45 } } } }) end
    end
end

local function window_state(w)
    local x, y = v2(w.at)
    local ww, wh = v2(w.size)
    return { zone = zones[w.address], floating = w.floating, x = x, y = y, w = ww, h = wh }
end

local function adjust_finish(cancel)
    local a = adjust
    if not a then return end
    adjust = nil
    run(hl.dsp.submap("reset"))
    if a.timer then a.timer:set_enabled(false) end
    highlight(false)
    hl.config({ decoration = { dim_inactive = a.dim[1] == true, dim_strength = tonumber(a.dim[2]) or 0.5 } })
    if not cancel then return end
    ratios[a.id], stacked[a.id] = a.ratios, a.stacked                 -- undo: dividers, orientation…
    local any
    for addr, s in pairs(a.wins) do                                    -- …and each window's zone / floating
        local w = hl.get_window("address:" .. addr)
        if w then
            zones[addr] = s.zone
            if s.floating and not w.floating then
                run(hl.dsp.window.float({ action = "enable", window = sel(w) }))
                run(hl.dsp.window.resize({ x = s.w, y = s.h, window = sel(w) }))
                run(hl.dsp.window.move({ x = s.x, y = s.y, window = sel(w) }))
            elseif not s.floating and w.floating then
                run(hl.dsp.window.float({ action = "disable", window = sel(w) }))
            end
            if (w.fullscreen or 0) == 1 then run(hl.dsp.window.fullscreen({ mode = "maximized", window = sel(w) })) end
            if not s.floating then any = w end
        end
    end
    for i = #a.moves, 1, -1 do                                         -- swaps of unsnapped windows, backwards
        local m = a.moves[i]
        local w = hl.get_window("address:" .. m.addr)
        if w then run(hl.dsp.window.move({ direction = m.back, window = sel(w) })) end
    end
    if any then refresh(any) end
end

S.adjust_finish = adjust_finish             -- for tests (Enter = false, Esc = true)

local function adjust_key(action)
    return function()
        if not adjust then return end
        adjust.timer:set_timeout(ADJUST_IDLE)                          -- a key: 10 s more
        local w = hl.get_active_window()
        if w then action(w) end
    end
end

function S.adjust_begin(w)                    -- w: for tests; the keys use the focused window
    w = w or hl.get_active_window()
    if not w or adjust then return end
    local ws = w.workspace
    local id = ws_key(ws)
    if not id then return end
    local copy = ratios[id] and { x = ratios[id].x, yl = ratios[id].yl, yr = ratios[id].yr } or nil
    adjust = { id = id, ratios = copy, stacked = stacked[id], wins = {}, moves = {} }
    for _, o in ipairs(hl.get_workspace_windows(ws_selector(ws)) or {}) do adjust.wins[o.address] = window_state(o) end
    adjust.timer = hl.timer(function() adjust_finish(false) end, { timeout = ADJUST_IDLE, type = "oneshot" })
    adjust.dim = highlight(true)
    run(hl.dsp.submap("adjust"))
end

hl.define_submap("adjust", function()
    local back = { left = "right", right = "left", up = "down", down = "up" }
    for _, k in ipairs({ { "h", "left" }, { "j", "down" }, { "k", "up" }, { "l", "right" },
                         { "left", "left" }, { "down", "down" }, { "up", "up" }, { "right", "right" } }) do
        local key, dir = k[1], k[2]
        hl.bind(key, adjust_key(function(w) S.arrow(dir, w) end))
        hl.bind("SHIFT + " .. key, adjust_key(function(w) S.nudge(dir, w) end), { repeating = true })
        hl.bind("CTRL + " .. key, adjust_key(function(w)
            local was_snapped = zones[w.address]
            local o = S.swap(dir, w)
            if o and not was_snapped and not zones[o.address] then
                adjust.moves[#adjust.moves + 1] = { addr = w.address, back = back[dir] }
            end
        end))
    end
    hl.bind("0", adjust_key(function(w) S.reset(w) end))
    hl.bind("Return", function() adjust_finish(false) end)
    hl.bind("KP_Enter", function() adjust_finish(false) end)
    hl.bind("Escape", function() adjust_finish(true) end)
end)

local function watch()
    if not drag then return end
    drag.ticks = drag.ticks + 1
    if drag.ticks * TICK > MAX_DRAG then S.release() return end
    local w, c = hl.get_active_window(), hl.get_cursor_pos()
    if not (w and c) then return end
    if drag.resize then do_resize(c) return end
    local x, y = v2(w.at)
    local ww, wh = v2(w.size)
    if not drag.addr then                                         -- first look: what's under the pointer now
        local m = hl.get_monitor_at_cursor()
        if drag.right then                                        -- Super + right-drag on a tiled window
            local which = (not w.floating) and dividers_of(w, c, m) or {}
            if #which > 0 then start_resize(which, c, m, w.workspace) else drag = nil end
            return
        end
        local d = divider_at(c, m)                                -- left button on the gap between windows
        if d then start_resize({ d }, c, m, m.active_workspace) return end
        drag.addr, drag.floating = w.address, w.floating
        drag.wx, drag.wy, drag.w, drag.h, drag.cx, drag.cy = x, y, ww, wh, c.x, c.y
        return
    end
    if w.address ~= drag.addr then return end
    -- moving with the pointer, compared with the last look: a tiled window first jumps (Hyprland
    -- floats it at another size under the pointer), so the very first position can't be used
    local p = drag.prev
    drag.prev = { x = x, y = y, w = ww, h = wh, cx = c.x, cy = c.y }
    if not drag.moving then
        if not p then return end
        local cdx, cdy = c.x - p.cx, c.y - p.cy
        if math.abs(cdx) + math.abs(cdy) < 2 then return end              -- the pointer didn't move
        local follows = math.abs((x - p.x) - cdx) < 3 and math.abs((y - p.y) - cdy) < 3
        local same = math.abs(ww - p.w) < 2 and math.abs(wh - p.h) < 2
        drag.hits = (follows and same) and (drag.hits or 0) + 1 or 0
        if drag.hits < 2 then return end
        drag.moving = true
        drag.dw, drag.dh = ww, wh                                         -- its size while dragged
        drag.gx, drag.gy = (c.x - x) / math.max(ww, 1), (c.y - y) / math.max(wh, 1)   -- where it's held
    end
    local m = hl.get_monitor_at_cursor()
    local zone = m and zone_at(c, m) or nil
    local shown = zone and (m.name .. zone) or nil
    if shown ~= drag.shown then
        drag.shown, drag.zone = shown, zone
        preview(m, zone)
    end
end

-- an error in here must not stop dragging for good: report it once, forget this drag
local tick_warned = false
local function tick()
    local ok, err = pcall(watch)
    if not ok then
        drag = nil
        if not tick_warned then
            tick_warned = true
            hl.exec_cmd("notify-send -a Hyprland 'Window snapping error' " .. shell_quote(err))
        end
    end
end

local poll                                   -- made on the first press (not while the config is being checked)
local function start_watching(d)
    drag = d
    if not poll then poll = hl.timer(tick, { timeout = TICK, type = "repeat" }) end
    poll:set_enabled(true)
end

function S.press() start_watching({ ticks = 0 }) end

function S.press_right()
    local super = false
    for _, k in ipairs({ "Super_L", "Super_R" }) do
        local ok, down = pcall(hl.is_key_down, k)
        if ok and down then super = true end
    end
    if not super then return end                                  -- a plain right-click: not ours
    start_watching({ ticks = 0, right = true })
end

function S.release()
    if poll then poll:set_enabled(false) end
    local d = drag
    drag = nil
    if not (d and d.moving) then return end
    if d.shown then preview(nil, nil) end
    -- after Hyprland has finished its own drop
    hl.timer(function() finish(d) end, { timeout = DROP_DELAY, type = "oneshot" })
end

hl.on("window.destroy", function(w) if w and w.address then zones[w.address], saved[w.address] = nil, nil end end)

local key = KEY or function() end        -- shortcut descriptions (hyprland.lua); absent in the tests
hl.bind("SUPER + Return", function() S.adjust_begin() end, key("Windows", "Adjustment mode", "Super + Enter"))
hl.bind("SUPER + KP_Enter", function() S.adjust_begin() end, key("Windows"))
hl.bind("SUPER + CTRL + left", function() local w = hl.get_active_window(); if w then S.place(w, "left") end end,
        key("Windows", "Snap to the left / right half", "Super + Ctrl + ← / →"))
hl.bind("SUPER + CTRL + right", function() local w = hl.get_active_window(); if w then S.place(w, "right") end end, key("Windows"))
hl.bind("SUPER + O", function() S.toggle_split() end, key("Windows", "Side by side ↔ stacked"))

return S
