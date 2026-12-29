-- SPDX-License-Identifier: Apache-2.0
-- Runs inside a script on the server. GetCoreObject and GetPlayer then
-- fetch only what changed: the functions of a player are kept here, and
-- the items come again only after the bag changed.

local real = exports['qb-core']
local seen = {} -- server ID -> { character, bag, items, functions }
local from = setmetatable({}, { __mode = 'k' }) -- items of an object -> { the bag's mark, when }
local names, core

local function part(file) return load(LoadResourceFile(real:name(), file), '@' .. file)()(real:name()) end
local Turns = part('lib/turns.lua')

local function functions(source, character)
    names = names or real:names()
    local out = {}
    for _, name in ipairs(names) do
        out[name] = function(...) return Turns.call(real.act, real, source, character, name, ...) end
    end
    -- the bridge has to know which bag these items were
    local function had(items) return table.unpack(from[items] or {}) end
    function out.SetInventory(items, quiet) return Turns.call(real.act, real, source, character, 'SetInventory', items, quiet or false, had(items)) end
    function out.SetPlayerData(key, value) return Turns.call(real.act, real, source, character, 'SetPlayerData', key, value, had(value)) end
    return out
end

local function copy(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

--- The Player object, or nil. Its functions are found on it and in
--- Functions. Each object has items of its own, which a script may change.
local function player(id, listed)
    local source = tonumber(id)
    if not source then return real:GetPlayer(id) end
    local mine = seen[source]
    local data, character, bag, added = real:view(source, mine and mine.character, mine and mine.bag, not listed)
    if not data then
        seen[source] = nil
        return nil
    end
    if not mine or mine.character ~= character then
        mine = { character = character, functions = functions(source, character), added = 0 }
        mine.find = { __index = mine.functions }
        seen[source] = mine
    end
    if mine.added ~= added then
        local methods
        methods, mine.fields = real:more(source)
        for name, fn in pairs(methods) do mine.functions[name] = fn end
        mine.added = added
    end
    if data.items then mine.items, mine.bag = data.items, bag end
    data.items = copy(mine.items)
    from[data.items] = { bag, GetGameTimer() }
    local out = { PlayerData = data, Functions = mine.functions, Offline = false }
    for name, value in pairs(mine.fields or {}) do out[name] = value end
    return setmetatable(out, mine.find)
end

local function everyone()
    local out = {}
    for _, source in ipairs(real:GetPlayers()) do out[source] = player(source, true) end
    return out
end

--- QBCore.Players, made when a script reads it.
local players = { __index = function(t, key)
    if key ~= 'Players' then return nil end
    local now = GetGameTimer()
    local memo = getmetatable(t)
    if memo.at ~= now then memo.list, memo.at = everyone(), now end
    return memo.list
end }

local function object(filters)
    if filters ~= nil then return real:GetCoreObject(filters) end
    if core then return core end
    core = real:GetCoreObject()
    core.Players = nil
    setmetatable(core, players)
    core.Functions.GetPlayer, core.Functions.GetQBPlayers = function(id) return player(id) end, everyone
    -- a player's game starts these
    for _, name in ipairs({ 'CreateCallback', 'CreateUseableItem' }) do
        local make = core.Functions[name]
        core.Functions[name] = function(what, fn, ...) return make(what, type(fn) == 'function' and Turns.wrap(fn) or fn, ...) end
    end
    for name, fn in pairs(load(LoadResourceFile(real:name(), 'qb/helpers.lua'), '@qb/helpers.lua')()) do core.Shared[name] = fn end
    return core
end

AddEventHandler('QBCore:Server:UpdateObject', function()
    if not core then return end
    -- scripts keep the object, so its tables are filled again in place
    local now = real:GetCoreObject()
    for name, fn in pairs(now.Functions) do
        if core.Functions[name] == nil then core.Functions[name] = fn end
    end
    for key, value in pairs(now) do
        if key ~= 'Players' and core[key] == nil then core[key] = value end
    end
    for key, value in pairs(now.Shared) do
        if type(value) == 'table' and not (getmetatable(value) or {}).__call then core.Shared[key] = value end
    end
end)

AddEventHandler('playerDropped', function() seen[source] = nil end)

for _, file in ipairs({ 'lib/watch.lua', 'lib/source.lua' }) do part(file) end
for _, name in ipairs({ 'qb-inventory', 'ps-inventory', 'lj-inventory', 'ox_inventory', 'qb-banking', 'qb-management' }) do Turns.exports(name) end

for _, name in ipairs({ 'qb-core', 'qbx_core' }) do
    if GetResourceState(name) == 'started' then
        local whole = exports[name]
        rawset(exports, name, setmetatable({
            GetCoreObject = function(_, filters) return object(filters) end,
            GetPlayer = function(_, id) return player(id) end,
            GetQBPlayers = everyone,
        }, { __index = function(_, fn)
            return function(_, ...) return whole[fn](whole, ...) end
        end }))
    end
end
