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
-- Keys, like Windows: Super + ← / → = left / right half (in a quarter: same height, that side) ·
-- Super + ↑ = whole screen; from a half: its top quarter; from a bottom quarter: the half again ·
-- Super + ↓ = from a top quarter: the half again; from a half: its bottom quarter; from a bottom quarter
-- or the whole screen: back to how it was (with the others again, or floating if it was).
--
-- The tiling itself is a Lua layout, "lua:snap" (S.recalculate below): Hyprland gives it the usable
-- area and the tiled windows, it says where each goes (Hyprland adds the gaps and borders).
-- Windows without a zone split the free space in halves, newest last, along the longer side.
--
-- Hyprland has no "window is being dragged" event: while the left button is down (the press/release
-- binds in hyprland.lua call S.press / S.release) a timer watches the focused window; if it moves
-- with the pointer, keeping its size, it's being dragged.

local S = {}
local EDGE   = 8      -- logical px from the screen edge that count as "at the edge"
local CORNER = 80     -- px along an edge, from a corner, that count as that corner
local TICK   = 30     -- ms between looks while the button is down

-- name → fraction of the usable area: x, y, w, h
local ZONES = {
    left  = { 0, 0, 1/2, 1 },   right  = { 1/2, 0, 1/2, 1 },
    top   = { 0, 0, 1, 1/2 },   bottom = { 0, 1/2, 1, 1/2 },
    max   = { 0, 0, 1, 1 },
    tl = { 0, 0, 1/2, 1/2 }, tr = { 1/2, 0, 1/2, 1/2 }, bl = { 0, 1/2, 1/2, 1/2 }, br = { 1/2, 1/2, 1/2, 1/2 },
    third1 = { 0, 0, 1/3, 1 }, third2 = { 1/3, 0, 1/3, 1 }, third3 = { 2/3, 0, 1/3, 1 },
    twothirds1 = { 0, 0, 2/3, 1 }, twothirds2 = { 1/3, 0, 2/3, 1 },
}

local zones = {}      -- address → { zone = name, seq = n }: where a tiled window is snapped
local saved = {}      -- address → where a FLOATING window was before its snap (to put it back)
local seq = 0
local drag            -- the drag being watched (nil when the button is up)

local function v2(t, a, b)                  -- Hyprland gives {x=,y=} or {width=,height=} or {1,2}
    if type(t) ~= "table" then return 0, 0 end
    return t.x or t.width or t[1] or 0, t.y or t.height or t[2] or 0
end

local function gaps(key)
    local g = hl.get_config(key)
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
    local f = ZONES[zone]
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
local function sel(w) return "address:" .. w.address end

-- show / hide the preview (bar-panels draws it)
local function preview(m, zone)
    local cmd = "gdbus call --session --dest local.BarPanels --object-path /local/BarPanels "
        .. "--method org.freedesktop.Application.ActivateAction "
    if zone then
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

-- Super + arrows: where each arrow takes a window from where it is now
local ARROWS = {
    left  = { tl = "tl", tr = "tl", bl = "bl", br = "bl", _ = "left" },
    right = { tl = "tr", tr = "tr", bl = "br", br = "br", _ = "right" },
    up    = { left = "tl", right = "tr", bl = "left", br = "right", tl = false, tr = false, max = false, _ = "max" },
    down  = { tl = "left", tr = "right", left = "bl", right = "br", bl = "restore", br = "restore", max = "restore", _ = false },
}
S.ARROWS = ARROWS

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
local function zone_rect(A, zone)
    local f = ZONES[zone]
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
S.free_rects = free_rects

-- n windows in rect r: each next one splits what's left in half, along the longer side
local function halves(r, n)
    local out, cur = {}, { x = r.x, y = r.y, w = r.w, h = r.h }
    for _ = 1, n - 1 do
        if cur.w >= cur.h then
            out[#out + 1] = { x = cur.x, y = cur.y, w = cur.w / 2, h = cur.h }
            cur = { x = cur.x + cur.w / 2, y = cur.y, w = cur.w / 2, h = cur.h }
        else
            out[#out + 1] = { x = cur.x, y = cur.y, w = cur.w, h = cur.h / 2 }
            cur = { x = cur.x, y = cur.y + cur.h / 2, w = cur.w, h = cur.h / 2 }
        end
    end
    out[#out + 1] = cur
    return out
end

-- the plan: target → box. Pure (tests call it with plain tables).
function S.plan(A, targets)
    local snapped, rest = {}, {}
    for _, t in ipairs(targets) do
        local a = t.window and t.window.address
        local z = a and zones[a]
        if z and ZONES[z.zone] and z.zone ~= "max" then
            snapped[#snapped + 1] = { t = t, a = a, seq = z.seq, r = zone_rect(A, z.zone) }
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
    local function rects() local r = {} for i, k in ipairs(kept) do r[i] = k.r end return r end
    local holes = free_rects(A, rects())
    while #rest > 0 and #holes == 0 and #kept > 0 do                -- no room: the oldest snap lets go
        local old = table.remove(kept)
        zones[old.a] = nil
        rest[#rest + 1] = old.t
        holes = free_rects(A, rects())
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
            for _, r in ipairs(halves(b.h, b.n)) do
                plan[#plan + 1] = { t = rest[i], r = r }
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
            hl.exec_cmd("notify-send -a Hyprland 'Window layout error' " .. string.format("%q", tostring(err)))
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

local function tick()
    if not drag then return end
    drag.ticks = drag.ticks + 1
    if drag.ticks * TICK > 60000 then S.release() return end      -- a lost "button up" can't keep it going
    local w, c = hl.get_active_window(), hl.get_cursor_pos()
    if not (w and c) then return end
    local x, y = v2(w.at)
    local ww, wh = v2(w.size)
    if not drag.addr then                                         -- first look: what's under the pointer now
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
    local key = zone and (m.name .. zone) or nil
    if key ~= drag.shown then
        drag.shown, drag.zone, drag.zone_monitor = key, zone, m and m.name
        preview(m, zone)
    end
end

local poll                                   -- made on the first press (not while the config is being checked)

function S.press()
    drag = { ticks = 0 }
    if not poll then poll = hl.timer(tick, { timeout = TICK, type = "repeat" }) end
    poll:set_enabled(true)
end

function S.release()
    if poll then poll:set_enabled(false) end
    local d = drag
    drag = nil
    if not (d and d.moving) then return end
    if d.shown then preview(nil, nil) end
    -- after Hyprland has finished its own drop
    hl.timer(function() finish(d) end, { timeout = 40, type = "oneshot" })
end

hl.on("window.destroy", function(w) if w and w.address then zones[w.address], saved[w.address] = nil, nil end end)

for _, dir in ipairs({ "left", "right", "up", "down" }) do
    hl.bind("SUPER + " .. dir, function() S.arrow(dir) end)
end

return S
