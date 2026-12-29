-- SPDX-License-Identifier: Apache-2.0
-- QBCore.Functions, QBCore.Commands and QBCore.Player on the server.

QBCore = {
    Config = nil, Shared = Shared, Functions = {}, Commands = { List = {}, IgnoreList = {} }, Player = {},
    Players = {}, PlayersByCitizenId = {}, UsableItems = {}, ServerCallbacks = {}, ClientCallbacks = {}, Player_Buckets = {}, Entity_Buckets = {},
}
local F = QBCore.Functions

-- ------------------------------------------------------------ finding players

local function byCitizen(id)
    if id == nil then return nil end
    return Players.byNumber(Config.Numbers.citizen, id) or Players.byCharacter[id]
end

--- The player behind a license: the one that PlayerData.license has, or
--- the one that FXServer itself gives to scripts.
local function byLicense(license)
    if type(license) ~= 'string' then return nil end
    local prefix = Config.IdentifierPrefix
    local character = license:sub(1, #prefix) == prefix and Players.byCharacter[license:sub(#prefix + 1)]
    if character then return character end
    for _, st in ipairs(Players.all()) do
        if Data.part(st, 'who').license == license or GetPlayerIdentifierByType(tostring(st.source), 'license') == license then return st end
    end
    return nil
end

--- The state of a player from a server ID, a citizen ID or a license.
function StateOf(source)
    if Util.source(source) then return Players.get(source) end
    if type(source) ~= 'string' then return nil end
    return byCitizen(source) or source:find(':', 1, true) and byLicense(source) or nil
end

--- The object for a script that asks for one player: it may look at the
--- items next, so they are read again when they are old.
local function one(st)
    if st then Players.freshen(st) end
    return PlayerObject(st)
end

function F.GetPlayer(source) return one(StateOf(source)) end
function F.GetPlayerByCitizenId(id) return one(byCitizen(id)) end
function F.GetPlayerByPhone(number) return PlayerObject(Players.byNumber(Config.Numbers.phone, number)) end
function F.GetPlayerByAccount(number) return PlayerObject(Players.byNumber(Config.Numbers.account, number)) end

function F.GetPlayerByLicense(license) return PlayerObject(byLicense(license)) end

function F.GetPlayerByCharInfo(key, value)
    for _, st in ipairs(Players.all()) do
        if Data.part(st, 'who').charinfo[key] == value then return PlayerObject(st) end
    end
    return nil
end

function F.GetSource(identifier)
    local st = byLicense(identifier)
    return st and st.source or 0
end

function F.GetPlayers()
    local out = {}
    for i, st in ipairs(Players.all()) do out[i] = st.source end
    return out
end

function F.GetQBPlayers()
    local out = {}
    for _, st in ipairs(Players.all()) do out[st.source] = PlayerObject(st) end
    return out
end

--- The players of a job, named by its name or its type ('leo').
local function withJob(value, onDuty, typeOnly)
    local out = {}
    for _, st in ipairs(Players.all()) do
        local job = Data.part(st, 'job')
        if (job.type == value or not typeOnly and job.name == value) and (not onDuty or job.onduty) then out[#out + 1] = st.source end
    end
    return out, #out
end

function F.GetPlayersByJob(job, onDuty) return withJob(job, onDuty) end
function F.GetPlayersOnDuty(job) return withJob(job, true) end
function F.GetDutyCount(job) return (select(2, withJob(job, true))) end
function F.GetPlayersWithJobType(kind, onDuty) return withJob(kind, onDuty, true) end

--- What names the player's account. FSX keeps the real identifiers to
--- itself: scripts get a stand-in for the license, the same for all
--- characters of the account, unless Config.RealIdentifiers is on.
function F.GetIdentifier(source, kind)
    kind = kind or 'license'
    if Config.RealIdentifiers then return GetPlayerIdentifierByType(tostring(source), kind) end
    if kind ~= 'license' and kind ~= 'license2' then
        local script = Bridge.caller()
        Bridge.warn(script .. '|identifier', ('%s asks for the %s of a player. Scripts get it with: setr fsx:%s:RealIdentifiers "true".'):format(script, tostring(kind), Bridge.NAME))
        return nil
    end
    local st = Players.get(source)
    return st and Data.part(st, 'who').license or nil
end

-- ------------------------------------------------------------ near things

local function vector(v)
    local x, y, z, w = Util.point(v)
    return x and vector3(x, y, z), w
end

function F.GetCoords(entity)
    local c = GetEntityCoords(entity, false)
    return vector4(c.x, c.y, c.z, GetEntityHeading(entity))
end

local function closest(list, at, skip)
    local best, distance = -1, -1
    for _, entity in ipairs(list) do
        if entity ~= skip then
            local d = #(GetEntityCoords(entity) - at)
            if distance < 0 or d < distance then best, distance = entity, d end
        end
    end
    return best, distance
end

local function around(source, coords)
    local ped = GetPlayerPed(source)
    return vector(coords) or GetEntityCoords(ped), ped
end

function F.GetClosestPlayer(source, coords)
    local at = around(source, coords)
    local best, distance = -1, -1
    for _, id in ipairs(GetPlayers()) do
        if tonumber(id) ~= tonumber(source) then
            local d = #(GetEntityCoords(GetPlayerPed(id)) - at)
            if distance < 0 or d < distance then best, distance = tonumber(id), d end
        end
    end
    return best, distance
end

function F.GetClosestObject(source, coords) return closest(GetAllObjects(), (around(source, coords))) end
function F.GetClosestVehicle(source, coords) return closest(GetAllVehicles(), (around(source, coords))) end

function F.GetClosestPed(source, coords)
    local at, ped = around(source, coords)
    return closest(GetAllPeds(), at, ped)
end

-- ------------------------------------------------------------ worlds of their own (routing buckets)

function F.SetPlayerBucket(source, bucket)
    local src, id = Util.source(source), Util.int(bucket)
    if not src or not id then return false end
    SetPlayerRoutingBucket(src, id)
    Player(src).state:set('instance', id, true)
    local st = Players.get(src)
    if st then QBCore.Player_Buckets[Data.part(st, 'who').license] = { id = src, bucket = id } end
    return true
end

function F.SetEntityBucket(entity, bucket)
    local id = Util.int(bucket)
    if not entity or not id or not DoesEntityExist(entity) then return false end
    SetEntityRoutingBucket(entity, id)
    QBCore.Entity_Buckets[entity] = { id = entity, bucket = id }
    return true
end

function F.GetPlayersInBucket(bucket)
    local out = {}
    for _, id in ipairs(GetPlayers()) do
        if GetPlayerRoutingBucket(id) == bucket then out[#out + 1] = tonumber(id) end
    end
    return out
end

function F.GetEntitiesInBucket(bucket)
    local out = {}
    for _, list in ipairs({ GetAllVehicles(), GetAllPeds(), GetAllObjects() }) do
        for _, entity in ipairs(list) do
            if GetEntityRoutingBucket(entity) == bucket then out[#out + 1] = entity end
        end
    end
    return out
end

function F.GetBucketObjects() return QBCore.Player_Buckets, QBCore.Entity_Buckets end

AddEventHandler('entityRemoved', function(entity) QBCore.Entity_Buckets[entity] = nil end)
AddEventHandler('playerDropped', function()
    local src = Util.source(source)
    for license, entry in pairs(QBCore.Player_Buckets) do
        if entry.id == src then QBCore.Player_Buckets[license] = nil end
    end
end)

-- ------------------------------------------------------------ vehicles

local function spawn(source, model, coords, warp, kind)
    local ped = GetPlayerPed(source)
    if not coords then coords = F.GetCoords(ped) end
    return Vehicles.create(model, coords, nil, warp and ped or nil, nil, kind)
end

function F.SpawnVehicle(source, model, coords, warp) return spawn(source, model, coords, warp) end

function F.CreateAutomobile(source, model, coords, warp) return F.SpawnVehicle(source, model, coords, warp) end
function F.CreateVehicle(source, model, kind, coords, warp) return spawn(source, model, coords, warp, type(kind) == 'string' and kind or nil) end
function F.GetPlate(vehicle) return DoesEntityExist(vehicle) and Shared.Trim(GetVehicleNumberPlateText(vehicle)) or nil end

for _, name in ipairs({ 'QBCore:Server:SpawnVehicle', 'QBCore:Server:CreateVehicle' }) do
    Bridge.callbacks[name] = { resource = Bridge.NAME, fn = function(source, cb, model, coords, warp)
        local st = Players.get(source)
        local vehicle = st and Vehicles.forPlayer(st, model, coords, warp)
        cb(vehicle and NetworkGetNetworkIdFromEntity(vehicle) or 0)
    end }
end

-- ------------------------------------------------------------ telling, asking, items

function F.Notify(source, text, kind, length, icon)
    local src = Util.source(source)
    if src then TriggerClientEvent('QBCore:Notify', src, text, kind, length, icon) end
end

function F.Kick(source, reason, setKickReason)
    if Util.isFunction(setKickReason) then setKickReason(reason) end
    if Util.source(source) then DropPlayer(tostring(source), tostring(reason or 'Kicked')) end
end

F.CreateCallback = Registry.callback

function F.TriggerClientCallback(name, source, ...)
    if Util.isFunction((...)) then return Registry.askClient(name, source, (...), select(2, ...)) end
    return Registry.askClient(name, source, nil, ...)
end

--- Ask a callback of the server from the server.
function F.TriggerCallback(name, source, cb, ...)
    local entry = Bridge.callbacks[name]
    if entry then entry.fn(source, cb, ...) end
end

function F.CreateUseableItem(item, data)
    local fn = Util.isFunction(data) and data or type(data) == 'table' and (data.cb or data.callback) or nil
    if type(item) ~= 'string' or not fn then return end
    QBCore.UsableItems[item] = { resource = Bridge.caller() }
    Registry.usable(item, fn)
end

function F.CanUseItem(item)
    local entry = Bridge.usable[Items.id(item) or '']
    return entry and { func = entry.fn, resource = entry.resource } or nil
end

function Registry.item(_, stack) return Data.item(stack) end

function F.UseItem(source, item)
    local st = Players.get(source)
    local id = Items.id(item)
    if not st or not Bridge.usable[id] then return end
    for _, slot in ipairs(Players.slots(st)) do
        local stack = st.stacks[slot]
        if stack.itemId == id and (type(item) ~= 'table' or item.slot == nil or item.slot == slot) then return Registry.use(st, id, stack) end
    end
end

function F.HasItem(source, items, amount)
    local st = Players.get(source)
    return st ~= nil and Items.has(st, items, amount)
end

--- `F(source, ...)` for each of Player.Functions that scripts also call
--- with a server ID. Without the player they answer `none`.
function WithPlayer(name, none)
    return function(source, ...)
        local st = StateOf(source)
        if not st then return none end
        return Act[name](st, ...)
    end
end

-- ------------------------------------------------------------ players who are not here

--- The player when they are here, else what the database part knows of the
--- character (sql/offline.lua).
function QBCore.Player.GetOfflinePlayer(id)
    return F.GetPlayerByCitizenId(id) or Offline and Offline.byCitizen(id) or nil
end
function QBCore.Player.GetOfflinePlayerByLicense(license)
    return F.GetPlayerByLicense(license) or Offline and Offline.byLicense(license) or nil
end
function QBCore.Player.GetPlayerByLicense(license) return F.GetPlayerByLicense(license) end
F.GetOfflinePlayerByCitizenId = QBCore.Player.GetOfflinePlayer
F.GetOfflinePlayerByLicense = QBCore.Player.GetOfflinePlayerByLicense
