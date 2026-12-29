-- SPDX-License-Identifier: Apache-2.0
-- QBCore.Functions on the player's side.

local F = QBCore.Functions

-- ------------------------------------------------------------ the player

function F.GetPlayerData(cb)
    if not cb then return QBCore.PlayerData end
    cb(QBCore.PlayerData)
end

function F.GetName()
    local c = QBCore.PlayerData.charinfo or {}
    return ('%s %s'):format(c.firstname or '', c.lastname or '')
end

function F.HasItem(items, amount)
    local held, any = {}, false
    for _, item in pairs(QBCore.PlayerData.items or {}) do held[item.name] = (held[item.name] or 0) + item.amount end
    amount = Util.int(amount) or 1
    if type(items) == 'string' then return (held[items] or held[items:lower()] or 0) >= amount end
    for k, v in pairs(type(items) == 'table' and items or {}) do
        local name, n = k, Util.int(v)
        if type(k) == 'number' then name, n = v, amount end
        any = true
        if (held[name] or 0) < (n or amount) then return false end
    end
    return any
end

function F.TriggerCallback(name, ...)
    if Util.isFunction((...)) then return Callbacks.ask(name, (...), select(2, ...)) end
    if not coroutine.isyieldable() then return Bridge.warn('wait|' .. tostring(name), ('the callback "%s" has to wait: call it in a thread or give it a function.'):format(tostring(name))) end
    return Callbacks.await(name, ...)
end

F.CreateClientCallback = Callbacks.add

-- ------------------------------------------------------------ screens

local ICONS = { police = 'shield', ambulance = 'medical' }

function F.Notify(text, kind, length, icon)
    icon = icon or ICONS[kind]
    if type(text) == 'table' then return Screen.notify(text.text or '', kind, length, text.caption, icon) end
    Screen.notify(text, kind, length, nil, icon)
end

--- `v` as { x, y, z } with each number through `fix`.
local function axes(v, fix)
    if v == nil then return nil end
    local function axis(i, name) return fix(tonumber(v[name] or v[i]) or 0.0) + 0.0 end
    return { x = axis(1, 'x'), y = axis(2, 'y'), z = axis(3, 'z') }
end

local FAR = 5.0 -- metres a prop may be from its bone in fsx_lib
local function near(n) return math.max(-FAR, math.min(FAR, n)) end
local function turn(n) return math.fmod(n, 360.0) end

local function prop(p)
    if type(p) ~= 'table' or not p.model then return nil end
    return { model = p.model, bone = p.bone, pos = axes(p.coords, near), rot = axes(p.rotation, turn), order = 0 }
end

--- What a bar with this `animation` does to the player at its end: 'all'
--- ends any pose, 'second' only what plays above another animation.
local function clears(animation)
    if type(animation) ~= 'table' then return nil end
    return (animation.task or animation.animDict and animation.anim) and 'second' or 'all'
end

--- A progress bar as QB describes one, and what it clears.
function ProgressSpec(label, duration, whileDead, canCancel, disable, animation, one, two)
    local what = clears(animation)
    disable, animation = disable or {}, animation or {}
    local anim
    if animation.task then
        anim = { scenario = animation.task }
    elseif animation.animDict and animation.anim then
        anim = { dict = animation.animDict, clip = animation.anim, flag = Util.int(animation.flags) or 1, blendIn = 3.0, blendOut = 3.0 }
    end
    local props = { prop(one), prop(two) }
    if not props[1] and props[2] then props = { props[2] } end
    return {
        label = Util.cut(Util.plain(label or ''), 60), duration = Util.int(Util.round(duration)) or 1000, useWhileDead = whileDead == true, canCancel = canCancel == true,
        disable = {
            move = disable.disableMovement == true, car = disable.disableCarMovement == true, mouse = disable.disableMouse == true, combat = disable.disableCombat == true,
        },
        anim = anim, prop = #props > 0 and props or nil, showWeapon = true,
    }, what
end

-- `held`: a script said that the player is busy (ToggleBusyness).
-- `clears`: what the last bar clears. A cancel without a bar does it again.
Bar = { held = false, clears = 'all' }

function Bar.clear()
    if Bar.clears == 'all' then
        ClearPedTasks(PlayerPedId())
    elseif Bar.clears == 'second' then
        ClearPedSecondaryTask(PlayerPedId())
    end
end

