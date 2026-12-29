-- SPDX-License-Identifier: Apache-2.0
-- PlayerData on the player's side, as the server sends it, and QB's local
-- events about it.

function Ox.money(moneyType) return (QBCore.PlayerData.money or {})[moneyType] end

QBCore = { Functions = {}, PlayerData = {}, Shared = Shared, Config = {}, ClientCallbacks = {}, ServerCallbacks = {} }
QBCore.Config = Tables.config()
Shared.MaleNoGloves, Shared.FemaleNoGloves = Config.BareArms.male, Config.BareArms.female

--- Print a value for the author of a script, in the console of the player.
function QBCore.Debug(resource, value)
    if value == nil then resource, value = Bridge.caller(), resource end
    print(('[%s] %s'):format(tostring(resource), type(value) == 'table' and json.encode(value, { indent = true }) or tostring(value)))
end

--- The items as scripts know them, from the short list of the server.
local function items()
    local out = {}
    for _, row in ipairs(Bag.rows) do
        local slot, name = row[1], row[2]
        local item = {}
        for k, v in pairs(Shared.Items[name] or { name = name, label = name, weight = 0, type = 'item' }) do item[k] = v end
        item.slot, item.amount, item.info = slot, row[3], row[4] or {}
        out[slot] = Tables.view(item)
    end
    return out
end

local function said(what, ...)
    TriggerEvent(what, ...)
end

local function loggedIn(on)
    LocalPlayer.state:set('isLoggedIn', on, false)
end

--- Tell scripts that hold a copy (link/client.lua) that theirs is old.
local function stale()
    said(Bridge.NAME .. ':stale')
end

--- The message of the server with PlayerData as scripts know it. Returns
--- it, the names of the parts in it, and the rows of the bag before.
local function read(before, parts, whole)
    local data, names, bagBefore = {}, {}, nil
    if not whole then
        for k, v in pairs(before) do data[k] = v end
    end
    for k, v in pairs(parts) do
        if k == 'bag' then
            bagBefore = Bag.set(v)
            data.items, names.items = items(), true
        elseif k == 'meta' then
            data.metadata, names.metadata = Bridge.apply(before.metadata, v), true
        elseif k == 'who' then
            for field, value in pairs(v) do data[field], names[field] = value, true end
        else
            data[k], names[k] = v, true
        end
    end
    return data, names, bagBefore
end

--- Say what is different, as QB does. SetDuty comes last: scripts that
--- know the new job by then do not count the player again.
local function tell(before, data, names)
    local job, gang, old = data.job, data.gang, before.metadata or {}
    local duty = names.job and before.job and job.onduty ~= before.job.onduty
    if names.job and not Util.same(job, before.job) then said('QBCore:Client:OnJobUpdate', job) end
    if names.gang and not Util.same(gang, before.gang) then said('QBCore:Client:OnGangUpdate', gang) end
    local now = names.metadata and data.metadata
    if now and (now.hunger ~= old.hunger or now.thirst ~= old.thirst) then said('hud:client:UpdateNeeds', now.hunger, now.thirst) end
    for key in pairs(names) do said('QBCore:Client:OnPlayerUpdated', key, data[key]) end
    if duty then said('QBCore:Client:SetDuty', job.onduty) end
end

local playing -- the citizen ID of the character in the game

--- The character plays: not before the player has chosen where to spawn,
--- because scripts put prisoners and patients back in their place now.
local function arrived(citizenid)
    while LocalPlayer.state['fsx:choosing'] do
        Wait(100)
        if playing ~= citizenid then return end
    end
    loggedIn(true)
    said('QBCore:Client:OnPlayerLoaded')
    TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
end

Bridge.listen(':data', function(parts, whole)
    local before = QBCore.PlayerData
    local data, names, bagBefore = read(before, parts, whole)
    QBCore.PlayerData = data
    stale()
    said('QBCore:Player:SetPlayerData', data)
    if bagBefore then Bag.tell(bagBefore) end
    if not whole then return tell(before, data, names) end
    said('QBCore:Client:OnJobUpdate', data.job)
    said('QBCore:Client:OnGangUpdate', data.gang)
    said('QBCore:Client:OnPlayerUpdated', 'all', data)
    if playing == data.citizenid then return end
    playing = data.citizenid
    arrived(playing)
end)

--- PlayerData stays until the next character comes, as in QB: scripts look
--- at it while they clean up.
Bridge.listen(':closed', function()
    playing = nil
    Bag.set(nil)
    loggedIn(false)
    said('QBCore:Client:OnPlayerUnload')
end)

RegisterNetEvent(Bridge.NAME .. ':money', function(moneyType, amount, op, reason)
    said('QBCore:Client:OnMoneyChange', moneyType, amount, op, reason)
    said('hud:client:OnMoneyChange', moneyType, amount, op == 'remove')
end)

RegisterNetEvent(Bridge.NAME .. ':run', function(line)
    ExecuteCommand(line)
end)

function Catalog.changed()
    Tables.refresh()
    if QBCore.PlayerData.items then QBCore.PlayerData.items = items() end
    -- after the start: scripts then ask for the object again
    SetTimeout(0, function()
        stale()
        said('QBCore:Client:UpdateObject')
    end)
end
