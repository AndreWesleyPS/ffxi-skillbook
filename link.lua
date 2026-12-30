--[[
Skill Book: who has the hotbar.

  XIUI   its hotbar is on: the pins go to it, by the bridge in xiui\modules\skillbook.lua (the messages are there)
  own    no hotbar is on, or the option says so: ownbar.lua
  other  a hotbar this book cannot pin on: tCrossBar, tHotBar, or a XIUI without the bridge
]]

local own = require('ownbar')

local M = {}

local TO, FROM = 'skillbook_to_xiui|', 'skillbook_from_xiui|'
local OTHERS = { 'tcrossbar', 'thotbar', 'xivhotbar', 'xivcrossbar' }

M.settings = nil -- from skillbook.lua
M.on_done = function() end -- (what, place, slot, name, old)

local heard = -100 -- when XIUI last answered
local on, mode, places = false, '', {}
local started = os.clock()
local slots = {} -- [place] = { [slot] = { kind, name, label } }
local loaded, looked = {}, -100
local hello_at, was_open = -100, false

local function escape(value)
    return (tostring(value == nil and '' or value):gsub('[%%|~]', function(c) return ('%%%02X'):format(c:byte()) end))
end

local function unescape(value)
    return (value:gsub('%%(%x%x)', function(hex) return string.char(tonumber(hex, 16)) end))
end

local function send(...)
    local fields = { ... }

    for i = 1, #fields do fields[i] = escape(fields[i]) end
    AshitaCore:GetPluginManager():RaiseEvent(TO .. table.concat(fields, '|'), '1', 1)
end

local function is_loaded(name)
    local ok, yes = pcall(function() return AddonManager:IsLoaded(name) end)

    return ok and yes == true
end

local function look_at_addons(now)
    if now - looked < 1 then return end
    looked, loaded = now, {}
    if is_loaded('xiui') then loaded.xiui = true end
    for _, name in ipairs(OTHERS) do
        if is_loaded(name) then loaded.other = name end
    end
end

local function answers()
    return os.clock() - heard < 3
end

-- 'xiui', 'own', 'other' or 'wait' (the first seconds, while the add-ons are still opening).
function M.Who()
    local choice = M.settings.own_bar

    if choice == 'on' then return 'own' end
    if answers() and on then return 'xiui' end
    if loaded.other then return 'other', loaded.other end
    if loaded.xiui and not answers() then
        if os.clock() - started < 8 then return 'wait' end
        return 'other', 'xiui'
    end
    if choice == 'off' then return 'off' end
    if os.clock() - started < 5 then return 'wait' end
    return 'own'
end

function M.Restart()
    started = os.clock()
end

-- { { id =, count = }, ... }
function M.Places()
    local who = M.Who()

    if who == 'xiui' then return places end
    if who == 'own' then return own.PLACES end
    return {}
end

function M.HasKeys()
    return M.Who() ~= 'xiui' or mode ~= 'crossbar'
end

function M.Slots(place)
    if M.Who() == 'own' then return own.Slots(place) end
    return slots[place] or {}
end

function M.Look(place)
    if M.Who() == 'xiui' then send('look', place) end
end

function M.Pin(place, slot, skill)
    local who = M.Who()

    if who == 'xiui' then send('pin', place, slot, skill.kind, skill.name, skill.target, skill.id)
    elseif who == 'own' then M.on_done('pin', place, slot, skill.name, own.Set(place, slot, skill)) end
end

function M.Clear(place, slot)
    local who = M.Who()

    if who == 'xiui' then send('clear', place, slot)
    elseif who == 'own' then M.on_done('clear', place, slot, '', own.Set(place, slot, nil)) end
end

function M.Undo()
    local who = M.Who()

    if who == 'xiui' then send('undo')
    elseif who == 'own' then
        local place, slot, name = own.Undo()

        M.on_done(place and 'undo' or 'nothing', place, slot, name, '')
    end
end

local armed = nil

-- What a press on the hotbar pins while the book is open.
function M.Arm(skill)
    local id = skill and table.concat({ skill.kind, skill.name, skill.target, skill.id }, '|') or ''

    if id == armed then return end
    armed = id
    if skill then send('arm', skill.kind, skill.name, skill.target, skill.id) else send('arm', '', '', '', '') end
end

function M.Step(open)
    local now = os.clock()

    look_at_addons(now)
    if open ~= was_open or now - hello_at > 0.5 then
        hello_at, was_open = now, open
        send('hello', open and '1' or '0')
        if not open then armed = nil end
    end
end

function M.OnEvent(e)
    local name = tostring(e.name)

    if name:sub(1, #FROM) ~= FROM then return end

    local raw = {}

    for one in (name:sub(#FROM + 1) .. '|'):gmatch('(.-)|') do raw[#raw + 1] = one end

    local what = raw[1]

    if what == 'here' then
        heard, on, mode = os.clock(), raw[2] == '1', raw[3] or ''
        places = {}
        for id, count in unescape(raw[4] or ''):gmatch('([%w]+):(%d+)') do
            places[#places + 1] = { id = id, count = tonumber(count) }
        end
    elseif what == 'slots' then
        local found = {}

        for i = 3, #raw do
            local slot, kind, action, label = raw[i]:match('^(%d+)~(.-)~(.-)~(.*)$')

            if slot then found[tonumber(slot)] = { kind = unescape(kind), name = unescape(action), label = unescape(label) } end
        end
        slots[unescape(raw[2] or '')] = found
    elseif what == 'done' then
        M.on_done(raw[2], unescape(raw[3] or ''), tonumber(raw[4]), unescape(raw[5] or ''), unescape(raw[6] or ''))
    end
end

return M
