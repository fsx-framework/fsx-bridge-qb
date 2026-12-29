-- SPDX-License-Identifier: Apache-2.0
-- What scripts on the player's side ask of other QB resources: police,
-- jail, clothing, mail, the sky, vehicle keys and fuel (qb/server/near.lua).

local running = {}

local function free(name)
    if running[name] == nil then running[name] = Bridge.isRunning(name) end
    return not running[name]
end
for _, event in ipairs({ 'onClientResourceStart', 'onClientResourceStop' }) do
    AddEventHandler(event, function() running = {} end)
end

local function answer(name, list)
    for fn, impl in pairs(list) do
        AddEventHandler(('__cfx_export_%s_%s'):format(name, fn), function(set)
            if free(name) then set(impl) end
        end)
    end
end

--- An event of another script or of the server, while `owner` does not run.
local function on(name, owner, fn)
    RegisterNetEvent(name, function(...)
        if free(owner) then fn(...) end
    end)
end

local F = QBCore.Functions

-- ------------------------------------------------------------ police and jail

local BLIPS = { police = 161, ambulance = 153 }

--- A call for people on duty, when no dispatch script takes it.
RegisterNetEvent(Bridge.NAME .. ':alert', function(call)
    Screen.notify(call.text, 'warning', 8000)
    local blip = AddBlipForCoord(call.x + 0.0, call.y + 0.0, call.z + 0.0)
    SetBlipSprite(blip, BLIPS[call.service] or 161)
    SetBlipColour(blip, 1)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Util.cut(call.text, 60))
    EndTextCommandSetBlipName(blip)
    SetTimeout(60000, function() RemoveBlip(blip) end)
end)

on('qb-phone:client:addPoliceAlert', 'qb-phone', function(call)
    local job = QBCore.PlayerData and QBCore.PlayerData.job
    if type(call) ~= 'table' or not job or job.type ~= 'leo' or not job.onduty then return end
    Screen.notify(call.description or call.title or '', 'warning', 8000, call.description and call.title or nil)
end)

answer('qb-policejob', { IsHandcuffed = function() return LocalPlayer.state['fsx:cuffed'] == true end })

on('prison:client:Enter', 'qb-prison', function(minutes) TriggerServerEvent(Bridge.NAME .. ':jail', tonumber(minutes)) end)

-- ------------------------------------------------------------ clothing

local PIECES = { pants = 4, arms = 3, ['t-shirt'] = 8, vest = 9, torso2 = 11, shoes = 6, bag = 5, decals = 10, accessory = 7, mask = 1 }
local PROPS = { hat = 0, glass = 1, ear = 2 }

local own -- what the player wore before the first outfit of a script

local function keepOwn(ped)
    local model = GetEntityModel(ped)
    if own and own.model == model then return end
    own = { model = model, pieces = {}, props = {} }
    for _, part in pairs(PIECES) do
        own.pieces[part] = { GetPedDrawableVariation(ped, part), GetPedTextureVariation(ped, part), GetPedPaletteVariation(ped, part) }
    end
    for _, prop in pairs(PROPS) do
        own.props[prop] = { GetPedPropIndex(ped, prop), GetPedPropTextureIndex(ped, prop) }
    end
end

local function putOnOwn(ped)
    local was = own
    own = nil
    if not was or was.model ~= GetEntityModel(ped) then return end
    for part, v in pairs(was.pieces) do SetPedComponentVariation(ped, part, v[1], v[2], v[3]) end
    for prop, v in pairs(was.props) do
        if v[1] >= 0 then SetPedPropIndex(ped, prop, v[1], math.max(v[2], 0), true) else ClearPedProp(ped, prop) end
    end
end
AddEventHandler('QBCore:Client:OnPlayerUnload', function() own = nil end)

--- Clothes on top of the look: nothing of it is saved.
on('qb-clothing:client:loadOutfit', 'qb-clothing', function(outfit)
    local data = type(outfit) == 'table' and outfit.outfitData
    if type(data) == 'string' then data = json.decode(data) end
    if type(data) ~= 'table' then return end
    local ped = PlayerPedId()
    keepOwn(ped)
    for name, piece in pairs(data) do
        local item, texture = Util.int(piece.item), Util.int(piece.texture) or 0
        if PIECES[name] and item then
            SetPedComponentVariation(ped, PIECES[name], math.max(item, 0), texture, 0)
        elseif PROPS[name] and item and item > 0 then
            SetPedPropIndex(ped, PROPS[name], item, texture, true)
        elseif PROPS[name] then
            ClearPedProp(ped, PROPS[name])
        end
    end
end)

on('qb-clothing:client:openOutfitMenu', 'qb-clothing', function() TriggerServerEvent(Bridge.NAME .. ':wardrobe') end)
on('qb-clothing:client:openMenu', 'qb-clothing', function() TriggerServerEvent(Bridge.NAME .. ':editor') end)
answer('qb-clothing', {
    reloadSkin = function() TriggerServerEvent('qb-clothes:loadPlayerSkin') end,
    IsCreatingCharacter = function() return GetResourceState('fsx_appearance') == 'started' and exports.fsx_appearance:isOpen() == true end,
})

RegisterNetEvent(Bridge.NAME .. ':look', function(look)
    putOnOwn(PlayerPedId()) -- the saved look may hold no clothes
    if look and GetResourceState('fsx_appearance') == 'started' then exports.fsx_appearance:setPedAppearance(PlayerPedId(), look) end
end)

-- ------------------------------------------------------------ mail

