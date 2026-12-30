--[[
Skill Book: the window, for the controller and the mouse.

  Up Down      the skill                 L1 / R1    the page          Left Right   the group (White Magic, Songs...)
  Cross        where to pin it           Square     its target        Triangle     undoes the last pin
  L2 or R2 held and a button of the hotbar: pins the skill right there          Circle   back, then closes
]]

local imgui = require('imgui')
local ffxi = require('ffxistyle')
local buttons = require('buttons')
local book = require('book')
local icons = require('icons')
local link = require('link')
local ownbar = require('ownbar')

local M = {}

M.visible = { false }
M.settings = nil -- from skillbook.lua
M.save = function() end

local C = ffxi.C
local PAGES = {}

for _, one in ipairs(book.PAGES) do PAGES[#PAGES + 1] = one end
PAGES[#PAGES + 1] = { id = 'options', name = 'Options' }

local page = 1
local at, scroll, group = {}, {}, {} -- of each page
local all = { ma = {}, ja = {}, ws = {}, pet = {} }
local read_at, read_for = -100, ''
local panel = nil -- { place = <index>, slot }
local place_was = 1
local note = nil

-- What there is -----------------------------------------------------------------------------------------------

local function read(now)
    local me = book.Me()
    local who = me and table.concat({ me.main, me.main_level, me.sub, me.sub_level, tostring(M.settings.everything) }, ' ') or ''

    if who == read_for and now - read_at < 3 then return end
    read_at, read_for = now, who
    all = book.Read(M.settings.everything)
end

function M.Refresh()
    read_at = -100
end

local function id_of()
    return PAGES[page].id
end

local function groups()
    return book.Groups(all[id_of()] or {})
end

local function list()
    local id = id_of()
    local names, now = groups(), nil

    for _, name in ipairs(names) do
        if name == group[id] then now = name end
    end
    group[id] = now or book.ALL
    return book.Filter(all[id] or {}, group[id])
end

local function target_of(one)
    local key = one.kind .. ':' .. one.name
    local can = book.TargetsOf(one)

    for _, target in ipairs(can) do
        if target == M.settings.targets[key] then return target, can end
    end
    return can[1], can
end

local function chosen()
    if id_of() == 'options' then return nil end

    local skills = list()
    local one = skills[at[id_of()] or 1]

    if one then one.target = target_of(one) end
    return one, #skills
end

local function say(words)
    note = { words, os.clock() + 7 }
end

-- Names -------------------------------------------------------------------------------------------------------

local PLACE_NAMES = { L2R2 = 'L2 + R2', R2L2 = 'R2 + L2', L2x2 = 'L2 twice', R2x2 = 'R2 twice' }
local SLOT_NAMES = { 'Up', 'Right', 'Down', 'Left', 'Triangle', 'Circle', 'Cross', 'Square' }
local KEYS = { Ctrl = true, Alt = true }

local function place_name(id)
    return tonumber(id) and 'Hotbar ' .. id or PLACE_NAMES[id] or id
end

local function slot_name(id, slot)
    if tonumber(id) then return ('Hotbar %s, slot %d'):format(id, slot) end
    if KEYS[id] then return ('%s + %d'):format(id, slot % 10) end
    return place_name(id) .. ' + ' .. (SLOT_NAMES[slot] or '?')
end

local NOWHERE = {
    off = 'There is no hotbar on. The one of the book is off in Options.',
    wait = 'Still looking for a hotbar. Try again in a moment.',
    xiui = 'XIUI is open without the bridge of the Skill Book (modules\\skillbook.lua).',
}

local function nowhere()
    local who, name = link.Who()

    if who == 'xiui' or who == 'own' then return #link.Places() == 0 and 'The hotbar has no bar on.' or nil end
    return NOWHERE[name or who] or ('Pins cannot go to %s. Turn the hotbar of the book on in Options.'):format(name or 'this hotbar')
end

-- Doing it ----------------------------------------------------------------------------------------------------

function M.OnDone(what, place, slot, name, old)
    if what == 'pin' then
        say(('%s is on %s.%s'):format(name, slot_name(place, slot), old ~= '' and old ~= name and ' It was ' .. old .. '.' or ''))
    elseif what == 'clear' then
        say(old ~= '' and ('%s is off %s.'):format(old, slot_name(place, slot)) or 'There was nothing there.')
    elseif what == 'undo' then
        say(('Undone: %s is %s.'):format(slot_name(place, slot), name ~= '' and 'again ' .. name or 'empty again'))
    elseif what == 'nothing' then
        say('Nothing to undo.')
    else
        say('It could not be pinned there.')
    end
    if place and place ~= '' then link.Look(place) end
end

function M.PinChosen(place, slot)
    local one = chosen()

    if one == nil then return end
    link.Pin(place, slot, one)
    panel = nil
end

local function look()
    local place = panel and link.Places()[panel.place]

    if place then link.Look(place.id) end
end

local function open_panel()
    if chosen() == nil then return end

    local why = nowhere()

    if why then return say(why) end
    panel = { place = math.min(place_was, #link.Places()), slot = 1 }
    look()
end

local function change_place(by)
    local places = link.Places()

    if #places == 0 then panel = nil return end
    panel.place = (panel.place - 1 + by) % #places + 1
    panel.slot = math.min(panel.slot, places[panel.place].count)
    place_was = panel.place
    look()
end

local function change_target()
    local one = chosen()

    if one == nil then return end

    local now, can = target_of(one)

    for i, target in ipairs(can) do
        if target == now then
            M.settings.targets[one.kind .. ':' .. one.name] = can[i % #can + 1]
            break
        end
    end
    if #can == 1 then say('This one has only one target.') end
    M.save()
end

local function change_group(by)
    local names = groups()

    for i, name in ipairs(names) do
        if name == group[id_of()] then
            group[id_of()] = names[(i - 1 + by) % #names + 1]
            at[id_of()], scroll[id_of()] = 1, 0
            return
        end
    end
end

local BARS = { 'auto', 'on', 'off' }

local OPTIONS = {
    {
        name = 'Hotbar of the book', about = 'Auto: it shows by itself when no other hotbar is on. On: always, and the pins go to it. Off: never.',
        value = function() return ({ auto = 'Auto', on = 'On', off = 'Off' })[M.settings.own_bar] end,
        turn = function(by)
            for i, one in ipairs(BARS) do
                if one == M.settings.own_bar then M.settings.own_bar = BARS[(i - 1 + by) % 3 + 1] return end
            end
        end,
    },
    {
        name = 'Keyboard rows', about = 'The slots of Ctrl + 1 to 0 and Alt + 1 to 0 on the hotbar of the book. An empty one still uses the macro of the game.',
        value = function() return M.settings.keys and 'On' or 'Off' end,
        turn = function() M.settings.keys = not M.settings.keys end,
    },
    {
        name = 'Size', about = 'The size of the hotbar of the book.',
        value = function() return ('%d%%'):format(M.settings.size * 100 + 0.5) end,
        turn = function(by) M.settings.size = math.max(0.6, math.min(2, math.floor(M.settings.size * 10 + by + 0.5) / 10)) end,
    },
    {
        name = 'Height', about = 'How far from the bottom of the screen the hotbar of the book is.',
        value = function() return tostring(M.settings.up) end,
        turn = function(by) M.settings.up = math.max(0, math.min(800, M.settings.up + by * 20)) end,
    },
    {
        name = 'Magic not learned yet', about = 'Shows the magic of your jobs that you do not have yet, with its level. Some may not exist on this server.',
        value = function() return M.settings.everything and 'On' or 'Off' end,
        turn = function() M.settings.everything = not M.settings.everything end,
    },
}

local function turn(i, by)
    OPTIONS[i].turn(by)
    M.save()
end

local function change_page(by)
    page, panel = (page - 1 + by) % #PAGES + 1, nil
end

function M.Open()
    M.visible[1], panel, note = true, nil, nil
    read_at = -100
end

function M.Close()
    M.visible[1], panel = false, nil
    link.Arm(nil)
end

function M.Toggle()
    if M.visible[1] then M.Close() else M.Open() end
end

-- The controller ------------------------------------------------------------------------------------------------

local BUTTON = { UP = 0, DOWN = 1, LEFT = 2, RIGHT = 3, START = 4, BACK = 5, LB = 8, RB = 9, A = 12, B = 13, X = 14, Y = 15 }
local NAMES = {}

for name, id in pairs(BUTTON) do NAMES[id] = name end

local REPEATS = { UP = true, DOWN = true }
local WAYS = { UP = { 0, -1 }, DOWN = { 0, 1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
local queue, held, ours = {}, nil, {}

-- `triggers`: L2 or R2 is held, and the buttons are the hotbar's. True when the game must not see the button.
function M.OnButton(e, triggers)
    local name = NAMES[e.button]

    if name == nil then return false end

    if e.state ~= 1 then
        if held and held.name == name then held = nil end

        local mine = ours[name] == true

        ours[name] = nil
        return mine
    end

    if not M.visible[1] then return false end
    if name == 'START' then
        M.Close()
        return false
    end
    if triggers then return false end

    ours[name] = true
    if name ~= 'BACK' then queue[#queue + 1] = name end
    held = REPEATS[name] and { name = name, at = os.clock() + 0.32 } or nil
    return true
end

local function next_button()
    local now = table.remove(queue, 1)

    if now == nil and held and os.clock() >= held.at then
        now, held.at = held.name, os.clock() + 0.07
    end
    return now
end

-- Where the slots of a place are, in slots.
local function spots(place)
    local out = {}

    if tonumber(place.id) or KEYS[place.id] then
        local columns = place.count > 6 and math.ceil(place.count / 2) or place.count

        for slot = 1, place.count do out[slot] = { (slot - 1) % columns, math.floor((slot - 1) / columns) } end
        return out, columns, math.ceil(place.count / columns)
    end
    return ownbar.CROSS, ownbar.CROSS_W, ownbar.CROSS_H
end

local function move(place, slot, way)
    local where = spots(place)
    local from, best, found = where[slot], nil, slot

    for i, to in ipairs(where) do
        local dx, dy = to[1] - from[1], to[2] - from[2]
        local along = dx * way[1] + dy * way[2]
        local cost = along + 2 * math.abs(dx * way[2] - dy * way[1])

        if along > 0.1 and (best == nil or cost < best) then best, found = cost, i end
    end
    return found
end

local function on_button(name)
    if panel then
        local place = link.Places()[panel.place]

        if place == nil or name == 'B' then panel = nil
        elseif name == 'LB' then change_place(-1)
        elseif name == 'RB' then change_place(1)
        elseif WAYS[name] then panel.slot = move(place, panel.slot, WAYS[name])
        elseif name == 'A' then M.PinChosen(place.id, panel.slot)
        elseif name == 'X' then link.Clear(place.id, panel.slot)
        elseif name == 'Y' then link.Undo() end
        return
    end

    local id = id_of()

    if name == 'LB' then return change_page(-1) end
    if name == 'RB' then return change_page(1) end
    if name == 'B' then return M.Close() end

    local count = id == 'options' and #OPTIONS or #list()
    local now = at[id] or 1

    if (name == 'UP' or name == 'DOWN') and count > 0 then
        at[id] = name == 'UP' and (now - 2) % count + 1 or now % count + 1
    elseif id == 'options' then
        if name == 'LEFT' then turn(now, -1) elseif name == 'RIGHT' or name == 'A' then turn(now, 1) end
    elseif name == 'LEFT' then change_group(-1)
    elseif name == 'RIGHT' then change_group(1)
    elseif name == 'A' then open_panel()
    elseif name == 'X' then change_target()
    elseif name == 'Y' then link.Undo() end
end

-- Drawing ----------------------------------------------------------------------------------------------------------

local draw, unit = nil, 1

local function u32(color, alpha)
    return imgui.GetColorU32({ color[1], color[2], color[3], (color[4] or 1) * (alpha or 1) })
end

local function text(x, y, words, color)
    draw:AddText({ x, y }, u32(color or C.white), words)
end

local function width_of(words)
    local w = imgui.CalcTextSize(words)

    return type(w) == 'number' and w or 0
end

local function box(x, y, w, h)
    draw:AddRectFilled({ x, y }, { x + w, y + h }, u32(C.inner, 0.75), 3)
    draw:AddRect({ x, y }, { x + w, y + h }, u32(C.line_inner), 3, 0, 1)
end

local function paragraph(x, y, w, words, color)
    local line = ''

    for word in words:gmatch('%S+') do
        local try = line == '' and word or line .. ' ' .. word

        if width_of(try) > w and line ~= '' then
            text(x, y, line, color)
            y, line = y + 18 * unit, word
        else
            line = try
        end
    end
    text(x, y, line, color)
    return y + 18 * unit
end

-- A place for the mouse. Returns hovered, clicked, right-clicked.
local function area(id, x, y, w, h)
    imgui.SetCursorScreenPos({ x, y })
    imgui.InvisibleButton('##skillbook_' .. id, { math.max(1, w), math.max(1, h) })
    return imgui.IsItemHovered(), imgui.IsItemClicked(0), imgui.IsItemClicked(1)
end

-- Names side by side with L1 and R1 at the ends. Returns the one the mouse clicked.
local function tabs(id, x, y, w, names, now)
    local clicked = nil
    local size = imgui.GetTextLineHeight() + 4 * unit
    local edge = buttons.Width('L1', size) + 6 * unit
    local each = (w - 2 * edge) / #names
    local by = y + (22 * unit - size) / 2

    buttons.Glyph(draw, 'L1', x, by, size)
    buttons.Glyph(draw, 'R1', x + w - buttons.Width('R1', size), by, size)
    for i, name in ipairs(names) do
        local tx = x + edge + (i - 1) * each

        draw:AddRectFilled({ tx + 1, y }, { tx + each - 1, y + 22 * unit }, u32(i == now and C.button_on or C.button), 3)
        draw:PushClipRect({ tx + 1, y }, { tx + each - 1, y + 22 * unit }, true)
        text(tx + math.max(2, (each - width_of(name)) / 2), y + 4 * unit, name, i == now and C.pink or C.dim)
        draw:PopClipRect()
        if select(2, area(id .. i, tx, y, each, 22 * unit)) then clicked = i end
    end
    return clicked
end

local wheel_from = nil

-- The list: line(i, x, y, w, on) draws each one. Returns the line the mouse is on and the one it clicked.
local function lines(id, count, now, x, y, w, h, line)
    local row = 30 * unit
    local total, from = count * row, scroll[id] or 0
    local hovered, clicked = nil, nil
    local mx, my = imgui.GetMousePos()
    local wheel = imgui.GetIO().MouseWheel or 0

    if wheel ~= 0 and mx >= x and mx <= x + w and my >= y and my <= y + h then
        from, wheel_from = from - wheel * row * 2, now
    elseif wheel_from ~= now then
        from, wheel_from = math.max(math.min(from, (now - 1) * row), now * row - h), nil
    end
    from = math.max(0, math.min(from, math.max(0, total - h)))
    scroll[id] = from

    local lx, lw = x + 20 * unit, w - 30 * unit

    draw:PushClipRect({ x, y }, { x + w, y + h }, true)
    for i = 1, count do
        local ly = y + (i - 1) * row - from

        if ly + row > y and ly < y + h then
            if i == now then
                draw:AddRectFilled({ lx - 4 * unit, ly + 1 }, { lx + lw, ly + row - 1 }, u32(C.button_on, 0.8), 3)
                ffxi.Arrow(draw, lx - 17 * unit, ly, row)
            end
            line(i, lx, ly, lw - 6 * unit, i == now)

            local top = math.max(y, ly)
            local over, click = area(id .. '_line' .. i, lx - 4 * unit, top, lw, math.min(ly + row, y + h) - top)

            if over then hovered = i end
            if click then clicked = i end
        end
    end
    draw:PopClipRect()

    if total > h then
        local size = math.max(row, h * h / total)
        local top = y + (h - size) * from / (total - h)

        draw:AddRectFilled({ x + w - 6 * unit, top }, { x + w - 3 * unit, top + size }, u32(C.grab), 2)
    end
    return hovered, clicked
end

local function icon_of(one, x, y, size, alpha)
    ownbar.Slot(draw, x, y, size, one, alpha or 1, false)
end

local function seconds(value)
    if value >= 60 and value % 60 == 0 then return ('%d min'):format(value / 60) end
    return ('%g s'):format(value)
end

local function about(one, x, y, w)
    icon_of(one, x, y, 48 * unit)
    text(x + 58 * unit, y + 4 * unit, one.name, C.gold)
    text(x + 58 * unit, y + 26 * unit, one.group, C.dim)
    y = y + 60 * unit
    draw:AddLine({ x, y - 5 * unit }, { x + w, y - 5 * unit }, u32(C.line_inner), 1)

    local facts = {}

    if one.level > 0 then facts[#facts + 1] = { 'Level', ('%d%s'):format(one.level, one.sub and ' (support job)' or '') } end
    if (one.mp or 0) > 0 then facts[#facts + 1] = { 'MP', tostring(one.mp) } end
    if (one.tp or 0) > 0 and one.tp < 5000 then facts[#facts + 1] = { 'TP', tostring(one.tp) } end
    if (one.cast or 0) > 0 then facts[#facts + 1] = { 'Casting', seconds(one.cast) } end
    if (one.recast or 0) > 0 then facts[#facts + 1] = { 'Recast', seconds(one.recast) } end
    if one.element then facts[#facts + 1] = { 'Element', one.element } end
    if not one.ready then facts[#facts + 1] = { 'Status', one.known and 'Your level is too low' or 'Not learned' } end
    facts[#facts + 1] = { 'Target', book.TARGETS[one.target] or one.target }

    for _, fact in ipairs(facts) do
        text(x, y, fact[1], C.dim)
        text(x + 80 * unit, y, fact[2], fact[1] == 'Status' and C.pink or C.white)
        y = y + 19 * unit
    end
    if one.about ~= '' then y = paragraph(x, y + 8 * unit, w, one.about, C.white) end
    return y
end

local function pin_panel(one, x, y, w, moved)
    local places = link.Places()

    panel.place = math.min(panel.place, #places)

    local place = places[panel.place]

    if place == nil then panel = nil return end
    panel.slot = math.min(panel.slot, place.count)

    icon_of(one, x, y, 30 * unit)
    text(x + 40 * unit, y + 7 * unit, 'Pin ' .. one.name .. ' on', C.gold)
    y = y + 40 * unit

    -- The place in the middle, with the ones before and after: there can be sixteen.
    local size = imgui.GetTextLineHeight() + 4 * unit

    draw:AddRectFilled({ x, y }, { x + w, y + 24 * unit }, u32(C.button_on), 3)
    buttons.Glyph(draw, 'L1', x + 3 * unit, y + (24 * unit - size) / 2, size)
    buttons.Glyph(draw, 'R1', x + w - buttons.Width('R1', size) - 3 * unit, y + (24 * unit - size) / 2, size)

    local name = ('%s   %d / %d'):format(place_name(place.id), panel.place, #places)

    text(x + (w - width_of(name)) / 2, y + 5 * unit, name, C.pink)
    if select(2, area('before', x, y, w / 2, 24 * unit)) then return change_place(-1) end
    if select(2, area('after', x + w / 2, y, w / 2, 24 * unit)) then return change_place(1) end
    y = y + 40 * unit

    local where, wide, tall = spots(place)
    local slot_size = math.min(w / wide, 56 * unit)
    local left = x + (w - wide * slot_size) / 2
    local slots = link.Slots(place.id)
    local cross = where == ownbar.CROSS

    for i, spot in ipairs(where) do
        local sx, sy = left + spot[1] * slot_size, y + spot[2] * slot_size
        local there = slots[i]

        if there and not there.id then
            for _, known in ipairs(all[there.kind == 'cmd' and 'ja' or there.kind] or {}) do
                if known.name == there.name then there.id = known.id end
            end
        end
        ownbar.Slot(draw, sx, sy, slot_size - 4 * unit, there, 1, i == panel.slot)
        if cross then ownbar.Button(draw, i, sx + slot_size * 0.60, sy + slot_size * 0.60, slot_size * 0.32)
        else text(sx + 4 * unit, sy + 1, tostring(KEYS[place.id] and i % 10 or i), C.dim) end

        local over, click, clear = area('slot' .. i, sx, sy, slot_size - 4 * unit, slot_size - 4 * unit)

        if over and moved then panel.slot = i end
        if clear then return link.Clear(place.id, i) end
        if click then return M.PinChosen(place.id, i) end
    end
    y = y + tall * slot_size + 12 * unit

    local there = slots[panel.slot]

    text(x, y, slot_name(place.id, panel.slot), C.white)
    y = paragraph(x, y + 19 * unit, w, there and 'Now: ' .. there.label or 'Empty', C.dim)
    if link.Who() == 'xiui' and not link.HasKeys() then
        paragraph(x, y + 8 * unit, w, 'For the keyboard bars of XIUI: /xiui hotbar layout both', C.dim)
    end
end

local function hints()
    if panel then
        return { { 'dpad', 'Slot' }, { 'L1', '' }, { 'R1', 'Bar' }, { 'cross', 'Pin' }, { 'square', 'Clear' }, { 'triangle', 'Undo' }, { 'circle', 'Back' } }
    end
    if id_of() == 'options' then return { { 'updown', 'Option' }, { 'leftright', 'Change' }, { 'circle', 'Close' } } end
    return {
        { 'updown', 'Skill' }, { 'leftright', 'Group' }, { 'cross', 'Pin' }, { 'square', 'Target' }, { 'triangle', 'Undo' }, { 'circle', 'Close' },
    }
end

local mouse_at = nil

local function body(width, pad, body_h)
    ffxi.Backdrop(true)
    draw = imgui.GetWindowDrawList()

    local ox, oy = imgui.GetCursorScreenPos()
    local name = next_button()

    if name then on_button(name) end

    local mx, my = imgui.GetMousePos()
    local moved = mouse_at ~= nil and (math.abs(mx - mouse_at[1]) > 2 or math.abs(my - mouse_at[2]) > 2)

    mouse_at = { mx, my }

    local inside = width - pad * 2
    local gap, left_w = 10 * unit, 400 * unit
    local names = {}

    for i, one in ipairs(PAGES) do names[i] = one.name end

    local clicked = tabs('page', ox, oy, inside, names, page)

    if clicked then change_page(clicked - page) end

    local id = id_of()
    local ly, lh = oy + 30 * unit, body_h - 30 * unit
    local rx, rw = ox + left_w + gap, inside - left_w - gap
    local rows = id == 'options' and OPTIONS or list()

    at[id] = math.max(1, math.min(at[id] or 1, #rows))
    box(ox, ly, left_w, lh)
    box(rx, ly, rw, lh)

    local top = ly + 6 * unit

    if id ~= 'options' and #groups() > 1 then
        local label = group[id]
        local lw = width_of(label)

        text(ox + (left_w - lw) / 2, top + 2 * unit, label, C.gold)
        text(ox + 14 * unit, top + 2 * unit, '<', C.cursor)
        text(ox + left_w - 22 * unit, top + 2 * unit, '>', C.cursor)
        draw:AddLine({ ox + 8 * unit, top + 22 * unit }, { ox + left_w - 8 * unit, top + 22 * unit }, u32(C.line_inner), 1)
        if select(2, area('group_before', ox, top, left_w / 2, 20 * unit)) then change_group(-1) end
        if select(2, area('group_after', ox + left_w / 2, top, left_w / 2, 20 * unit)) then change_group(1) end
        rows = list()
        at[id] = math.max(1, math.min(at[id], #rows))
        top = top + 26 * unit
    end

    if #rows == 0 then paragraph(ox + 14 * unit, top + 8 * unit, left_w - 28 * unit, PAGES[page].none, C.dim) end

    local _, click = lines(id, #rows, at[id], ox, top, left_w, ly + lh - 6 * unit - top, function(i, x, y, w, on)
        local one = rows[i]

        if id == 'options' then
            local value = one.value()

            text(x, y + 7 * unit, one.name, on and C.pink or C.white)
            text(x + w - width_of(value), y + 7 * unit, value, C.gold)
            return
        end

        local right = one.level > 0 and 'Lv ' .. one.level or ''

        icon_of(one, x, y + 2 * unit, 26 * unit, one.ready and 1 or 0.45)
        text(x + 34 * unit, y + 7 * unit, one.name, on and C.pink or one.ready and C.white or C.dim)
        text(x + w - width_of(right), y + 7 * unit, right, C.dim)
        if (one.mp or 0) > 0 then
            local mp = one.mp .. ' MP'

            text(x + w - 60 * unit - width_of(mp), y + 7 * unit, mp, C.dim)
        end
    end)

    if click then
        if id == 'options' then turn(click, 1)
        elseif click == at[id] and not panel then open_panel() end
        at[id], wheel_from = click, click
    end

    local x, y, w = rx + 12 * unit, ly + 10 * unit, rw - 24 * unit

    if id == 'options' then
        text(x, y, OPTIONS[at[id]].name, C.gold)
        paragraph(x, y + 26 * unit, w, OPTIONS[at[id]].about, C.white)
        link.Arm(nil)
    else
        local one = chosen()

        link.Arm(one)
        if one and panel then pin_panel(one, x, y, w, moved)
        elseif one then
            about(one, x, y, w)

            local why = nowhere()

            if not (note and os.clock() < note[2]) then
                paragraph(x, ly + lh - 48 * unit, w, why or 'Hold L2 or R2 and press a button of the hotbar to pin it there.', C.dim)
            end
        end
    end

    if note and os.clock() < note[2] then paragraph(x, ly + lh - 48 * unit, w, note[1], C.pink) end

    buttons.Center(draw, ox, oy + body_h + 10 * unit, inside, hints())
    imgui.SetCursorScreenPos({ ox, oy })
    imgui.Dummy({ inside, body_h + 28 * unit })
end

function M.Draw()
    if not M.visible[1] then
        queue, held = {}, nil
        return
    end
    read(os.clock())

    local screen = imgui.GetIO().DisplaySize

    unit = math.max(imgui.GetTextLineHeight() / 15, (screen.y or 1080) / 1500)

    local pad = 12 * unit
    local width, body_h = 800 * unit, 470 * unit

    imgui.SetNextWindowSize({ width, body_h + 62 * unit }, ImGuiCond_Always)
    imgui.SetNextWindowPos({ (screen.x - width) / 2, math.max(0, (screen.y - body_h) / 3.2) }, ImGuiCond_Appearing)

    ffxi.Push()
    imgui.PushStyleVar(ImGuiStyleVar_WindowPadding, { pad, 8 * unit })

    local flags = bit.bor(
        ImGuiWindowFlags_NoResize or 0, ImGuiWindowFlags_NoSavedSettings or 0, ImGuiWindowFlags_NoScrollbar or 0,
        ImGuiWindowFlags_NoScrollWithMouse or 0, ImGuiWindowFlags_NoCollapse or 0, ImGuiWindowFlags_NoDocking or 0
    )
    local ok, why = true, nil

    if imgui.Begin('Skill Book##skillbook', M.visible, flags) then ok, why = pcall(body, width, pad, body_h) end
    imgui.End()
    imgui.PopStyleVar(1)
    ffxi.Pop()

    if not ok then error(why, 0) end
end

return M
