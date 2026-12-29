-- SPDX-License-Identifier: Apache-2.0
-- What the commands of qb-core do in the player's game. Scripts on the
-- server send these events too.

local F = QBCore.Functions

local FADE, LOAD = 250, 6000 -- ms
local AROUND = 5.0           -- metres: vehicles that go when the player sits in none
local latest = 0             -- the newest journey: an older one gives way
local moving                 -- what is frozen on its way

local function yes(v) return v == true or v == 1 end

-- ------------------------------------------------------------ places

--- The ground at (x, y), looked for from above. The game answers only near
--- the player, so they move along. Nil in the open sea.
local function ground(entity, x, y)
    for z = 950.0, 0.0, -50.0 do
        SetEntityCoordsNoOffset(entity, x + 0.0, y + 0.0, z + 0.0, false, false, false)
        RequestCollisionAtCoord(x + 0.0, y + 0.0, z + 0.0)
        Wait(20)
        local found, at = GetGroundZFor_3dCoord(x + 0.0, y + 0.0, z + 0.0, false)
        if yes(found) then return at + 1.0 end
    end
    return nil
end

--- Move the player, with the vehicle they drive, and wait until the place
--- is there. Without `z` they stand on the ground. False: no ground.
local function travel(x, y, z, heading)
    latest = latest + 1
    local mine, ped = latest, PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    local entity = vehicle ~= 0 and GetPedInVehicleSeat(vehicle, -1) == ped and vehicle or ped
    local before = GetEntityCoords(entity)
    DoScreenFadeOut(FADE)
    Wait(FADE)
    FreezeEntityPosition(entity, true)
    moving = entity
    local there = z or ground(entity, x, y)
    if there then
        SetEntityCoordsNoOffset(entity, x + 0.0, y + 0.0, there + 0.0, false, false, false)
        if heading then SetEntityHeading(entity, heading + 0.0) end
    else
        SetEntityCoordsNoOffset(entity, before.x + 0.0, before.y + 0.0, before.z + 0.0, false, false, false)
    end
    local stop = GetGameTimer() + LOAD
    while mine == latest and GetGameTimer() < stop and not yes(HasCollisionLoadedAroundEntity(entity)) do
        local at = GetEntityCoords(entity)
        RequestCollisionAtCoord(at.x + 0.0, at.y + 0.0, at.z + 0.0)
        Wait(50)
    end
    if mine == latest then
        FreezeEntityPosition(entity, false)
        DoScreenFadeIn(FADE)
        moving = nil
    end
    return there ~= nil
end

-- a black screen or a frozen player must not stay behind
AddEventHandler('onResourceStop', function(name)
    if name ~= Bridge.NAME or not moving then return end
    FreezeEntityPosition(moving, false)
    DoScreenFadeIn(0)
end)

RegisterNetEvent('QBCore:Command:TeleportToPlayer', function(coords)
    local x, y, z = Util.point(coords)
    if x then travel(x, y, z) end
end)

RegisterNetEvent('QBCore:Command:TeleportToCoords', function(x, y, z, heading)
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if x and y and z then travel(x, y, z, tonumber(heading)) end
end)

RegisterNetEvent('QBCore:Command:GoToMarker', function()
    local blip = GetFirstBlipInfoId(8)
    if not yes(DoesBlipExist(blip)) then return F.Notify(L('no_waypoint'), 'error') end
    local at = GetBlipInfoIdCoord(blip)
    if not travel(at.x, at.y) then F.Notify(L('no_ground'), 'error') end
end)

-- ------------------------------------------------------------ vehicles

RegisterNetEvent('QBCore:Command:SpawnVehicle', function(model)
    if not World.model(model) then return F.Notify(L('no_model'), 'error') end
    local old = GetVehiclePedIsIn(PlayerPedId(), false)
    if old ~= 0 then World.deleteVehicle(old) end
    F.SpawnVehicle(model, function(vehicle)
        SetVehicleDirtLevel(vehicle, 0.0)
        exports['LegacyFuel']:SetFuel(vehicle, 100.0)
        TriggerEvent('vehiclekeys:client:SetOwner', World.plate(vehicle))
    end, nil, true, true)
end)

RegisterNetEvent('QBCore:Command:DeleteVehicle', function()
    local ped = PlayerPedId()
    local mine = GetVehiclePedIsIn(ped, false)
    if mine ~= 0 then return World.deleteVehicle(mine) end
    local here = GetEntityCoords(ped)
    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
        if #(GetEntityCoords(vehicle) - here) <= AROUND then World.deleteVehicle(vehicle) end
    end
end)

-- ------------------------------------------------------------ what a character does

local SHOWN = 5000 -- ms
local said = {}    -- server ID -> the newest text over that head

RegisterNetEvent('QBCore:Command:ShowMe3D', function(sender, text)
    local mine = {}
    said[sender] = mine
    local stop = GetGameTimer() + SHOWN
    while said[sender] == mine and GetGameTimer() < stop do
        local player = GetPlayerFromServerId(sender)
        local ped = player ~= -1 and GetPlayerPed(player) or 0
        if ped == 0 then break end
        local at = GetEntityCoords(ped)
        World.text(at.x, at.y, at.z + 1.0, text, nil, true)
        Wait(0)
    end
    if said[sender] == mine then said[sender] = nil end
end)
