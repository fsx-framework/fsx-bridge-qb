-- SPDX-License-Identifier: Apache-2.0
-- Runs inside a script on the player's side. PlayerData is fetched once
-- after each change, however often the script asks.

local real = exports['qb-core']
local data, core

local function playerData(cb)
    if not data then data = real:GetPlayerData() or {} end
    -- a copy of the first level: scripts put values of their own in it
    local out = {}
    for k, v in pairs(data) do out[k] = v end
    if not cb then return out end
    cb(out)
end

--- Make `t.PlayerData` what it is now, whenever it is read.
local function live(t)
    t.PlayerData = nil
    return setmetatable(t, { __index = function(_, key) return key == 'PlayerData' and playerData() or nil end })
end

local function object(filters)
    if type(filters) == 'table' then
        local part = real:GetCoreObject(filters)
        return part.PlayerData and live(part) or part
    end
    if core then return core end
    core = real:GetCoreObject()
    core.Functions.GetPlayerData = playerData
    for name, fn in pairs(load(LoadResourceFile(real:name(), 'qb/helpers.lua'), '@qb/helpers.lua')()) do core.Shared[name] = fn end
    return live(core)
end

AddEventHandler(real:name() .. ':stale', function() data = nil end)

AddEventHandler('QBCore:Client:UpdateObject', function()
    if not core then return end
    for key, value in pairs(real:GetCoreObject({ 'Shared' }).Shared) do
        if type(value) == 'table' and not (getmetatable(value) or {}).__call then core.Shared[key] = value end
    end
end)

for _, name in ipairs({ 'qb-core', 'qbx_core' }) do
    if GetResourceState(name) == 'started' then
        local whole = exports[name]
        rawset(exports, name, setmetatable({
            GetCoreObject = function(_, filters) return object(filters) end,
            GetPlayerData = function(_, cb) return playerData(cb) end,
        }, { __index = function(_, fn)
            return function(_, ...) return whole[fn](whole, ...) end
        end }))
    end
end