--- Run a bar: `start()` when it begins, `tick()` each frame and
--- `done(finished)` at the end. While the player is busy or down, nothing
--- happens and nothing is called.
function Bar.run(spec, what, done, start, tick)
    if Bar.held then return end
    local over, began = false, false
    began = Screen.progress(spec, function(finished)
        over = true
        if began then Bar.clear() end
        LocalPlayer.state:set('inv_busy', false, true)
        if done then done(finished) end
    end)
    if not began then return end
    Bar.clears = what
    LocalPlayer.state:set('inv_busy', true, true)
    if start then start() end
    if not tick then return end
    CreateThread(function()
        while not over do
            tick()
            Wait(0)
        end
    end)
end

function F.Progressbar(_, label, duration, whileDead, canCancel, disable, animation, one, two, finished, cancelled)
    local spec, what = ProgressSpec(label, duration, whileDead, canCancel, disable, animation, one, two)
    Bar.run(spec, what, function(done)
        local fn = done and finished or not done and cancelled
        if fn then fn() end
    end)
end

function F.DrawText(x, y, width, height, scale, r, g, b, a, text)
    SetTextFont(4)
    SetTextScale(scale + 0.0, scale + 0.0)
    SetTextColour(r, g, b, a)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(tostring(text))
    EndTextCommandDisplayText(x - width / 2, y - height / 2 + 0.005)
end

function F.DrawText3D(x, y, z, text)
    if type(x) ~= 'number' then x, y, z, text = x.x, x.y, x.z, y end
    World.text(x, y, z, text, nil, true)
end

-- ------------------------------------------------------------ near things

function F.GetCoords(entity)
    local c = GetEntityCoords(entity)
    return vector4(c.x, c.y, c.z, GetEntityHeading(entity))
end

function F.GetVehicles() return GetGamePool('CVehicle') end
function F.GetObjects() return GetGamePool('CObject') end
function F.GetPlayers() return GetActivePlayers() end

