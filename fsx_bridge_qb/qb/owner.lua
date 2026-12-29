-- SPDX-License-Identifier: Apache-2.0
-- The owner's own files of qb-core/shared, copied to setup/shared. They
-- hold what fsx.toml has no place for: pictures, descriptions, prices.

Owner = {}

local FILES = { 'items', 'jobs', 'gangs', 'vehicles', 'weapons', 'locations' }
local shared

--- What a file may use. It can read nothing of the bridge.
local function room(target)
    local env = {
        QBCore = { Shared = target }, QBShared = target, GetHashKey = GetHashKey, joaat = GetHashKey,
        vector2 = vector2, vector3 = vector3, vector4 = vector4, vec2 = vector2, vec3 = vector3, vec4 = vector4,
        pairs = pairs, ipairs = ipairs, next = next, type = type, tostring = tostring, tonumber = tonumber,
        select = select, print = function() end, table = table, string = string, math = math,
    }
    env.exports = setmetatable({}, { __call = function() end, __index = function() return function() end end })
    return env
end

--- QBCore.Shared as the owner's files make it. Tables of files that are not
--- there are nil.
function Owner.shared()
    if shared then return shared end
    shared = {}
    for _, name in ipairs(FILES) do
        local path = ('setup/shared/%s.lua'):format(name)
        local text = LoadResourceFile(Bridge.NAME, path)
        if text then
            local fn, problem = load(text, ('@%s/%s'):format(Bridge.NAME, path), 't', room(shared))
            local ok = fn ~= nil
            if fn then ok, problem = pcall(fn) end
            if not ok then Bridge.warn('owner|' .. name, ('%s cannot be read: %s'):format(path, tostring(problem))) end
        end
    end
    return shared
end

--- The entry of a script's name in one of the tables, or nil.
function Owner.entry(list, name)
    local all = Owner.shared()[list]
    local entry = type(all) == 'table' and all[name]
    return type(entry) == 'table' and entry or nil
end

--- What scripts added while the server runs: list -> name -> entry.
Owner.added = {}

function Owner.add(list, name, entry)
    local all = Owner.shared()
    if type(all[list]) ~= 'table' then all[list] = {} end
    all[list][name] = entry
    Owner.added[list] = Owner.added[list] or {}
    Owner.added[list][name] = entry
end
