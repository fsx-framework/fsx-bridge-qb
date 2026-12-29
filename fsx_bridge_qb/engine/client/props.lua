-- SPDX-License-Identifier: Apache-2.0
-- How a vehicle looks and what it has, as one table with the names that
-- scripts use.

Props = {}

-- the game's number of a part -> its name
local MODS = {
    modSpoilers = 0, modFrontBumper = 1, modRearBumper = 2, modSideSkirt = 3, modExhaust = 4, modFrame = 5, modGrille = 6, modHood = 7,
    modFender = 8, modRightFender = 9, modRoof = 10, modEngine = 11, modBrakes = 12, modTransmission = 13, modHorns = 14, modSuspension = 15,
    modArmor = 16, modFrontWheels = 23, modBackWheels = 24, modPlateHolder = 25, modVanityPlate = 26, modTrimA = 27, modOrnaments = 28,
    modDashboard = 29, modDial = 30, modDoorSpeaker = 31, modSeats = 32, modSteeringWheel = 33, modShifterLeavers = 34, modAPlate = 35,
    modSpeakers = 36, modTrunk = 37, modHydrolic = 38, modEngineBlock = 39, modAirFilter = 40, modStruts = 41, modArchCover = 42,
    modAerials = 43, modTrimB = 44, modTank = 45, modWindows = 46,
}
local TOGGLES = { modTurbo = 18, modSmokeEnabled = 20, modXenon = 22 }
local OTHER = { modKit17 = 17, modKit19 = 19, modKit21 = 21, modKit47 = 47, modKit49 = 49 }

local function round(v) return math.floor(v * 10 + 0.5) / 10 end

--- A BOOL of the game: true and 1 mean yes.
local function isOn(v) return v == true or v == 1 end

--- Everything about the vehicle, or nil.
function Props.get(vehicle)
    if not vehicle or not DoesEntityExist(vehicle) then return nil end
    local primary, secondary = GetVehicleColours(vehicle)
    local pearl, wheel = GetVehicleExtraColours(vehicle)
    local p = {
        model = GetEntityModel(vehicle), plate = World.plate(vehicle), plateIndex = GetVehicleNumberPlateTextIndex(vehicle),
        bodyHealth = round(GetVehicleBodyHealth(vehicle)), engineHealth = round(GetVehicleEngineHealth(vehicle)),
        tankHealth = round(GetVehiclePetrolTankHealth(vehicle)), fuelLevel = round(GetVehicleFuelLevel(vehicle)),
        oilLevel = round(GetVehicleOilLevel(vehicle)), dirtLevel = round(GetVehicleDirtLevel(vehicle)),
        color1 = GetIsVehiclePrimaryColourCustom(vehicle) and { GetVehicleCustomPrimaryColour(vehicle) } or primary,
        color2 = GetIsVehicleSecondaryColourCustom(vehicle) and { GetVehicleCustomSecondaryColour(vehicle) } or secondary,
        pearlescentColor = pearl, wheelColor = wheel, interiorColor = GetVehicleInteriorColour(vehicle), dashboardColor = GetVehicleDashboardColour(vehicle),
        wheels = GetVehicleWheelType(vehicle), wheelSize = GetVehicleWheelSize(vehicle), wheelWidth = GetVehicleWheelWidth(vehicle),
        windowTint = GetVehicleWindowTint(vehicle), xenonColor = GetVehicleXenonLightsColor(vehicle),
        neonColor = { GetVehicleNeonLightsColour(vehicle) }, tyreSmokeColor = { GetVehicleTyreSmokeColor(vehicle) },
        neonEnabled = {}, extras = {}, tireHealth = {}, tireBurstState = {}, tireBurstCompletely = {}, windowStatus = {}, doorStatus = {},
        modLivery = GetVehicleMod(vehicle, 48), liveryRoof = GetVehicleRoofLivery(vehicle),
        modCustomTiresF = GetVehicleModVariation(vehicle, 23), modCustomTiresR = GetVehicleModVariation(vehicle, 24),
    }
    local custom, r, g, b = GetVehicleXenonLightsCustomColor(vehicle)
    if custom then p.xenonColor = { r, g, b } end
    if p.modLivery == -1 then p.modLivery = GetVehicleLivery(vehicle) end
    for name, id in pairs(MODS) do p[name] = GetVehicleMod(vehicle, id) end
    for name, id in pairs(OTHER) do p[name] = GetVehicleMod(vehicle, id) end
    for name, id in pairs(TOGGLES) do p[name] = isOn(IsToggleModOn(vehicle, id)) end
    for i = 0, 3 do p.neonEnabled[i + 1] = isOn(IsVehicleNeonLightEnabled(vehicle, i)) end
    for i = 0, 20 do
        if DoesExtraExist(vehicle, i) then p.extras[tostring(i)] = isOn(IsVehicleExtraTurnedOn(vehicle, i)) end
    end
    for _, i in ipairs({ 0, 1, 2, 3, 4, 5, 45, 47 }) do
        local key = tostring(i)
        p.tireHealth[key] = GetVehicleWheelHealth(vehicle, i)
        p.tireBurstState[key] = isOn(IsVehicleTyreBurst(vehicle, i, false))
        p.tireBurstCompletely[key] = isOn(IsVehicleTyreBurst(vehicle, i, true))
    end
    for i = 0, 7 do p.windowStatus[tostring(i)] = isOn(IsVehicleWindowIntact(vehicle, i)) end
    for i = 0, 5 do p.doorStatus[tostring(i)] = isOn(IsVehicleDoorDamaged(vehicle, i)) end
    return p
end

local function rgb(v) return type(v) == 'table' and (v[1] or v.r) and { v[1] or v.r, v[2] or v.g, v[3] or v.b } or nil end

