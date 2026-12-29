-- SPDX-License-Identifier: Apache-2.0
-- exports['qb-core'] on the server, and the events of QB.

local F = QBCore.Functions

QBCore.Config = Tables.config()
Shared.MaleNoGloves, Shared.FemaleNoGloves = Config.BareArms.male, Config.BareArms.female

function Catalog.changed()
    Tables.refresh()
    -- after the start: scripts then ask for the object again
    SetTimeout(0, function() TriggerEvent('QBCore:Server:UpdateObject') end)
end

-- ------------------------------------------------------------ exports

local function coreObject(filters)
    Catalog.wait()
    QBCore.Players = F.GetQBPlayers()
    if type(filters) ~= 'table' then return QBCore end
    local out = {}
    for _, key in ipairs(filters) do out[key] = QBCore[key] end
    return out
end

local core = {
    GetCoreObject = coreObject,
    GetCoreVersion = function() return Config.CoreVersion end,
    GetShared = function(name, key)
        Catalog.wait()
        local t = name and Shared[name]
        if name == nil then return Shared end
        if key ~= nil and type(t) == 'table' and t[key] ~= nil then return t[key] end
        return t
    end,
    -- for link/server.lua
    name = function() return Bridge.NAME end, names = Data.functionNames, view = Data.view, act = Data.act, more = Data.more,
    GetSharedItems = function() Catalog.wait() return Shared.Items end,
    GetSharedJobs = function() Catalog.wait() return Shared.Jobs end,
    GetSharedGangs = function() Catalog.wait() return Shared.Gangs end,
    GetSharedVehicles = function() return Shared.Vehicles end,
    GetSharedWeapons = function() return Shared.Weapons end,
}
for name, fn in pairs(F) do core[name] = core[name] or fn end
Bridge.answer('qb-core', core)
exports('GetCoreObject', coreObject)
-- how scripts of the first versions got it
AddEventHandler('QBCore:GetObject', function(cb)
    if Util.isFunction(cb) then cb(coreObject()) end
end)

-- ------------------------------------------------------------ events of a player

--- What qb-smallresources writes down, if it is there.
local function log(what, title, colour, text)
    TriggerEvent('qb-log:server:CreateLog', what, title, colour, text)
end

local function named(st)
    local who = Data.part(st, 'who')
    return ('**%s** (citizenid: %s | id: %s)'):format(tostring(who.name), who.citizenid, st.source)
end

Players.on.loaded = function(st)
    if Mirror.ready then
        Offline.arrive(st)
        local ban = not Config.RealIdentifiers and Mirror.banned(Data.part(st, 'who').license)
        if ban then return DropPlayer(tostring(st.source), L('banned'):format(tostring(ban.reason))) end
        if not Players.isCurrent(st) then return end
    end
    Made.arrive(st)
    Data.birthmarks(st)
    Data.sendAll(st)
    Mirror.arrive(st)
    Registry.suggest(st)
    Near.arrive(st)
    Near.show(st, Data.part(st, 'metadata'))
    TriggerEvent('QBCore:Server:PlayerLoaded', PlayerObject(st))
    Data.sayAll(st)
    log('joinleave', 'Loaded', 'green', named(st) .. ' loaded')
end

--- Scripts can still ask for the player in these events.
Players.on.closing = function(st, reason)
    if reason == 'dropped' then
        log('joinleave', 'Dropped', 'red', named(st) .. ' left')
        TriggerEvent('QBCore:Server:PlayerDropped', st.source)
    end
    TriggerEvent('QBCore:Server:OnPlayerUnload', st.source)
    Mirror.leave(st)
end

Players.on.closed = function(st, reason)
    Near.count()
    if reason ~= 'dropped' then
        Near.show(st, {})
        TriggerClientEvent(Bridge.NAME .. ':closed', st.source)
    end
end

Players.on.changed = function(st, fields)
    if not st.sent then return end -- still loading: Data.sendAll has it
    local job = st.sent.job
    Mirror.changed(st)
    Weapons.changed(st)
    local parts = Data.send(st, fields)
    if parts.job then
        Near.count()
        TriggerEvent('QBCore:Server:OnJobUpdate', st.source, parts.job)
    end
    if parts.metadata then Near.show(st, parts.metadata) end
    if parts.gang then TriggerEvent('QBCore:Server:OnGangUpdate', st.source, parts.gang) end
    if fields.items then TriggerEvent('QBCore:Server:OnPlayerUpdated', st.source, 'items', Data.part(st, 'items')) end
    for _, key in ipairs({ 'job', 'gang', 'money', 'metadata', 'charinfo' }) do
        if parts[key] then TriggerEvent('QBCore:Server:OnPlayerUpdated', st.source, key, parts[key]) end
    end
    if parts.job and parts.job.onduty ~= job.onduty then TriggerEvent('QBCore:Server:SetDuty', st.source, parts.job.onduty) end
end

Players.on.money = function(st, kind, delta, reason, own, set)
    local amount, op = own and math.abs(delta) or Bridge.major(math.abs(delta)), delta > 0 and 'add' or 'remove'
    for moneyType, k in pairs(own and { [kind] = kind } or Config.Money) do
        if k == kind then
            reason = reason or 'unknown'
            TriggerEvent('QBCore:Server:OnMoneyChange', st.source, moneyType, set or amount, set and 'set' or op, reason)
            TriggerClientEvent(Bridge.NAME .. ':money', st.source, moneyType, set or amount, set and 'set' or op, reason, amount, op)
            if moneyType == 'bank' and op == 'remove' then TriggerClientEvent('qb-phone:client:RemoveBankMoney', st.source, amount) end
            log('playermoney', op == 'add' and 'AddMoney' or 'RemoveMoney', op == 'add' and 'lightgreen' or 'red',
                ('%s $%s (%s) %s, new %s balance: %s reason: %s'):format(named(st), amount, moneyType, op == 'add' and 'added' or 'removed', moneyType, tostring(Data.part(st, 'money')[moneyType]), reason))
        end
    end
end

-- ------------------------------------------------------------ events of a player's game

RegisterNetEvent('QBCore:ToggleDuty', function()
    local st = Players.get(source)
    if not st or not Config.DutyFromClients or not Near.again(st.source, 'duty', 500) then return end
    local job = Data.part(st, 'job')
    if job.name == Config.NoJob.name then return end
    Acts.setDuty(st, not job.onduty)
    QBCore.Functions.Notify(st.source, L(job.onduty and 'duty_off' or 'duty_on'))
end)

--- These would let a player's game give itself things: they do nothing.
for _, name in ipairs({ 'QBCore:Server:AddItem', 'QBCore:Server:RemoveItem', 'QBCore:Server:UseItem', 'QBCore:Server:SetMetaData' }) do
    RegisterNetEvent(name, function()
        Bridge.warn('event|' .. name, ('a player\'s game sent %s, which the bridge does not take. The script has to do this on the server.'):format(name))
    end)
end
RegisterNetEvent('QBCore:UpdatePlayer', function() end)

Players.start()

-- The resource baseevents tells the server what a player does with a
-- vehicle. Only that player hears it again.
for event, what in pairs({ enteringVehicle = 'Entering', enteredVehicle = 'Entered', leftVehicle = 'Left', enteringAborted = 'Aborted' }) do
    RegisterNetEvent('baseevents:' .. event, function(vehicle, seat, model)
        TriggerClientEvent(Bridge.NAME .. ':vehicle', source, what, Util.int(vehicle), Util.int(seat), type(model) == 'string' and model:sub(1, 32) or nil)
    end)
end
