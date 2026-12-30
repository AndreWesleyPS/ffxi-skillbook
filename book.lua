--[[
Skill Book: what the character can do, from the memory and the resources of the game.

A skill: { kind = 'ma' 'ja' 'ws' 'pet', id, name, group, level, sub, mp, cast, recast, element, targets, about, ready }
`ready` false: not learned, or the level is not there yet (magic only, with the option on).
]]

local sprint = require('sprint')

local M = {}

M.PAGES = {
    { id = 'ma', name = 'Magic', none = 'No magic for this job.' },
    { id = 'ja', name = 'Abilities', none = 'No job abilities yet.' },
    { id = 'ws', name = 'Weapon Skills', none = 'No weapon skills with this weapon.' },
    { id = 'pet', name = 'Pet', none = 'Pet commands are here while your pet is out.' },
}

M.ALL = 'All'

local SCHOOLS = { 'White Magic', 'Black Magic', 'Summoning', 'Ninjutsu', 'Songs', 'Blue Magic', 'Geomancy', 'Trust' }
local TRUST = 8
local KINDS = {
    [8] = 'Rolls', [9] = 'Quick Draw', [11] = 'Sambas', [12] = 'Waltzes', [13] = 'Steps', [14] = 'Flourishes', [15] = 'Stratagems',
    [16] = 'Jigs', [17] = 'Flourishes', [19] = 'Flourishes', [21] = 'Runes', [22] = 'Wards', [23] = 'Effusions',
}
local PETS = { [2] = 'Commands', [6] = 'Blood Pact: Rage', [10] = 'Blood Pact: Ward', [18] = 'Ready' }
local WEAPONS = {
    [0] = 'Hand-to-Hand', 'Dagger', 'Sword', 'Great Sword', 'Axe', 'Great Axe', 'Scythe', 'Polearm', 'Katana', 'Great Katana', 'Club',
    'Staff', 'Archery', 'Marksmanship',
}
-- The titles of the menus of the game, that are not skills.
local TITLES = {
    [567] = true, [603] = true, [609] = true, [636] = true, [684] = true, [694] = true, [695] = true, [710] = true, [711] = true,
    [712] = true, [725] = true, [735] = true, [763] = true, [775] = true, [869] = true, [891] = true, [892] = true,
}
local ELEMENTS = { [0] = 'Fire', 'Ice', 'Wind', 'Earth', 'Lightning', 'Water', 'Light', 'Dark' }
local SIGNS = { 'Fire', 'Ice', 'Wind', 'Earth', 'Lightning', 'Water', 'Light', 'Dark' } -- the bytes EF 1F to EF 26

local function clean(words)
    if type(words) ~= 'string' then return '' end
    words = words:gsub('\239([\31-\38])', function(c) return SIGNS[c:byte() - 30] .. ' ' end)
    return (words:gsub('[%c\128-\255]+', ' '):gsub('%s+', ' '):gsub('^%s', ''):gsub('%s$', ''))
end

local function first(list)
    local ok, words = pcall(function() return list[1] end)

    return ok and clean(words) or ''
end

local function field(thing, name)
    local ok, value = pcall(function() return thing[name] end)

    return ok and value or nil
end

local function job_points(player, job)
    local ok, spent = pcall(function() return player:GetJobPointsSpent(job) end)

    return ok and spent or 0
end

-- The level a spell asks, whether it is the support job's, and whether it can be cast now.
local function level_of(spell, player, me)
    local levels, mask = field(spell, 'LevelRequired'), field(spell, 'JobPointMask') or 0

    if levels == nil then return 0, false, true end

    local function asks(job)
        local level = job > 0 and levels[job + 1] or nil

        return level and level > 0 and level < 2000 and level or nil
    end
    local function gated(job) return bit.band(bit.rshift(mask, job), 1) == 1 end

    local main = asks(me.main)
    local sub = me.sub > 0 and not gated(me.sub) and asks(me.sub) or nil

    if main and gated(me.main) then
        if me.main_level >= 99 and job_points(player, me.main) >= main then return 99, false, true end
        return nil
    end
    if main and main >= 255 then main = nil end
    if sub and sub >= 255 then sub = nil end
    if main and me.main_level >= main then return main, false, true end
    if sub and me.sub_level >= sub then return sub, true, true end
    if main then return main, false, false end
end

local function by_level(a, b)
    if a.level ~= b.level then return a.level < b.level end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
end

