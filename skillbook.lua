addon.name = 'skillbook'
addon.author = 'AndreWesleyPS'
addon.version = '1.0'
addon.desc = 'A book with the magic, abilities and weapon skills of the character, that pins them on the hotbar.'

--[[
Skill Book

  L1 + Create (Back), or /skillbook     the book (window.lua)
  /skillbook bar auto|on|off            its own hotbar: by itself when there is no other, always, or never

The pins go to the hotbar of XIUI, by the bridge in xiui\modules\skillbook.lua (link.lua), or to the hotbar of the book
(ownbar.lua) when no hotbar is on.
]]

require('common')
local ffi = require('ffi')
local settings = require('settings')
local link = require('link')
local ownbar = require('ownbar')
local icons = require('icons')
local sprint = require('sprint')
local window = require('window')

local DEFAULTS = T{
    own_bar = 'auto', -- 'auto', 'on', 'off'
    keys = true, -- the rows of Ctrl and Alt
    size = 1.0,
    up = 0, -- how far from the bottom of the screen
    everything = false, -- also the magic not learned yet
    targets = T{}, -- [kind:name] = the target chosen for a skill
    pins = T{}, -- [job][place][slot]
}

local config = nil

local function say(words)
    print('[Skill Book] ' .. words)
end

local function use(new)
    config = new
    link.settings, ownbar.settings, window.settings = new, new, new
end

use(settings.load(DEFAULTS))
ownbar.save = function() settings.save() end
window.save = ownbar.save
settings.register('settings', 'skillbook_settings', function(new)
    if new ~= nil then use(new) end
    ownbar.Refresh()
    window.Refresh()
end)
link.on_done = window.OnDone

-- The controller ------------------------------------------------------------------------------------------

local SLOTS = { [0] = 1, [3] = 2, [1] = 3, [2] = 4, [15] = 5, [13] = 6, [12] = 7, [14] = 8 }
local left, right = false, false
local shoulder = false -- L1 is held
local ours = {}

local function held()
    if left and right then return 'L2R2' end
    return left and 'L2' or right and 'R2' or nil
end

-- With L1 held, Create is of the book: the Journal hears that a window is open, and leaves it alone.
local told = {} -- [event] = { said, when }
local telling = false
local others_until = 0 -- a window of another add-on is open until then

-- `open` is what is said for yes: '1', or '1s' when only L1 is held, which the main menu does not take for a window.
local function raise(name, want, now, open)
    local data = want and (open or '1') or '0'
    local was = told[name] or { '0', 0 }

    if data == was[1] and (not want or now - was[2] < 0.4) then return end
    told[name], telling = { data, now }, true
    pcall(function() AshitaCore:GetPluginManager():RaiseEvent(name, data, #data) end)
    telling = false
end

local function tell(now)
    raise('xiui_menu_open', window.visible[1] or shoulder, now, window.visible[1] and '1' or '1s')
    raise('ffxi_journal_open', window.visible[1], now) -- XIUI goes under this window
end

local function toggle()
    if not window.visible[1] and os.clock() < others_until then return end
    window.Toggle()
end

ashita.events.register('xinput_state', 'skillbook_triggers', function(e)
    if e.state == nil then return end

    local pad = ffi.cast('uint8_t*', e.state)

    left, right = pad[6] > 30, pad[7] > 30

    -- The macros of the game do not open under the hotbar of the book.
    if (left or right) and link.Who() == 'own' and (window.visible[1] or ownbar.HasPad()) and e.state_modified ~= nil then
        local game = ffi.cast('uint8_t*', e.state_modified)

        game[6], game[7] = 0, 0
        game[4] = bit.band(game[4], 0xF0) -- the D-pad
        game[5] = bit.band(game[5], 0x0F) -- the four buttons
    end
end)

ashita.events.register('xinput_button', 'skillbook_button', function(e)
    local down = e.state == 1

    if e.button == 8 then
        shoulder = down
        tell(os.clock())
    end

    if not down and ours[e.button] then
        ours[e.button] = nil
        e.blocked = true
        return
    end

    if down and e.button == 5 and shoulder and not left and not right then
        ours[5] = true
        e.blocked = true
        toggle()
        return
    end

    local place, slot = held(), SLOTS[e.button]

    if place and slot and down and link.Who() == 'own' then
        local used = false

        if window.visible[1] then
            window.PinChosen(place, slot)
            used = true
        else
            used = ownbar.Use(place, slot)
        end
        if used then
            ours[e.button] = true
            e.blocked = true
            return
        end
    end

    if window.OnButton(e, left or right) then e.blocked = true end
end)

ashita.events.register('key', 'skillbook_key', function(e)
    if not config.keys or link.Who() ~= 'own' then return end

    local place, slot, up, again = ownbar.OfKey(e)

    if place == nil then return end
    if window.visible[1] then
        if not up and not again then window.PinChosen(place, slot) end
        e.blocked = true
    elseif ownbar.At(place, slot) then
        if not up and not again then ownbar.Use(place, slot) end
        e.blocked = true
    end
end)

-- Every frame -----------------------------------------------------------------------------------------------

local function guarded(what, run)
    local said = false

    return function(...)
        local ok, why = pcall(run, ...)

        if not ok and not said then
            said = true
            say(what .. ' stopped by an error: ' .. tostring(why))
        end
    end
end

local step = guarded('The link with the hotbar', link.Step)
local paint = guarded('The window', window.Draw)
local bar = guarded('The hotbar', ownbar.Draw)
local refreshed = -100

ashita.events.register('d3d_present', 'skillbook_present', function()
    local now = os.clock()

    icons.Frame()
    sprint.Step()
    if now - refreshed > 1 then
        refreshed = now
        ownbar.Refresh()
    end
    step(window.visible[1])
    if link.Who() == 'own' then bar(held(), window.visible[1]) end
    paint()
    tell(now)
end)

ashita.events.register('plugin_event', 'skillbook_event', function(e)
    link.OnEvent(e)
    if telling or (e.name ~= 'xiui_menu_open' and e.name ~= 'ffxi_journal_open') then return end

    -- One window at a time: the one that opened last stays.
    others_until = tostring(e.data):sub(1, 1) == '1' and os.clock() + 1 or 0
    if others_until > 0 and window.visible[1] then window.Close() end
end)

ashita.events.register('unload', 'skillbook_unload', function()
    window.visible[1], shoulder = false, false
    link.Step(false)
    tell(os.clock())
    settings.save()
end)

ashita.events.register('command', 'skillbook_command', function(e)
    if sprint.OnCommand(e) then return end

    local args = e.command:args()

    if #args == 0 or (args[1]:lower() ~= '/skillbook' and args[1]:lower() ~= '/skills') then return end
    e.blocked = true

    local what, value = (args[2] or ''):lower(), (args[3] or ''):lower()

    if what == '' then
        toggle()
    elseif what == 'bar' and (value == 'auto' or value == 'on' or value == 'off') then
        config.own_bar = value
        settings.save()
        say('Its own hotbar: ' .. value .. '.')
    else
        say('/skillbook   bar auto|on|off')
    end
end)
