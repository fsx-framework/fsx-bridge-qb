-- SPDX-License-Identifier: Apache-2.0
-- Things around the player, files of the game and vehicles.

World = {}

local LOAD_TIME = 10000

--- Load something of the game and wait for it: false when it does not come.
local function load(request, loaded, what, timeout)
    if loaded(what) then return true end
    request(what)
    local till = GetGameTimer() + (Util.int(timeout) or LOAD_TIME)
    while not loaded(what) do
        if GetGameTimer() > till then
            Bridge.warn('load|' .. tostring(what), ('"%s" did not load.'):format(tostring(what)))
            return false
        end
        Wait(0)
    end
    return true
end

--- Load a model. Returns its hash, or nil.
function World.model(model, timeout)
    local hash = type(model) == 'number' and model or GetHashKey(tostring(model))
    if not IsModelInCdimage(hash) then
        Bridge.warn('model|' .. tostring(model), ('the game has no model "%s".'):format(tostring(model)))
        return nil
    end
    return load(RequestModel, HasModelLoaded, hash, timeout) and hash or nil
end

function World.animDict(dict, timeout)
    if not DoesAnimDictExist(dict) then return false end
    return load(RequestAnimDict, HasAnimDictLoaded, dict, timeout)
end

function World.animSet(set, timeout) return load(RequestAnimSet, HasAnimSetLoaded, set, timeout) end
function World.particles(dict, timeout) return load(RequestNamedPtfxAsset, HasNamedPtfxAssetLoaded, dict, timeout) end
function World.textures(dict, timeout) return load(function(d) RequestStreamedTextureDict(d, false) end, HasStreamedTextureDictLoaded, dict, timeout) end
function World.weapon(hash, timeout) return load(function(h) RequestWeaponAsset(h, 31, 0) end, HasWeaponAssetLoaded, hash, timeout) end

-- ------------------------------------------------------------ near things

--- A place from a vector or a table, else where the player is.
function World.at(coords)
    local x, y, z = Util.point(coords)
    return x and vector3(x, y, z) or GetEntityCoords(PlayerPedId())
end

--- The nearest entity of a list and how far it is, or -1 and -1.
function World.closest(list, coords, accept)
    local at, best, distance = World.at(coords), -1, -1
    for _, entity in ipairs(list) do
        if not accept or accept(entity) then
            local d = #(GetEntityCoords(entity) - at)
            if distance < 0 or d < distance then best, distance = entity, d end
        end
    end
    return best, distance
end

--- The players within `distance`, without the player unless `own`.
function World.players(coords, distance, own)
    local at, out, me = World.at(coords), {}, PlayerId()
    for _, id in ipairs(GetActivePlayers()) do
        if own or id ~= me then
            local d = #(GetEntityCoords(GetPlayerPed(id)) - at)
            if d <= (tonumber(distance) or 5.0) then out[#out + 1] = { id = id, distance = d } end
        end
    end
    table.sort(out, function(a, b) return a.distance < b.distance end)
    return out
end

--- The nearest other player, at most `reach` metres away, or -1 and -1.
function World.closestPlayer(coords, reach)
    local first = World.players(coords, reach or 1000.0)[1]
    if first then return first.id, first.distance end
    return -1, -1
end

--- The entities of a list within `distance`.
function World.within(list, coords, distance)
    local at, out = World.at(coords), {}
    for _, entity in ipairs(list) do
        if #(GetEntityCoords(entity) - at) <= distance then out[#out + 1] = entity end
    end
    return out
end

-- ------------------------------------------------------------ making things

--- Make a vehicle; `done(vehicle)` when it is there.
function World.vehicle(model, coords, networked, done, into)
    CreateThread(function()
        local hash = World.model(model)
        if not hash then return done and done(nil) end
        local ped = PlayerPedId()
        local x, y, z, w = Util.point(coords)
        if not x then
            local c = GetEntityCoords(ped)
            x, y, z, w = c.x, c.y, c.z, GetEntityHeading(ped)
        end
        local vehicle = CreateVehicle(hash, x + 0.0, y + 0.0, z + 0.0, w + 0.0, networked, false)
        if networked then
            local id = NetworkGetNetworkIdFromEntity(vehicle)
            SetNetworkIdCanMigrate(id, true)
            SetEntityAsMissionEntity(vehicle, true, false)
        end
        SetVehicleHasBeenOwnedByPlayer(vehicle, true)
        SetVehicleNeedsToBeHotwired(vehicle, false)
        SetVehRadioStation(vehicle, 'OFF')
        SetModelAsNoLongerNeeded(hash)
        if into then TaskWarpPedIntoVehicle(ped, vehicle, -1) end
        if done then done(vehicle) end
    end)
end

function World.deleteVehicle(vehicle)
    if not DoesEntityExist(vehicle) then return end
    SetEntityAsMissionEntity(vehicle, true, true)
    DeleteVehicle(vehicle)
end

function World.plate(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end
    return Util.trim(GetVehicleNumberPlateText(vehicle))
end

--- Text at a place in the world, for this frame; `box` puts a dark one
--- behind it.
function World.text(x, y, z, text, scale, box)
    SetTextScale(scale or 0.35, scale or 0.35)
    SetTextFont(4)
    SetTextProportional(true)
    SetTextColour(255, 255, 255, 215)
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(tostring(text))
    SetDrawOrigin(x + 0.0, y + 0.0, z + 0.0, 0)
    EndTextCommandDisplayText(0.0, 0.0)
    if box then DrawRect(0.0, 0.0125, 0.017 + #tostring(text) / 370, 0.03, 0, 0, 0, 75) end
    ClearDrawOrigin()
end

local POINTS = { 'N', 'NW', 'W', 'SW', 'S', 'SE', 'E', 'NE' }

--- The compass direction an entity looks to: 1 for north, going left.
function World.direction(entity)
    return math.floor((GetEntityHeading(entity) % 360) / 45 + 0.5) % 8 + 1, POINTS
end

--- The names of the street and the one that crosses it.
function World.street(coords)
    local c = World.at(coords)
    local main, cross = GetStreetNameAtCoord(c.x, c.y, c.z)
    return GetStreetNameFromHashKey(main), cross ~= 0 and GetStreetNameFromHashKey(cross) or ''
end

function World.zone(coords)
    local c = World.at(coords)
    return GetLabelText(GetNameOfZone(c.x, c.y, c.z))
end
