-- SPDX-License-Identifier: Apache-2.0
-- Keys and fuel of vehicles for scripts that use qb-vehiclekeys, qb-fuel or
-- LegacyFuel.

local KEYS = 'qb-vehiclekeys'
local REACH = 7.5 -- metres
local SEATS = 16 -- players who get a key at once
local held = {} -- plate -> citizenid -> true

local function trim(plate) return type(plate) == 'string' and #plate <= 16 and Shared.Trim(plate) or nil end

local function byPlate(plate)
    for _, entity in ipairs(GetAllVehicles()) do
        if trim(GetVehicleNumberPlateText(entity)) == plate then return entity end
    end
    return nil
end

local function wantedPlate(src, plate)
    if plate then return trim(plate) end
    local entity = GetVehiclePedIsIn(GetPlayerPed(src), false)
    return entity ~= 0 and trim(GetVehicleNumberPlateText(entity)) or nil
end

--- Whether the core says that the vehicle is the player's, somebody
--- else's, or nil: nobody's.
local function owned(st, plate)
    if not Bridge.canWait('the call that looks up a vehicle') then return nil end
    local v = FSX.vehicles.get({ plate = plate })
    if not v or not v.owner then return nil end
    return v.owner == st.characterId or Acts.groups(st)[v.owner] ~= nil
end

local V = {}

function V.GiveKeys(id, plate)
    local st = StateOf(id)
    plate = st and wantedPlate(st.source, plate)
    if not plate then return end
    held[plate] = held[plate] or {}
    held[plate][Players.idFor(st)] = true
    TriggerEvent('fsx:vehicleKeys', st.source, plate, byPlate(plate), true)
    TriggerClientEvent('qb-vehiclekeys:client:AddKeys', st.source, plate)
end

function V.RemoveKeys(id, plate)
    local st = StateOf(id)
    plate = st and trim(plate)
    if not plate then return end
    if held[plate] then held[plate][Players.idFor(st)] = nil end
    TriggerEvent('fsx:vehicleKeys', st.source, plate, byPlate(plate), false)
    TriggerClientEvent('qb-vehiclekeys:client:RemoveKeys', st.source, plate)
end

function V.HasKeys(id, plate)
    local st = StateOf(id)
    plate = st and trim(plate)
    if not plate then return false end
    if held[plate] and held[plate][Players.idFor(st)] then return true end
    local answer
    local entity = byPlate(plate)
    if entity then TriggerEvent('fsx:hasVehicleKey', st.source, entity, function(yes) answer = yes == true end) end
    if answer ~= nil then return answer end
    -- nothing here has keys: only a vehicle of somebody else is closed
    return owned(st, plate) ~= false
end
Near.answer(KEYS, V)

--- The plate that the player's script just gave the vehicle `entity`, or nil.
--- The server sees it a moment later. Only for a vehicle that the server made
--- for this player, and only a plate that no other vehicle has.
local function newPlate(st, entity, plate)
    plate = trim(plate)
    return plate and Vehicles.madeFor(st.source, entity) and not byPlate(plate) and plate or nil
end

--- A network ID as games have them, or nil.
local function networkId(id)
    id = Util.int(id)
    return id and id >= 1 and id <= 65535 and id or nil
end

local looking = {} -- server ID -> how many vehicles are waited for

--- The vehicle that `find` answers and `fits` takes, asked every `pause` ms
--- (100), or nil. One that the player's script has just made is not known here
--- yet, so this waits up to two seconds, for at most four at once.
local function arrived(st, find, pause, fits)
    pause = pause or 100
    if (looking[st.source] or 0) >= 4 then return nil end
    looking[st.source] = (looking[st.source] or 0) + 1
    local function there()
        local entity = find()
        if not entity or not DoesEntityExist(entity) or GetEntityType(entity) ~= 2 then return nil end
        return (not fits or fits(entity)) and entity or nil
    end
    local entity, waited = there(), 0
    while not entity and waited < 2000 do
        Wait(pause)
        entity, waited = there(), waited + pause
    end
    looking[st.source] = looking[st.source] > 1 and looking[st.source] - 1 or nil
    return entity
