--[[
Skill Book: Sprint. The server does it (!sprint); here are the command /sprint, for the hotbar and the macros, and the
count of its recast, that starts when the Sprint icon shows.
]]

local M = {}

M.RECAST, M.EFFECT = 60, 161
M.SKILL = {
    kind = 'cmd', id = 554, name = 'Sprint', group = 'General', level = 0, ready = true, known = true, mp = 0, targets = 1,
    recast = M.RECAST, about = 'Increases movement speed by 30%. Lasts 20 s, or 10 s if used in battle.',
}

local ready_at, had = 0, false

function M.Step()
    local ok, has = pcall(function()
        for _, buff in pairs(AshitaCore:GetMemoryManager():GetPlayer():GetBuffs()) do
            if buff == M.EFFECT then return true end
        end
        return false
    end)

    has = ok and has == true
    -- The icons blink when the zone changes: a new one only counts once the recast is over.
    if has and not had and os.clock() >= ready_at - 1 then ready_at = os.clock() + M.RECAST end
    had = has
end

function M.Left()
    return math.max(0, ready_at - os.clock())
end

-- True when the command was /sprint.
function M.OnCommand(e)
    local args = e.command:args()

    if #args == 0 or args[1]:lower() ~= '/sprint' then return false end
    e.blocked = true
    AshitaCore:GetChatManager():QueueCommand(1, '/say !sprint')
    return true
end

return M
