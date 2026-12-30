--[[
Skill Book: the icons, read from the files of XIUI (assets\hotbar) when they are there. Without one, the first letters
of the name are drawn.
]]

local ffi = require('ffi')
local ok_d3d, d3d = pcall(require, 'd3d8')

local M = {}

local PER_FRAME = 6
local cache, left = {}, PER_FRAME

function M.Frame()
    left = PER_FRAME
end

local function file_of(kind, id)
    if id == nil then return nil end
    if kind == 'ma' then return ('spells\\%05d.png'):format(id) end
    if kind == 'ws' then return id < 224 and ('weapons\\%02d.png'):format(math.floor(id / 16)) or nil end
    return ('abilities\\%05d.png'):format(id)
end

local function load(path)
    if not ok_d3d or not ashita.fs.exists(path) then return false end

    local pointer = ffi.new('IDirect3DTexture8*[1]')

    if ffi.C.D3DXCreateTextureFromFileA(d3d.get_device(), path, pointer) ~= ffi.C.S_OK then return false end

    local owned = d3d.gc_safe_release(ffi.cast('IDirect3DTexture8*', pointer[0]))

    return { owned = owned, id = tonumber(ffi.cast('uint32_t', owned)) }
end

function M.Get(kind, id)
    local file = file_of(kind, id)

    if file == nil then return nil end
    if cache[file] == nil then
        if left <= 0 then return nil end
        left = left - 1

        local ok, found = pcall(load, AshitaCore:GetInstallPath() .. 'addons\\xiui\\assets\\hotbar\\' .. file)

        cache[file] = ok and found or false
    end
    return cache[file] or nil
end

function M.Short(name)
    local base, number = tostring(name):match('^(%a%a).*%s([IVX]+)$') -- Cure II: CuII
    local letters = {}

    if base then return base .. number end
    for word in tostring(name):gmatch('[%w]+') do letters[#letters + 1] = word:sub(1, 1) end
    if #letters == 1 then return tostring(name):sub(1, 3) end
    return table.concat(letters):sub(1, 4):upper()
end

return M