local function by_name(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
end

local function magic(player, res, me, everything)
    local out, seen = {}, {}

    for id = 1, 1024 do
        local known = player:HasSpell(id)

        if known or everything then
            local spell = res:GetSpellById(id)
            local name = spell and first(spell.Name) or ''

            if #name > 1 and name:find('%a') then
                local kind = field(spell, 'Type') or 0
                local level, sub, can

                if kind == TRUST then
                    if known then level, sub, can = 0, false, true end
                else
                    level, sub, can = level_of(spell, player, me)
                end

                local ready = known and can == true
                local before = level and seen[name]

                -- Some names are there twice, and one of them is never learned.
                if level and (ready or everything) and (before == nil or (ready and not before.ready)) then
                    local one = before or {}

                    if before == nil then out[#out + 1], seen[name] = one, one end
                    one.kind, one.id, one.name, one.group = 'ma', id, name, SCHOOLS[kind] or 'Other'
                    one.level, one.sub, one.ready, one.known = level, sub, ready, known
                    one.mp = field(spell, 'ManaCost') or 0
                    one.cast = (field(spell, 'CastTime') or 0) / 4
                    one.recast = (field(spell, 'RecastDelay') or 0) / 4
                    one.element = kind ~= TRUST and ELEMENTS[field(spell, 'Element') or -1] or nil
                    one.targets = field(spell, 'Targets') or 0
                    one.about = first(field(spell, 'Description'))
                    one.trust = kind == TRUST
                end
            end
        end
    end
    table.sort(out, by_level)
    return out
end

local function has_pet()
    local ok, yes = pcall(function()
        local me = GetEntity(AshitaCore:GetMemoryManager():GetParty():GetMemberTargetIndex(0))
        local pet = me and (me.PetTargetIndex or 0) ~= 0 and GetEntity(me.PetTargetIndex) or nil

        return pet ~= nil and #(pet.Name or '') > 0
    end)

    return ok and yes == true
end

local function abilities(player, res)
    local ja, ws, pet = {}, {}, {}
    local with_pet = has_pet()

    local function knows(id)
        if player:HasAbility(id) then return true end

        local ok, yes = pcall(function() return player:HasPetCommand(id) end)

        return ok and yes == true
    end

    local function add(list, kind, ability, group)
        list[#list + 1] = {
            kind = kind, id = ability.Id, name = first(ability.Name), group = group, level = 0, ready = true, known = true,
            mp = kind ~= 'ws' and field(ability, 'ManaCost') or 0, targets = field(ability, 'Targets') or 0,
            tp = kind ~= 'ws' and field(ability, 'TPCost') or 0, timer = field(ability, 'RecastTimerId'),
            about = first(field(ability, 'Description')),
        }
    end

    for id = 1, 0x1FF do
        if player:HasAbility(id) then
            local ability = res:GetAbilityById(id)

            if ability and field(ability, 'Type') == 3 and #first(ability.Name) > 1 then
                add(ws, 'ws', ability, WEAPONS[math.floor(id / 16)] or 'Other')
            end
        end
    end
    for id = 0x200, 0x600 do
        if not TITLES[id] and knows(id) then
            local ability = res:GetAbilityById(id)
            local kind = ability and field(ability, 'Type') or 0

            if ability and #first(ability.Name) > 1 and kind ~= 3 and kind ~= 4 and kind ~= 20 then
                if not PETS[kind] then add(ja, 'ja', ability, KINDS[kind] or 'Job Abilities')
                elseif with_pet then add(pet, 'pet', ability, PETS[kind]) end
            end
        end
    end
    local own = {} -- a copy: the window writes the target on it
    for key, value in pairs(sprint.SKILL) do own[key] = value end
    ja[#ja + 1] = own
    table.sort(ja, by_name)
    table.sort(ws, function(a, b) return a.id < b.id end)
    table.sort(pet, by_name)
    return ja, ws, pet
end

-- Who is playing: { main, main_level, sub, sub_level }, or nil out of the game.
function M.Me()
    local ok, me = pcall(function()
        local player = AshitaCore:GetMemoryManager():GetPlayer()

        if player:GetLoginStatus() ~= 2 then return nil end
        return {
            main = player:GetMainJob() or 0, main_level = player:GetMainJobLevel() or 0,
            sub = player:GetSubJob() or 0, sub_level = player:GetSubJobLevel() or 0,
        }
    end)

    if ok and me and me.main > 0 then return me end
end

-- { ma = {}, ja = {}, ws = {}, pet = {} }
function M.Read(everything)
    local me = M.Me()

    if me == nil then return { ma = {}, ja = {}, ws = {}, pet = {} } end

    local player, res = AshitaCore:GetMemoryManager():GetPlayer(), AshitaCore:GetResourceManager()
    local out = { ma = magic(player, res, me, everything) }

    out.ja, out.ws, out.pet = abilities(player, res)
    return out
end

-- The groups of a page, in the order they first show, after All. Trusts are only in their own.
function M.Groups(list)
    local out, seen = { M.ALL }, {}

    for _, one in ipairs(list) do
        if not seen[one.group] then
            seen[one.group] = true
            out[#out + 1] = one.group
        end
    end
    if #out == 2 then return { M.ALL } end
    return out
end

function M.Filter(list, group)
    local out = {}
    local only_trusts = true

    for _, one in ipairs(list) do only_trusts = only_trusts and one.trust == true end
    for _, one in ipairs(list) do
        if one.group == group or (group == M.ALL and (not one.trust or only_trusts)) then out[#out + 1] = one end
    end
    return out
end

-- Targets -----------------------------------------------------------------------------------------------

M.TARGETS = {
    t = 'Current target', me = 'Myself', stpc = 'Choose a player', stnpc = 'Choose an enemy', stpt = 'Choose in the party',
    bt = 'Battle target', lastst = 'Last one chosen',
}

local SELF, OTHERS, ENEMY = 0x01, 0x02 + 0x04 + 0x08 + 0x80, 0x20

-- The targets that make sense for a skill; the first one is the usual.
function M.TargetsOf(skill)
    local flags = skill.targets or 0
    local enemy = bit.band(flags, ENEMY) ~= 0
    local others = bit.band(flags, OTHERS) ~= 0
    local me = bit.band(flags, SELF) ~= 0

    if skill.kind == 'ws' then return { 't', 'stnpc', 'bt' } end
    if skill.trust then return { 'me' } end
    if enemy and not others then return me and { 't', 'me', 'stnpc', 'bt' } or { 't', 'stnpc', 'bt' } end
    if others then
        local out = { 'stpc', 'stpt', 't', 'lastst' }

        if me then table.insert(out, 2, 'me') end
        if enemy then table.insert(out, 'stnpc') end
        return out
    end
    if me then return { 'me' } end
    return { 't', 'me' }
end

return M
