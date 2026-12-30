--[[
Skill Book: its own hotbar, for when no other one is on.

  Controller   L2, R2 or L2 + R2 held, with the D-pad and the four buttons: 24 slots
  Keyboard     Ctrl + 1..0 and Alt + 1..0, as the macros of the game: 20 slots

An empty slot of the keyboard goes to the game as always. The pins are of each job and support job.
]]

local ffi = require('ffi')
local imgui = require('imgui')
local ffxi = require('ffxistyle')
local buttons = require('buttons')
local icons = require('icons')
local book = require('book')
local sprint = require('sprint')

local M = {}

M.PLACES = { { id = 'L2', count = 8 }, { id = 'R2', count = 8 }, { id = 'L2R2', count = 8 }, { id = 'Ctrl', count = 10 }, { id = 'Alt', count = 10 } }
M.settings = nil -- from skillbook.lua
M.save = function() end

local VERBS = { ma = '/ma', ja = '/ja', ws = '/ws', pet = '/pet', cmd = '/sprint' }
local last = nil
local key = nil -- the job and the support job
local me = nil
local pressed, pressed_at = nil, 0

-- The pins ------------------------------------------------------------------------------------------------

function M.Refresh()
    me = book.Me()
    key = me and ('j%d_%d'):format(me.main, me.sub) or nil
end

local function pins(place, make)
    local all = M.settings.pins

    if key == nil then return nil end
    if all[key] == nil and make then all[key] = {} end
    if all[key] == nil then return nil end
    if all[key][place] == nil and make then all[key][place] = {} end
    return all[key][place]
end

function M.At(place, slot)
    local here = pins(place)

    return here and here['s' .. slot] or nil
end

function M.Slots(place)
    local out = {}

    for slot = 1, 10 do
        local one = M.At(place, slot)

        if one then out[slot] = { kind = one.kind, name = one.name, label = one.name, id = one.id } end
    end
    return out
end

local function put(place, slot, what)
    local here = pins(place, true)

    if here == nil then return end
    here['s' .. slot] = what
    M.save()
end

-- Returns the name of what was there.
function M.Set(place, slot, skill)
    local old = M.At(place, slot)

    last = { key, place, slot, old }
    put(place, slot, skill and { kind = skill.kind, name = skill.name, target = skill.target, id = skill.id, mp = skill.mp or 0, timer = skill.timer } or nil)
    return old and old.name or ''
end

function M.Undo()
    if last == nil or last[1] ~= key then return nil end

    local _, place, slot, old = unpack(last, 1, 4)

    last = nil
    put(place, slot, old)
    return place, slot, old and old.name or ''
end

local function any(...)
    for _, place in ipairs({ ... }) do
        for slot = 1, 10 do
            if M.At(place, slot) then return true end
        end
    end
    return false
end

function M.HasPad() return any('L2', 'R2', 'L2R2') end

-- Using them ------------------------------------------------------------------------------------------------

function M.Command(one)
    if one.kind == 'cmd' then return VERBS.cmd end
    return ('%s "%s" <%s>'):format(VERBS[one.kind], one.name, one.target or 't')
end

function M.Use(place, slot)
    local one = M.At(place, slot)

    if one == nil or VERBS[one.kind] == nil then return false end
    pressed, pressed_at = place .. slot, os.clock()
    AshitaCore:GetChatManager():QueueCommand(1, M.Command(one))
    return true
end

-- Seconds until it can be used again.
local function wait_of(one)
    if one.kind == 'cmd' then return sprint.Left() end

    local ok, left = pcall(function()
        local recast = AshitaCore:GetMemoryManager():GetRecast()

        if one.kind == 'ma' then return recast:GetSpellTimer(one.id) / 60 end
        if one.kind == 'ws' or one.timer == nil then return 0 end
        for i = 0, 31 do
            if recast:GetAbilityTimerId(i) == one.timer and (one.timer ~= 0 or i == 0) then return recast:GetAbilityTimer(i) / 60 end
        end
        return 0
    end)

    return ok and left or 0
end

local function mp_and_tp()
    local ok, mp, tp = pcall(function()
        local party = AshitaCore:GetMemoryManager():GetParty()

        return party:GetMemberMP(0), party:GetMemberTP(0)
    end)

    if ok then return mp, tp end
    return 9999, 3000
end

-- Drawing -----------------------------------------------------------------------------------------------------

local C = ffxi.C

-- Where the eight slots of the crossbar are, in slots, from the left and from the top.
M.CROSS = { { 1, 0 }, { 2, 0.75 }, { 1, 1.5 }, { 0, 0.75 }, { 4.4, 0 }, { 5.4, 0.75 }, { 4.4, 1.5 }, { 3.4, 0.75 } }
M.CROSS_W, M.CROSS_H = 6.4, 2.5

local function u32(color, alpha)
    return imgui.GetColorU32({ color[1], color[2], color[3], (color[4] or 1) * (alpha or 1) })
end

local function width_of(words)
    local w = imgui.CalcTextSize(words)

    return type(w) == 'number' and w or 0
end

local ARROWS = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
local FACES = { [5] = 'triangle', [6] = 'circle', [7] = 'cross', [8] = 'square' }

-- The button of a slot of the crossbar, small.
function M.Button(draw, slot, x, y, size)
    if FACES[slot] then return buttons.Glyph(draw, FACES[slot], x, y, size) end

    local way, cx, cy, r = ARROWS[slot], x + size / 2, y + size / 2, size * 0.32

    draw:AddRectFilled({ x, y }, { x + size, y + size }, u32({ 0.16, 0.15, 0.27, 1 }), 3)
    draw:AddTriangleFilled(
        { cx + way[1] * r, cy + way[2] * r },
        { cx - way[1] * r - way[2] * r, cy - way[2] * r + way[1] * r },
        { cx - way[1] * r + way[2] * r, cy - way[2] * r - way[1] * r }, u32(C.white)
    )