local function colours(vehicle, p)
    local primary, secondary = GetVehicleColours(vehicle)
    local pearl, wheel = GetVehicleExtraColours(vehicle)
    local one, two = rgb(p.color1 or p.customPrimaryColor), rgb(p.color2 or p.customSecondaryColor)
    if type(p.color1) == 'number' then
        ClearVehicleCustomPrimaryColour(vehicle)
        primary = p.color1
    end
    if type(p.color2) == 'number' then
        ClearVehicleCustomSecondaryColour(vehicle)
        secondary = p.color2
    end
    SetVehicleColours(vehicle, primary, secondary)
    if one then SetVehicleCustomPrimaryColour(vehicle, one[1], one[2], one[3]) end
    if two then SetVehicleCustomSecondaryColour(vehicle, two[1], two[2], two[3]) end
    SetVehicleExtraColours(vehicle, p.pearlescentColor or pearl, p.wheelColor or wheel)
    if p.interiorColor then SetVehicleInteriorColour(vehicle, p.interiorColor) end
    if p.dashboardColor then SetVehicleDashboardColour(vehicle, p.dashboardColor) end
    local neon, smoke, xenon = rgb(p.neonColor), rgb(p.tyreSmokeColor), rgb(p.xenonColor)
    if neon then SetVehicleNeonLightsColour(vehicle, neon[1], neon[2], neon[3]) end
    if smoke then SetVehicleTyreSmokeColor(vehicle, smoke[1], smoke[2], smoke[3]) end
    if xenon then
        SetVehicleXenonLightsCustomColor(vehicle, xenon[1], xenon[2], xenon[3])
    elseif type(p.xenonColor) == 'number' then
        SetVehicleXenonLightsColor(vehicle, p.xenonColor)
    end
end

local function damage(vehicle, p)
    if p.bodyHealth then SetVehicleBodyHealth(vehicle, p.bodyHealth + 0.0) end
    if p.engineHealth then SetVehicleEngineHealth(vehicle, p.engineHealth + 0.0) end
    if p.tankHealth then SetVehiclePetrolTankHealth(vehicle, p.tankHealth + 0.0) end
    if p.fuelLevel then SetVehicleFuelLevel(vehicle, p.fuelLevel + 0.0) end
    if p.oilLevel then SetVehicleOilLevel(vehicle, p.oilLevel + 0.0) end
    if p.dirtLevel then SetVehicleDirtLevel(vehicle, p.dirtLevel + 0.0) end
    for i, health in pairs(p.tireHealth or {}) do SetVehicleWheelHealth(vehicle, Util.int(i), health + 0.0) end
    for i, burst in pairs(p.tireBurstState or p.tyreBurst or {}) do
        if isOn(burst) then SetVehicleTyreBurst(vehicle, Util.int(i), isOn((p.tireBurstCompletely or {})[i]), 1000.0) end
    end
    for i, whole in pairs(p.windowStatus or {}) do
        if whole == false then SmashVehicleWindow(vehicle, Util.int(i)) end
    end
    for i, broken in pairs(p.doorStatus or p.doorsBroken or {}) do
        if isOn(broken) then SetVehicleDoorBroken(vehicle, Util.int(i), true) end
    end
end

--- Put them on a vehicle. Only what is in the table changes.
function Props.set(vehicle, p)
    if type(p) ~= 'table' or not DoesEntityExist(vehicle) then return false end
    SetVehicleModKit(vehicle, 0)
    if p.wheels then SetVehicleWheelType(vehicle, p.wheels) end
    if p.plate then SetVehicleNumberPlateText(vehicle, p.plate) end
    if p.plateIndex then SetVehicleNumberPlateTextIndex(vehicle, p.plateIndex) end
    colours(vehicle, p)
    for name, id in pairs(MODS) do
        if type(p[name]) == 'number' then
            local tyres = id == 23 and p.modCustomTiresF or id == 24 and p.modCustomTiresR
            SetVehicleMod(vehicle, id, p[name], isOn(tyres))
        end
    end
    for name, id in pairs(OTHER) do
        if type(p[name]) == 'number' then SetVehicleMod(vehicle, id, p[name], false) end
    end
    for name, id in pairs(TOGGLES) do
        if p[name] ~= nil then ToggleVehicleMod(vehicle, id, isOn(p[name])) end
    end
    if p.modLivery then
        SetVehicleMod(vehicle, 48, p.modLivery, false)
        SetVehicleLivery(vehicle, p.modLivery)
    end
    if p.liveryRoof then SetVehicleRoofLivery(vehicle, p.liveryRoof) end
    if p.windowTint then SetVehicleWindowTint(vehicle, p.windowTint) end
    if p.wheelSize and p.wheelSize > 0 then SetVehicleWheelSize(vehicle, p.wheelSize + 0.0) end
    if p.wheelWidth and p.wheelWidth > 0 then SetVehicleWheelWidth(vehicle, p.wheelWidth + 0.0) end
    for i, on in pairs(p.neonEnabled or {}) do SetVehicleNeonLightEnabled(vehicle, Util.int(i) - 1, isOn(on)) end
    for i, on in pairs(p.extras or {}) do SetVehicleExtra(vehicle, Util.int(i), not isOn(on)) end
    damage(vehicle, p)
    return true
end

RegisterNetEvent(Bridge.NAME .. ':props', function(netId, props)
    CreateThread(function()
        for _ = 1, 100 do
            if NetworkDoesEntityExistWithNetworkId(netId) then
                local vehicle = NetworkGetEntityFromNetworkId(netId)
                if DoesEntityExist(vehicle) then return Props.set(vehicle, props) end
            end
            Wait(50)
        end
    end)
end)
