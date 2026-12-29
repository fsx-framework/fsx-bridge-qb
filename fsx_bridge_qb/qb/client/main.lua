-- SPDX-License-Identifier: Apache-2.0
-- exports['qb-core'] on the player's side, and the events scripts send.

local F = QBCore.Functions

local function coreObject(filters)
    Catalog.wait()
    if type(filters) ~= 'table' then return QBCore end
    local out = {}
    for _, key in ipairs(filters) do out[key] = QBCore[key] end
    return out
end

-- a text without a side, or with a word that is none, is on the left
local SIDES = { right = 'right', top = 'top' }
local function prompt(text, side) Screen.prompt(text, SIDES[side] or 'left') end

local core = {
    GetCoreObject = coreObject, name = function() return Bridge.NAME end,
    DrawText = prompt, ChangeText = prompt, HideText = Screen.hidePrompt, KeyPressed = Screen.hidePrompt,
    GetShared = function(name, key)
        Catalog.wait()
        local t = name and Shared[name]
        if name == nil then return Shared end
        return key ~= nil and type(t) == 'table' and t[key] or t
    end,
}
for name, fn in pairs(F) do core[name] = core[name] or fn end
Bridge.answer('qb-core', core)
exports('GetCoreObject', coreObject)
-- how scripts of the first versions got it
AddEventHandler('QBCore:GetObject', function(cb)
    if Util.isFunction(cb) then cb(coreObject()) end
end)

RegisterNetEvent('QBCore:Notify', F.Notify)
RegisterNetEvent('qb-core:client:DrawText', prompt)
RegisterNetEvent('qb-core:client:ChangeText', prompt)
RegisterNetEvent('qb-core:client:HideText', Screen.hidePrompt)
RegisterNetEvent('qb-core:client:KeyPressed', Screen.hidePrompt)

Catalog.load()

-- What the resource baseevents says of vehicles, back from the server.
RegisterNetEvent(Bridge.NAME .. ':vehicle', function(what, vehicle, seat, model)
    if what == 'Aborted' then return TriggerEvent('QBCore:Client:AbortVehicleEntering') end
    if not DoesEntityExist(vehicle or 0) then return end
    TriggerEvent('QBCore:Client:VehicleInfo', { event = what, vehicle = vehicle, seat = seat, name = model })
    local plate = F.GetPlate(vehicle)
    TriggerEvent(('QBCore:Client:%sVehicle'):format(what), {
        vehicle = vehicle, seat = seat, name = model, plate = plate,
        driver = GetPedInVehicleSeat(vehicle, -1), inseat = GetPedInVehicleSeat(vehicle, seat),
        haskeys = exports['qb-vehiclekeys']:HasKeys(plate) == true,
    })
end)

Bridge.hello()
