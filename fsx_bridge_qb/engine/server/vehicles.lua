-- SPDX-License-Identifier: Apache-2.0
-- Vehicles that the server makes for a player's script, with limits.

Vehicles = {}

local last, made = {}, {} -- server ID -> time; server ID -> entities

local function count(source)
    local left = {}
    for _, entity in ipairs(made[source] or {}) do
        if DoesEntityExist(entity) then left[#left + 1] = entity end
    end
    made[source] = left
    return #left
end

local types = {} -- model -> what kind the server has to make

--- The kind of a model: from Config.SharedVehicles, else as it was the
--- first time, else nil.
function Vehicles.kind(hash)
    if types[hash] then return types[hash] end
    for model, v in pairs(Config.SharedVehicles or {}) do
        if v.type and GetHashKey(model) == hash then types[hash] = v.type end
    end
    return types[hash]
end

--- Make a vehicle, of the kind `kind` if the script knows it. Returns the
--- entity, or nil. Waits until it is there.
function Vehicles.create(model, coords, heading, warpPed, bucket, kind)
    local x, y, z, w = Util.point(coords)
    if not x then return nil end
    local hash = type(model) == 'number' and model or GetHashKey(tostring(model))
    local entity
    kind = kind or Vehicles.kind(hash)
    w = (tonumber(heading) or w)
    if kind then
        entity = CreateVehicleServerSetter(hash, kind, x + 0.0, y + 0.0, z + 0.0, w + 0.0)
    else
        entity = CreateVehicle(hash, x + 0.0, y + 0.0, z + 0.0, w + 0.0, true, true)
    end
    local tries = 0
    while not DoesEntityExist(entity) and tries < 100 do
        Wait(20)
        tries = tries + 1
    end
    if not DoesEntityExist(entity) then return nil end
    types[hash] = kind or GetVehicleType(entity)
    if (bucket or 0) ~= 0 then SetEntityRoutingBucket(entity, bucket) end
    if warpPed then
        for _ = 1, 20 do
            if GetVehiclePedIsIn(warpPed, false) == entity then break end
            TaskWarpPedIntoVehicle(warpPed, entity, -1)
            Wait(50)
        end
    end
    return entity
end

--- Give a vehicle its colours, parts and plate. The game of the player who
--- controls it does that.
function Vehicles.setProps(entity, props)
    if type(props) ~= 'table' then return end
    if type(props.plate) == 'string' then SetVehicleNumberPlateText(entity, props.plate) end
    local owner = NetworkGetEntityOwner(entity)
    if owner and owner > 0 then TriggerClientEvent(Bridge.NAME .. ':props', owner, NetworkGetNetworkIdFromEntity(entity), props) end
end

--- A vehicle that the game of player `st` asked for: near the player, one
--- after the other and only so many at a time.
function Vehicles.forPlayer(st, model, coords, warp)
    local limits, src = Config.Vehicles, st.source
    local ped = GetPlayerPed(src)
    local here = GetEntityCoords(ped)
    local x, y, z, w = Util.point(coords)
    if not x then x, y, z, w = here.x, here.y, here.z, GetEntityHeading(ped) end
    local now = GetGameTimer()
    if not limits.fromClients then
        Bridge.warn('vehicles', ('a client script asked for a vehicle, which is off. To allow it: setr fsx:%s:Vehicles.fromClients "true".'):format(Bridge.NAME))
        return nil
    end
    if last[src] and now - last[src] < limits.interval or count(src) >= limits.most then return nil end
    if (here.x - x) ^ 2 + (here.y - y) ^ 2 + (here.z - z) ^ 2 > limits.distance ^ 2 then return nil end
    last[src] = now
    local entity = Vehicles.create(model, { x = x, y = y, z = z, w = w }, w, warp and ped or nil)
    if entity then table.insert(made[src], entity) end
    return entity
end

--- Whether the server made the vehicle for the player's script.
function Vehicles.madeFor(source, entity)
    for _, own in ipairs(made[source] or {}) do
        if own == entity then return true end
    end
    return false
end

AddEventHandler('playerDropped', function()
    local src = Util.source(source)
    if src then last[src], made[src] = nil, nil end
end)