local function peds(ignore)
    local skip, out = { [PlayerPedId()] = true }, {}
    for _, ped in pairs(type(ignore) == 'table' and ignore or {}) do skip[ped] = true end
    for _, ped in ipairs(GetGamePool('CPed')) do
        if not skip[ped] and not IsPedAPlayer(ped) then out[#out + 1] = ped end
    end
    return out
end

F.GetPeds = peds
function F.GetClosestPed(coords, ignore) return World.closest(peds(ignore), coords) end
function F.GetClosestVehicle(coords) return World.closest(GetGamePool('CVehicle'), coords) end
function F.GetClosestObject(coords) return World.closest(GetGamePool('CObject'), coords) end
function F.GetClosestPlayer(coords) return World.closestPlayer(coords, 5.0) end

function F.GetPlayersFromCoords(coords, distance)
    local out = {}
    for i, p in ipairs(World.players(coords, distance, true)) do out[i] = p.id end
    return out
end

--- The entry of `list` that is nearest to the player, where it is and how
--- far. Entries are bone indexes, or tables with one as `id`.
function F.GetClosestBone(entity, list)
    local at, best, where, distance = GetEntityCoords(PlayerPedId()), nil, nil, nil
    for _, bone in pairs(list) do
        local index = type(bone) == 'table' and bone.id or bone
        if type(index) == 'string' then index = GetEntityBoneIndexByName(entity, index) end
        if index ~= -1 then
            local c = GetWorldPositionOfEntityBone(entity, index)
            local d = #(c - at)
            if not distance or d < distance then best, where, distance = bone, c, d end
        end
    end
    if best then return best, where, distance end
    best = { id = GetEntityBoneIndexByName(entity, 'bodyshell'), type = 'remains', name = 'bodyshell' }
    where = GetWorldPositionOfEntityBone(entity, best.id)
    return best, where, #(where - at)
end

function F.GetBoneDistance(entity, kind, bone)
    local index = kind == 1 and GetPedBoneIndex(entity, bone) or GetEntityBoneIndexByName(entity, bone)
    return #(GetWorldPositionOfEntityBone(entity, index) - GetEntityCoords(PlayerPedId()))
end

function F.SpawnClear(coords, radius)
    return #World.within(GetGamePool('CVehicle'), coords, radius or 2.0) == 0
end

-- ------------------------------------------------------------ vehicles

--- Waits until the vehicle is there; `cb(vehicle)` only then.
function F.SpawnVehicle(model, cb, coords, networked, into)
    local made = promise.new()
    World.vehicle(model, coords, networked ~= false, function(vehicle) made:resolve(vehicle or false) end, into)
    local vehicle = Citizen.Await(made)
    if vehicle and cb then cb(vehicle) end
end

F.DeleteVehicle, F.GetPlate, F.GetVehicleProperties, F.SetVehicleProperties = World.deleteVehicle, World.plate, Props.get, Props.set

function F.GetVehicleLabel(vehicle)
    if not vehicle or vehicle == 0 then return nil end
    return GetLabelText(GetDisplayNameFromVehicleModel(GetEntityModel(vehicle)))
end

-- ------------------------------------------------------------ files of the game

--- Each loads something, waits at most `timeout` ms (5000) and returns
--- whether it is there, and its name.
for name, fn in pairs({ LoadModel = World.model, RequestAnimDict = World.animDict, LoadAnimSet = World.animSet, LoadParticleDictionary = World.particles }) do
    F[name] = function(what, timeout) return fn(what, timeout or 5000) and true or false, what end
end

--- Play an animation and wait for its end, at most `duration` ms. Without a
--- duration it repeats, on the upper body only. Returns its length in
--- seconds, or a text that says why it does not play.
function F.PlayAnim(dict, name, upper, duration)
    if type(dict) ~= 'string' or type(name) ~= 'string' then return 'PlayAnim needs the names of a dictionary and an animation' end
    if not World.animDict(dict, 5000) then return ('there is no animation dictionary %s'):format(dict) end
    duration = Util.int(Util.round(duration)) or -1
    local flags = duration == -1 and 49 or upper and 16 or 0
    TaskPlayAnim(PlayerPedId(), dict, name, 8.0, 8.0, duration, flags, 0.0, true, true, true)
    Wait(10)
    local length = GetAnimDuration(dict, name)
    if length > 0 then Wait(math.floor(duration >= 0 and math.min(duration, length * 1000) or length * 1000)) end
    RemoveAnimDict(dict)
    return length > 0 and length or ('%s has no animation %s'):format(dict, name)
end

--- Degrees from one heading to another, the short way.
local function between(from, to) return (to - from + 180.0) % 360.0 - 180.0 end

--- Turn the player to an entity and wait for it, at most `timeout` ms (up to
--- 5000). `speed`: degrees a frame, up to 5. Returns a text if it cannot.
function F.LookAtEntity(entity, timeout, speed)
    if type(entity) ~= 'number' or not DoesEntityExist(entity) then return 'the entity does not exist' end
    if type(speed) ~= 'number' then return 'the speed must be a number' end
    speed = math.min(speed, 5.0)
    local ped, till = PlayerPedId(), GetGameTimer() + math.min(tonumber(timeout) or 5000, 5000)
    local from, to = GetEntityCoords(ped), GetEntityCoords(entity)
    local goal = GetHeadingFromVector_2d(to.x - from.x, to.y - from.y)
    while GetGameTimer() <= till do
        local heading = GetEntityHeading(ped)
        local left = between(heading, goal)
        if math.abs(left) < 2.0 then break end
        -- 2.5 degrees for half a turn, `speed` near the end
        local step = speed + (2.5 - speed) * (1.0 - math.abs(left) / 180.0)
        SetEntityHeading(ped, (heading + (left > 0 and step or -step)) % 360.0 + 0.0)
        Wait(0)
    end
    SetEntityHeading(ped, goal + 0.0)
end

function F.AttachProp(ped, model, bone, x, y, z, rx, ry, rz, vertex)
    local hash = World.model(model)
    if not hash then return nil end
    local c = GetEntityCoords(ped)
    local object = CreateObject(hash, c.x + 0.0, c.y + 0.0, c.z + 0.0, true, true, false)
    AttachEntityToEntity(object, ped, GetPedBoneIndex(ped, bone), x + 0.0, y + 0.0, z + 0.0, rx + 0.0, ry + 0.0, rz + 0.0, true, true, false, true, vertex and 0 or 2, true)
    SetModelAsNoLongerNeeded(hash)
    return object
end

local function particle(dict, scale, alpha, colour, duration, start)
    if not World.particles(dict) then return nil end
    UseParticleFxAsset(dict)
    if alpha then SetParticleFxNonLoopedAlpha(alpha + 0.0) end
    if colour then SetParticleFxNonLoopedColour(colour.r + 0.0, colour.g + 0.0, colour.b + 0.0) end
    local handle, looped = start((scale or 1.0) + 0.0)
    if looped then
        if alpha then SetParticleFxLoopedAlpha(handle, alpha + 0.0) end
        if colour then SetParticleFxLoopedColour(handle, colour.r + 0.0, colour.g + 0.0, colour.b + 0.0, false) end
        if duration then
            Wait(duration)
            StopParticleFxLooped(handle, false)
        end
    end
    return handle
end

function F.StartParticleAtCoord(dict, name, looped, coords, rot, scale, alpha, colour, duration)
    local c, r = World.at(coords), rot or vector3(0.0, 0.0, 0.0)
    return particle(dict, scale, alpha, colour, duration, function(size)
        if looped then return StartParticleFxLoopedAtCoord(name, c.x + 0.0, c.y + 0.0, c.z + 0.0, r.x + 0.0, r.y + 0.0, r.z + 0.0, size, false, false, false, false), true end
        return StartParticleFxNonLoopedAtCoord(name, c.x + 0.0, c.y + 0.0, c.z + 0.0, r.x + 0.0, r.y + 0.0, r.z + 0.0, size, false, false, false), false
    end)
end

function F.StartParticleOnEntity(dict, name, looped, entity, bone, offset, rot, scale, alpha, colour, evolution, duration)
    local o, r = offset or vector3(0.0, 0.0, 0.0), rot or vector3(0.0, 0.0, 0.0)
    local index = bone and (GetEntityType(entity) == 1 and GetPedBoneIndex(entity, bone) or GetEntityBoneIndexByName(entity, bone))
    return particle(dict, scale, alpha, colour, duration, function(size)
        if not looped and index then
            return StartParticleFxNonLoopedOnPedBone(name, entity, o.x + 0.0, o.y + 0.0, o.z + 0.0, r.x + 0.0, r.y + 0.0, r.z + 0.0, index, size, false, false, false), false
        elseif not looped then
            return StartParticleFxNonLoopedOnEntity(name, entity, o.x + 0.0, o.y + 0.0, o.z + 0.0, r.x + 0.0, r.y + 0.0, r.z + 0.0, size, false, false, false), false
        end
        local handle
        if index then
            handle = StartParticleFxLoopedOnEntityBone(name, entity, o.x + 0.0, o.y + 0.0, o.z + 0.0, r.x + 0.0, r.y + 0.0, r.z + 0.0, index, size, false, false, false)
        else
            handle = StartParticleFxLoopedOnEntity(name, entity, o.x + 0.0, o.y + 0.0, o.z + 0.0, r.x + 0.0, r.y + 0.0, r.z + 0.0, size, false, false, false)
        end
        if evolution then SetParticleFxLoopedEvolution(handle, evolution.name, evolution.amount + 0.0, false) end
        return handle, true
    end)
end

-- ------------------------------------------------------------ places

function F.GetStreetNametAtCoords(coords)
    local main, cross = World.street(coords)
    return { main = main, cross = cross }
end
F.GetStreetNameAtCoords = F.GetStreetNametAtCoords
F.GetZoneAtCoords = World.zone

local DIRECTIONS = { 'North', 'West', 'South', 'East' }
function F.GetCardinalDirection(entity)
    local heading = GetEntityHeading(entity and DoesEntityExist(entity) and entity or PlayerPedId())
    return DIRECTIONS[math.floor((heading + 45.0) % 360.0 / 90.0) + 1]
end

function F.GetCurrentTime()
    local hour, minute = GetClockHours(), GetClockMinutes()
    return { min = minute, hour = hour, ampm = hour >= 12 and 'PM' or 'AM', formattedMin = ('%02d'):format(minute), formattedHour = hour % 12 == 0 and 12 or hour % 12 }
end

function F.GetGroundZCoord(coords)
    if not coords then return nil end
    local found, z = GetGroundZFor_3dCoord(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0, false)
    return found and vector3(coords.x, coords.y, z) or coords
end

function F.GetGroundHash(entity)
    local c = GetEntityCoords(entity)
    local ray = StartShapeTestCapsule(c.x, c.y, c.z + 4.0, c.x, c.y, c.z - 2.0, 1.0, 1, entity, 7)
    local state, hit, at, normal, material, result = GetShapeTestResultIncludingMaterial(ray)
    return material, result, normal, at, hit, state
end

-- the first drawable of each sex that shows bare hands ends the list
function F.IsWearingGloves()
    local ped = PlayerPedId()
    local arms = GetPedDrawableVariation(ped, 3)
    return not Config.BareArms[GetEntityModel(ped) == GetHashKey('mp_m_freemode_01') and 'male' or 'female'][arms]
end

F.SetPlayerData = Bridge.refuse('QBCore.Functions.SetPlayerData', 'the server decides what a player has')