RegisterNetEvent(Bridge.NAME .. ':mail', function(m)
    if not m.event then return Screen.notify(m.message, 'info', 10000, m.subject ~= '' and m.subject or m.sender) end
    CreateThread(function()
        local choice = exports.fsx_lib:alertDialog({
            header = m.subject ~= '' and m.subject or m.sender, content = m.message, centered = true, cancel = true,
            labels = { confirm = L('mail_accept'), cancel = L('mail_later') },
        })
        if choice == 'confirm' then TriggerEvent(m.event, m.data) end
    end)
end)

-- ------------------------------------------------------------ the sky inside

on('qb-weathersync:client:DisableSync', 'qb-weathersync', function() TriggerEvent('fsx:setSky', { weather = 'CLEAR', hour = 18, minute = 0 }) end)
on('qb-weathersync:client:EnableSync', 'qb-weathersync', function() TriggerEvent('fsx:setSky', false) end)

-- ------------------------------------------------------------ animations

-- Packages with animations listen to this event themselves.
local EMOTES = { 'dpemotes', 'rpemotes', 'rpemotes-reborn', 'scully_emotemenu' }

RegisterNetEvent('animations:client:EmoteCommandStart', function(args)
    for _, name in ipairs(EMOTES) do
        if not free(name) then return end
    end
    local name = type(args) == 'table' and args[1] or args
    if type(name) == 'string' and name:match('^[%w_]+$') then ExecuteCommand('e ' .. name) end
end)

-- ------------------------------------------------------------ keys

local KEYS = 'qb-vehiclekeys'
local AGE = 3000 -- ms an answer is good
local known = {} -- plate -> { has, at }

on('qb-vehiclekeys:client:AddKeys', KEYS, function(plate) known[plate] = { has = true, at = GetGameTimer() } end)
on('qb-vehiclekeys:client:RemoveKeys', KEYS, function(plate) known[plate] = nil end)

local function hasKeys(plate)
    plate = type(plate) == 'string' and Shared.Trim(plate) or nil
    if not plate then return false end
    local mine = known[plate]
    if mine and (GetGameTimer() - mine.at < AGE or not coroutine.isyieldable()) then return mine.has end
    if not coroutine.isyieldable() then
        CreateThread(function() hasKeys(plate) end)
        return false
    end
    known[plate] = { has = Callbacks.await(Bridge.NAME .. ':hasKeys', plate) == true, at = GetGameTimer() }
    return known[plate].has
end
answer(KEYS, { HasKeys = hasKeys, addNoLockVehicles = function() end, removeNoLockVehicles = function() end })

on('vehiclekeys:client:SetOwner', KEYS, function(plate)
    plate = type(plate) == 'string' and Shared.Trim(plate) or nil
    for _, vehicle in ipairs(plate and GetGamePool('CVehicle') or {}) do
        if F.GetPlate(vehicle) == plate and NetworkGetEntityIsNetworked(vehicle) then
            return TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', NetworkGetNetworkIdFromEntity(vehicle), plate)
        end
    end
end)
on('qb-vehiclekeys:client:GiveKeys', KEYS, function(id)
    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if vehicle == 0 then vehicle = World.closest(GetGamePool('CVehicle')) end
    if vehicle ~= -1 and Util.int(id) then TriggerServerEvent('qb-vehiclekeys:server:GiveVehicleKeys', id, F.GetPlate(vehicle)) end
end)

-- ------------------------------------------------------------ what a HUD shows

local seen = { seatbelt = false, cruise = false }

local function show(values)
    if GetResourceState('fsx_hud') == 'started' then exports.fsx_hud:setVehicle(values) end
end

local hidden = false -- the HUD, while the player is down

local function onDown(data)
    local meta = data and data.metadata or {}
    local down = Config.HideHudWhenDown and (meta.isdead == true or meta.inlaststand == true)
    if down == hidden or GetResourceState('fsx_hud') ~= 'started' then return end
    hidden = down
    exports.fsx_hud:setVisible(not down)
end

AddEventHandler('QBCore:Player:SetPlayerData', onDown)
AddEventHandler('QBCore:Client:OnPlayerUnload', function() onDown() end)
AddEventHandler('onClientResourceStart', function(name)
    if name ~= 'fsx_hud' then return end
    hidden = false
    onDown(QBCore.PlayerData)
end)

-- Newer scripts send the state, older ones only that it changed.
local function switch(key, now)
    if type(now) == 'boolean' then seen[key] = now else seen[key] = not seen[key] end
    return seen[key]
end

RegisterNetEvent('seatbelt:client:ToggleSeatbelt', function(now)
    if switch('seatbelt', now) then show({ seatbelt = true }) else show({ seatbelt = false, harness = false }) end
end)
RegisterNetEvent('seatbelt:client:ToggleCruise', function(now) show({ cruise = switch('cruise', now) }) end)
RegisterNetEvent('hud:client:UpdateHarness', function(left) show({ harness = (tonumber(left) or 0) > 0 }) end)
RegisterNetEvent('hud:client:UpdateNitrous', function(level) show({ nitro = (tonumber(level) or 0) + 0.0 }) end)

-- ------------------------------------------------------------ fuel

local fuel = {}

function fuel.GetFuel(vehicle)
    if not DoesEntityExist(vehicle or 0) then return 0 end
    return Entity(vehicle).state['fsx:fuel'] or GetVehicleFuelLevel(vehicle)
end

function fuel.SetFuel(vehicle, level)
    level = tonumber(level)
    if not level or not DoesEntityExist(vehicle or 0) then return end
    SetVehicleFuelLevel(vehicle, math.max(0, math.min(100, level)) + 0.0)
    if NetworkGetEntityIsNetworked(vehicle) then TriggerServerEvent(Bridge.NAME .. ':fuel', NetworkGetNetworkIdFromEntity(vehicle), level) end
end

for _, name in ipairs({ 'LegacyFuel', 'qb-fuel', 'ps-fuel', 'lj-fuel', 'cdn-fuel' }) do answer(name, fuel) end