end

-- One slot: `one` is { kind, id, name } or nil. alpha 1 is lit.
function M.Slot(draw, x, y, size, one, alpha, chosen)
    draw:AddRectFilled({ x, y }, { x + size, y + size }, u32(C.inner, 0.85 * alpha), 4)
    if one then
        local icon = one.id and icons.Get(one.kind, one.id)

        if icon then
            draw:AddImage(icon.id, { x + 2, y + 2 }, { x + size - 2, y + size - 2 }, { 0, 0 }, { 1, 1 }, imgui.GetColorU32({ 1, 1, 1, alpha }))
        else
            local words = icons.Short(one.label or one.name)

            draw:AddText({ x + (size - width_of(words)) / 2, y + (size - imgui.GetTextLineHeight()) / 2 }, u32(C.white, alpha), words)
        end
    end
    draw:AddRect({ x, y }, { x + size, y + size }, u32(chosen and C.cursor or C.line, alpha), 4, 0, chosen and 3 or 1)
end

local function playing(draw, x, y, size, place, slot, alpha, mp, tp)
    local one = M.At(place, slot)

    M.Slot(draw, x, y, size, one, alpha, false)
    if one == nil then return end

    local left = wait_of(one)
    local short = (one.mp or 0) > mp or (one.kind == 'ws' and tp < 1000)

    if left > 0 or short then draw:AddRectFilled({ x, y }, { x + size, y + size }, u32({ 0, 0, 0, 0.58 }), 4) end
    if left > 0 then
        local words = left >= 60 and ('%dm'):format(math.ceil(left / 60)) or ('%d'):format(math.ceil(left))

        draw:AddText({ x + (size - width_of(words)) / 2, y + (size - imgui.GetTextLineHeight()) / 2 }, u32(C.white), words)
    end
    if pressed == place .. slot and os.clock() - pressed_at < 0.2 then
        draw:AddRect({ x, y }, { x + size, y + size }, u32(C.cursor), 4, 0, 3)
    end
end

local function cross(draw, x, y, size, place, alpha, name, mp, tp)
    for slot, at in ipairs(M.CROSS) do
        local sx, sy = x + at[1] * size, y + at[2] * size

        playing(draw, sx, sy, size - 3, place, slot, alpha, mp, tp)
        M.Button(draw, slot, sx + size * 0.62, sy + size * 0.62, size * 0.34)
    end
    draw:AddText({ x + (M.CROSS_W * size - width_of(name)) / 2, y + size * 1.1 }, u32(C.gold, alpha), name)
end

local function in_scene()
    local ok, status = pcall(function()
        local game = AshitaCore:GetMemoryManager()

        return game:GetEntity():GetStatus(game:GetParty():GetMemberTargetIndex(0))
    end)

    return not ok or status == 4
end

-- `held`: the place of the triggers that are held, or nil. `open`: the book is open, so everything shows.
function M.Draw(held, open)
    if me == nil or in_scene() then return end

    local screen = imgui.GetIO().DisplaySize
    local unit = (screen.y or 1080) / 1080 * M.settings.size
    local size = 38 * unit
    local mp, tp = mp_and_tp()
    local draw = imgui.GetBackgroundDrawList()
    local bottom = screen.y - (24 + M.settings.up) * screen.y / 1080
    local wide = M.CROSS_W * size

    if open or held or M.HasPad() then
        local y = bottom - M.CROSS_H * size

        if held == 'L2R2' then
            cross(draw, (screen.x - wide) / 2, y, size, 'L2R2', 1, 'L2+R2', mp, tp)
        else
            cross(draw, screen.x / 2 - wide - size * 0.5, y, size, 'L2', held == 'L2' and 1 or 0.65, 'L2', mp, tp)
            cross(draw, screen.x / 2 + size * 0.5, y, size, 'R2', held == 'R2' and 1 or 0.65, 'R2', mp, tp)
        end
        bottom = y - size * 0.3
    end

    if not M.settings.keys then return end
    for _, place in ipairs({ 'Alt', 'Ctrl' }) do
        if open or any(place) then
            local x, y = (screen.x - 10 * size) / 2, bottom - size

            draw:AddText({ x - width_of(place) - 8 * unit, y + (size - imgui.GetTextLineHeight()) / 2 }, u32(C.gold), place)
            for slot = 1, 10 do
                playing(draw, x + (slot - 1) * size, y, size - 3, place, slot, 0.9, mp, tp)
                draw:AddText({ x + (slot - 1) * size + 3, y + 1 }, u32(C.dim), tostring(slot % 10))
            end
            bottom = y - size * 0.15
        end
    end
end

-- The keyboard ------------------------------------------------------------------------------------------------

pcall(function() ffi.cdef('short __stdcall GetAsyncKeyState(int vKey);') end)

local function down(vk)
    local ok, state = pcall(function() return ffi.C.GetAsyncKeyState(vk) end)

    return ok and bit.band(state, 0x8000) ~= 0
end

-- The place and the slot of a key, or nil; and whether it was let go.
function M.OfKey(e)
    local vk = tonumber(e.wparam) or 0

    if vk < 0x30 or vk > 0x39 then return nil end

    local ctrl, alt = down(0x11), down(0x12)

    if ctrl == alt then return nil end
    return ctrl and 'Ctrl' or 'Alt', vk == 0x30 and 10 or vk - 0x30, math.floor((tonumber(e.lparam) or 0) / 2 ^ 31) % 2 == 1,
        math.floor((tonumber(e.lparam) or 0) / 2 ^ 30) % 2 == 1
end

return M