end

--- A script on the player's side made a vehicle or found one: a key, unless
--- it belongs to somebody else. `which` is a network ID, or the plate. The
--- own vehicle may be anywhere. Beside any other the player has to stand, at
--- the latest two seconds later: scripts ask first and fill the seat then.
Near.on('qb-vehiclekeys:server:AcquireVehicleKeys', KEYS, 250, function(st, which, given)
    local named, id = trim(which), networkId(which)
    if not named and not id then return end
    local plate, own
    local entity = arrived(st, function() return named and byPlate(named) or id and NetworkGetEntityFromNetworkId(id) end, named and 500, function(entity)
        if GetEntityRoutingBucket(entity) ~= GetPlayerRoutingBucket(st.source) then return false end
        plate = newPlate(st, entity, given) or trim(GetVehicleNumberPlateText(entity))
        if #(GetEntityCoords(GetPlayerPed(st.source)) - GetEntityCoords(entity)) <= REACH then return true end
        if own == nil then own = plate ~= nil and owned(st, plate) == true end
        return own
    end)
    if entity and plate and (own or owned(st, plate) ~= false) then V.GiveKeys(st.source, plate) end
end)

Near.on('qb-vehiclekeys:server:GiveVehicleKeys', KEYS, 250, function(st, receiver, plate)
    if not V.HasKeys(st.source, plate) then return Act.Notify(st, L('no_keys'), 'error') end
    local list, here, given = type(receiver) == 'table' and receiver or { receiver }, GetEntityCoords(GetPlayerPed(st.source)), {}
    for i = 1, SEATS do
        local other = Players.get(Util.source(list[i]) or 0)
        if other and not given[other] and #(GetEntityCoords(GetPlayerPed(other.source)) - here) <= REACH then
            given[other] = true
            V.GiveKeys(other.source, plate)
        end
    end
    Act.Notify(st, L('keys_given'), 'success')
end)
Near.on('qb-vehiclekeys:server:RemoveVehicleKeys', KEYS, 250, function(st, plate) V.RemoveKeys(st.source, plate) end)

Bridge.callbacks['qb-vehiclekeys:server:GetVehicleKeys'] = { resource = Bridge.NAME, fn = function(source, cb)
    local st, out = Players.get(source), {}
    for plate, who in pairs(st and held or {}) do
        if who[Players.idFor(st)] then out[plate] = true end
    end
    cb(out)
end }
Bridge.callbacks['qb-vehiclekeys:server:checkPlayerOwned'] = { resource = Bridge.NAME, fn = function(_, cb, plate) cb(next(held[trim(plate)] or {}) ~= nil) end }
Bridge.callbacks[Bridge.NAME .. ':hasKeys'] = { resource = Bridge.NAME, fn = function(source, cb, plate) cb(V.HasKeys(source, plate)) end }

-- a plate of a vehicle that is gone means nothing later
CreateThread(function()
    while true do
        Wait(600000)
        local here = {}
        for _, entity in ipairs(GetAllVehicles()) do here[trim(GetVehicleNumberPlateText(entity)) or ''] = true end
        for plate in pairs(held) do
            if not here[plate] then held[plate] = nil end
        end
    end
end)

-- ------------------------------------------------------------ fuel

--- The player's script filled or emptied a vehicle that the player drives
--- or that their game controls.
RegisterNetEvent(Bridge.NAME .. ':fuel', function(netId, level)
    local st = Players.get(source)
    level, netId = tonumber(level), networkId(netId)
    if not st or not Config.Vehicles.fuelFromClients or not netId or not level or level ~= level then return end
    if not Near.again(st.source, 'fuel' .. netId, 1000) then return end
    local entity = arrived(st, function() return NetworkGetEntityFromNetworkId(netId) end)
    if not entity then return end
    if NetworkGetEntityOwner(entity) ~= st.source and GetPedInVehicleSeat(entity, -1) ~= GetPlayerPed(st.source) then return end
    TriggerEvent('fsx:setFuel', entity, math.max(0, math.min(100, level)) + 0.0)
end)
