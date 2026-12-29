-- SPDX-License-Identifier: Apache-2.0
-- qb-target for scripts, on fsx_target. The options are kept here as
-- qb-target keeps them, by label for each target, and fsx_target gets them.
-- Without `provide 'qb-target'` in the manifest the real one is used.

if not Bridge.standsFor('qb-target') then return end

local EYE = 'fsx_target'
local REACH = 7.0  -- metres, without a distance
local MOST = 32    -- options in one add of fsx_target

local function runs() return GetResourceState(EYE) == 'started' end

--- Call an export of fsx_target; nil while it does not run.
local function eye(fn, ...)
    if not runs() then return nil end
    local to = exports[EYE]
    return to[fn](to, ...)
end

--- The entries of a table that changes meanwhile.
local function still(t)
    local all = {}
    for k, v in pairs(t) do all[k] = v end
    return all
end

local asked = false

--- A script uses qb-target: say so in the console if nothing can show it.
local function needed()
    if asked then return end
    asked = true
    SetTimeout(10000, function()
        if not runs() then Bridge.warn('target', ('a script uses qb-target. Start %s, or qb-target before the bridge.'):format(EYE)) end
    end)
end

-- ------------------------------------------------------------ who may use an option

--- `want` is a name, 'all' or { name = lowest grade }.
local function isIn(want, group)
    if not group then return false end
    if type(want) ~= 'table' then return want == 'all' or want == group.name end
    local least = tonumber(want[group.name])
    return least ~= nil and group.grade.level >= least
end

local function isKind(want)
    local job = QBCore.PlayerData.job
    if not job then return false end
    if type(want) == 'table' then return want[job.type] and true or false end
    return want == 'all' or want == job.type
end

local function isPlayer(want)
    local id = QBCore.PlayerData.citizenid
    if type(want) == 'table' then return id ~= nil and want[id] and true or false end
    return want == id
end

-- in the order of qb-target: field, test, whether it must fail
local TESTS = {
    { 'job', function(v) return isIn(v, QBCore.PlayerData.job) end }, { 'excludejob', function(v) return isIn(v, QBCore.PlayerData.job) end, true },
    { 'jobType', isKind }, { 'excludejobType', isKind, true },
    { 'gang', function(v) return isIn(v, QBCore.PlayerData.gang) end }, { 'excludegang', function(v) return isIn(v, QBCore.PlayerData.gang) end, true },
    { 'item', function(v) return QBCore.Functions.HasItem(v) end }, { 'citizenid', isPlayer },
}

--- One function for all conditions of an option, or nil without any.
local function condition(data, view)
    local tests = {}
    for _, t in ipairs(TESTS) do
        if data[t[1]] then tests[#tests + 1] = t end
    end
    if #tests == 0 and not data.canInteract then return nil end
    return function(entity, distance)
        for _, t in ipairs(tests) do
            if t[2](data[t[1]]) == (t[3] == true) then return false end
        end
        if not data.canInteract then return true end
        return data.canInteract(entity or 0, distance, view) and true or false
    end
end

-- ------------------------------------------------------------ choosing one

--- The option without its functions, for events and canInteract.
local function values(data)
    local out = {}
    for k, v in pairs(data) do
        if not Util.isFunction(v) then out[k] = v end
    end
    return out
end

local SEND = {
    server = function(event, data) TriggerServerEvent(event, data) end,
    command = function(event) ExecuteCommand(event) end,
    qbcommand = function(event, data) TriggerServerEvent('QBCore:CallCommand', event, data) end,
    client = function(event, data) TriggerEvent(event, data) end,
}

local function choose(data, seen)
    local entity = seen.entity or 0
    if data.action then return data.action(entity) end
    if not data.event then return Bridge.warn('choice|' .. data.label, ('the target "%s" has no action and no event.'):format(data.label)) end
    local out = values(data)
    out.entity, out.coords = entity, seen.entity and GetEntityCoords(seen.entity) or seen.coords;
    (SEND[data.type] or SEND.client)(data.event, out)
end

-- ------------------------------------------------------------ spots

-- What has options: a model, an entity, a bone, a type or a zone.
-- { options = { [key] = data }, order = { key, ... }, adds, ids, owner? }.
-- Each of `adds` gives a list of options to fsx_target and returns the ID.
local spots = { model = {}, entity = {}, bone = {}, type = {}, zone = {} }
local dirty = nil -- spots that fsx_target has to hear about
local count = 0

--- An option in the words of fsx_target.
local function option(data, order)
    count = count + 1
    local label = Util.cut(Util.plain(data.label), 80)
    local icon = type(data.icon) == 'string' and #data.icon > 0 and #data.icon <= 256 and data.icon or nil
    local distance = tonumber(data.distance) or REACH
    return {
        name = 'qb' .. count, label = label ~= '' and label or '-', icon = icon, distance = distance > 0 and distance or 0.1,
        order = tonumber(data.num) or order, canInteract = condition(data, values(data)), onSelect = function(seen) choose(data, seen) end,
    }
end

--- The options of a spot in lists of at most MOST.
local function lists(spot)
    local out = {}
    for i, key in ipairs(spot.order) do
        local n = (i - 1) // MOST + 1
        out[n] = out[n] or {}
        out[n][#out[n] + 1] = option(spot.options[key], i)
    end
    return out
end

--- Bring fsx_target up to date with a spot.
local function push(spot)
    if not runs() then return end
    local n, all = 0, spot.gone and {} or lists(spot)
    for _, add in ipairs(spot.adds) do
        for _, list in ipairs(all) do
            n = n + 1
            local id = spot.ids[n]
            if not (id and eye('exists', id) and eye('replace', id, list)) then spot.ids[n] = add(list) or false end
        end
    end
    for i = #spot.ids, n + 1, -1 do
        if spot.ids[i] then eye('remove', spot.ids[i]) end
        spot.ids[i] = nil
    end
end

--- Push a spot at the end of this frame, with all that change until then.
local function changed(spot)
    needed()
    if dirty then
        dirty[spot] = true
        return
    end
    dirty = { [spot] = true }
    SetTimeout(0, function()
        local list = dirty
        dirty = nil
        for one in pairs(list) do push(one) end
    end)
end

local function newSpot(kind, key, adds)
    local spot = { kind = kind, key = key, options = {}, order = {}, adds = adds, ids = {} }
    spots[kind][key] = spot
    return spot
end

local function put(spot, key, data)
    if spot.options[key] == nil then spot.order[#spot.order + 1] = key end
    spot.options[key] = data
end

local function take(spot, key)
    if spot.options[key] == nil then return end
    spot.options[key] = nil
    for i, k in ipairs(spot.order) do
        if k == key then return table.remove(spot.order, i) end
    end
end

local function drop(spot)
    spots[spot.kind][spot.key] = nil
    spot.gone = true
    changed(spot)
end

--- The keys of a list or a map, in an order that stays.
local function keysOf(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    table.sort(out, function(a, b)
        if type(a) == 'number' and type(b) == 'number' then return a < b end
        return tostring(a) < tostring(b)
    end)
    return out
end

--- The options of `parameters` with the reach that counts, as { key, data }.
local function read(parameters)
    parameters = type(parameters) == 'table' and parameters or {}
    local reach, out = tonumber(parameters.distance) or REACH, {}
    local options = type(parameters.options) == 'table' and parameters.options or {}
    for _, key in ipairs(keysOf(options)) do
        local data = {}
        for k, v in pairs(options[key]) do data[k] = v end
        data.item, data.required_item = data.required_item or data.item, nil
        data.distance = math.min(tonumber(data.distance) or reach, reach)
        data.label = tostring(data.label or '-')
        out[#out + 1] = { key, data }
    end
    return out
end

local owners = setmetatable({}, { __mode = 'k' }) -- data -> the script that gave it

--- Add options to a spot by their labels: the same label takes its place.
local function addTo(spot, parameters)
    for _, o in ipairs(read(parameters)) do
        owners[o[2]] = Bridge.caller()
        put(spot, o[2].label, o[2])
    end
    changed(spot)
end

--- Remove the options with these labels, or all without any.
local function removeFrom(spot, labels)
    if not spot then return end
    if labels == nil then return drop(spot) end
    for _, label in pairs(type(labels) == 'table' and labels or { labels }) do take(spot, label) end
    if #spot.order == 0 then drop(spot) else changed(spot) end
end

--- `fn(v)` for a value, or for each in a table.
local function each(v, fn)
    for _, one in pairs(type(v) == 'table' and v or { v }) do fn(one) end
end

-- ------------------------------------------------------------ kinds of spots

local KINDS = {}

function KINDS.model(model)
    local key = (math.tointeger(model) or GetHashKey(tostring(model))) & 0xFFFFFFFF
    return key, function() return { function(list) return eye('addModel', key, list) end } end
end

--- Networked entities go by their network ID, which may also be given.
function KINDS.entity(entity)
    if (math.tointeger(entity) or 0) <= 0 then return entity, function() return { function() end } end end
    local here = DoesEntityExist(entity)
    local net = not here or NetworkGetEntityIsNetworked(entity)
    local key = here and net and NetworkGetNetworkIdFromEntity(entity) or entity
    return key, function()
        return { function(list)
            if net then return eye('addEntity', key, list) end
            return DoesEntityExist(entity) and eye('addLocalEntity', entity, list)
        end }
    end
end

function KINDS.bone(bone)
    return bone, function()
        return { function(list)
            for _, o in ipairs(list) do o.bones = { bone } end
            return eye('addGlobalVehicle', list)
        end }
    end
end

local GLOBAL = { [1] = 'addGlobalPed', [2] = 'addGlobalVehicle', [3] = 'addGlobalObject', player = 'addGlobalPlayer' }
function KINDS.type(kind)
    return kind, function() return { function(list) return eye(GLOBAL[kind], list) end } end
end

local function find(kind, what)
    return spots[kind][(KINDS[kind](what))]
end

local function adder(kind)
    return function(what, parameters)
        each(what, function(one)
            local key, adds = KINDS[kind](one)
            local spot = spots[kind][key]
            -- an entity that went: its number now belongs to another
            if spot and kind == 'entity' and spot.ids[1] and runs() and not eye('exists', spot.ids[1]) then spot = nil end
            addTo(spot or newSpot(kind, key, adds()), parameters)
        end)
    end
end

local function remover(kind)
    return function(what, labels)
        each(what, function(one) removeFrom(find(kind, one), labels) end)
    end
end

local function getter(kind)
    return function(what, label)
        local spot = find(kind, what)
        return spot and spot.options[label]
    end
end

local function setter(kind)
    return function(what, label, data)
        local spot = find(kind, what)
        if not spot or type(data) ~= 'table' then return end
        data.label = data.label or label
        owners[data] = Bridge.caller()
        put(spot, label, data)
        changed(spot)
    end
end

local out = {}
for name, kind in pairs({ TargetModel = 'model', TargetEntity = 'entity', TargetBone = 'bone', GlobalType = 'type' }) do
    out['Add' .. name], out['Remove' .. name] = adder(kind), remover(kind)
    out['Get' .. name .. 'Data'], out['Update' .. name .. 'Data'] = getter(kind), setter(kind)
end
for name, kind in pairs({ GlobalPed = 1, GlobalVehicle = 2, GlobalObject = 3, GlobalPlayer = 'player' }) do
    out['Add' .. name] = function(parameters) out.AddGlobalType(kind, parameters) end
    out['Remove' .. name] = function(labels) out.RemoveGlobalType(kind, labels) end
    out['Get' .. name .. 'Data'] = function(label) return out.GetGlobalTypeData(kind, label) end
    out['Update' .. name .. 'Data'] = function(label, data) out.UpdateGlobalTypeData(kind, label, data) end
end

-- ------------------------------------------------------------ zones

--- Without useZ, or minZ and maxZ, the height does not count.
local function circle(z)
    return 'addSphereZone', { coords = z.center, radius = z.radius, anyHeight = z.useZ ~= true }
end

local function box(z)
    return 'addBoxZone', {
        coords = z.center, size = { x = z.width, y = z.length, z = 2.0 }, rotation = z.heading or z.offsetRot, anyHeight = true, minZ = z.minZ, maxZ = z.maxZ,
    }
end

local function poly(z)
    return 'addPolyZone', { points = z.points, anyHeight = true, minZ = z.minZ, maxZ = z.maxZ }
end

local function shapeAdd(z)
    local fn, def = (z.radius and circle or z.length and box or poly)(z)
    def.debug = z.debugPoly == true
    return function(list)
        def.options = list
        return eye(fn, def)
    end
end

local function fill(spot, targetoptions)
    spot.options, spot.order, spot.owner = {}, {}, Bridge.caller()
    for _, o in ipairs(read(targetoptions)) do put(spot, o[1], o[2]) end
    spot.about.targetoptions = targetoptions
    changed(spot)
end

--- A zone in place of the one with its name. Returns what GetZoneData does.
local function addZone(name, about, adds, targetoptions)
    if name == nil then return false, 'a zone needs a name' end
    if spots.zone[name] then drop(spots.zone[name]) end
    local spot = newSpot('zone', name, adds)
    spot.about = about
    about.name = name
    fill(spot, targetoptions)
    return about
end

--- The zone's own fields with those of `more`.
local function about(fields, more)
    for k, v in pairs(type(more) == 'table' and more or {}) do
        if fields[k] == nil then fields[k] = v end
    end
    return fields
end

function out.AddCircleZone(name, center, radius, more, targetoptions)
    local z = about({ center = center, radius = radius }, more)
    return addZone(name, z, { shapeAdd(z) }, targetoptions)
end

function out.AddBoxZone(name, center, length, width, more, targetoptions)
    local z = about({ center = center, length = length, width = width }, more)
    return addZone(name, z, { shapeAdd(z) }, targetoptions)
end

function out.AddPolyZone(name, points, more, targetoptions)
    local z = about({ points = points }, more)
    return addZone(name, z, { shapeAdd(z) }, targetoptions)
end

function out.AddComboZone(zones, more, targetoptions)
    local adds = {}
    for _, z in ipairs(type(zones) == 'table' and zones or {}) do adds[#adds + 1] = shapeAdd(z) end
    return addZone(type(more) == 'table' and more.name or nil, about({ zones = zones }, more), adds, targetoptions)
end

--- The zone around an entity is the entity itself.
function out.AddEntityZone(name, entity, more, targetoptions)
    local _, adds = KINDS.entity(entity)
    return addZone(name, about({ entity = entity }, more), adds(), targetoptions)
end

function out.RemoveZone(name)
    if name ~= nil and spots.zone[name] then drop(spots.zone[name]) end
end

function out.GetZoneData(name) return name ~= nil and spots.zone[name] and spots.zone[name].about or nil end
function out.UpdateZoneData(name, data)
    if name ~= nil and spots.zone[name] and type(data) == 'table' then fill(spots.zone[name], data) end
end

-- ------------------------------------------------------------ the eye

function out.AllowTargeting(on) eye('disableTargeting', not on) end
function out.IsTargetActive() return eye('isActive') == true end
function out.IsTargetSuccess()
    local seen = eye('getTarget')
    return type(seen) == 'table' and seen.options > 0
end
function out.DisableTarget(force) if force then eye('close') end end
-- fsx_target fills the list by itself: these give and take the mouse
function out.EnableNUI() eye('setCursor', true) end
function out.DisableNUI() eye('setCursor', false) end
out.LeftTarget = out.DisableNUI

--- What the camera looks at, up to 16 metres away: the point, how far it is
--- from the player, the entity and its type.
function out.RaycastCamera(flag, from)
    local ped, at, turn = PlayerPedId(), GetFinalRenderedCamCoord(), GetFinalRenderedCamRot(2)
    local pitch, yaw = math.rad(turn.x), math.rad(turn.z)
    local flat = 16.0 * math.cos(pitch)
    local to = vector3(at.x - math.sin(yaw) * flat, at.y + math.cos(yaw) * flat, at.z + 16.0 * math.sin(pitch))
    local ray = StartShapeTestLosProbe(at.x, at.y, at.z, to.x, to.y, to.z, flag or -1, ped, 4)
    local state, _, hit, _, entity = GetShapeTestResult(ray)
    while state == 1 do
        Wait(0)
        state, _, hit, _, entity = GetShapeTestResult(ray)
    end
    if flag == 30 and entity and not HasEntityClearLosToEntity(entity, ped, 7) then entity = false end
    local kind = entity and entity ~= 0 and GetEntityType(entity) or 0
    if kind == 0 and entity and entity ~= 0 and GetEntityModel(entity) ~= 0 then kind = 3 end
    return hit, #((from or GetEntityCoords(ped)) - hit), entity, kind
end

--- The nearest of these bones that has options: its index, place and name.
function out.CheckBones(coords, entity, bones)
    local best, where, name, least
    for _, bone in pairs(bones) do
        local index = spots.bone[bone] and GetEntityBoneIndexByName(entity, bone) or -1
        if index ~= -1 then
            local at = GetWorldPositionOfEntityBone(entity, index)
            local far = #(coords - at)
            if not least or far < least then best, where, name, least = index, at, bone, far end
        end
    end
    if not best then return false end
    return best, where, name
end

--- Show these options for an entity while the player looks at it.
function out.CheckEntity(_, options, entity)
    if type(options) ~= 'table' or not next(options) or not out.IsTargetActive() then return end
    local _, adds = KINDS.entity(entity)
    local spot = { options = {}, order = {}, adds = adds(), ids = {} }
    for _, o in ipairs(read({ options = options })) do put(spot, o[1], o[2]) end
    push(spot)
    repeat
        Wait(100)
        local seen = eye('getTarget')
    until type(seen) ~= 'table' or seen.entity ~= entity
    spot.gone = true
    push(spot)
end

--- Outlines are drawn when the owner turned them on in fsx_target.
function out.DrawOutlineEntity(entity, on)
    if GetConvar(('fsx:%s:highlight.enabled'):format(EYE), 'false') ~= 'true' or IsEntityAPed(entity) then return end
    SetEntityDrawOutline(entity, on == true)
    SetEntityDrawOutlineColor(255, 255, 255, 255)
end

-- ------------------------------------------------------------ peds

local people, ready = {}, false -- what SpawnPed was given, by number

local function relations(ped, r)
    local group = GetHashKey(r.groupname)
    if not DoesRelationshipGroupExist(group) then AddRelationshipGroup(r.groupname) end
    SetPedRelationshipGroupHash(ped, group)
    if r.toplayer then SetRelationshipBetweenGroups(r.toplayer, group, GetHashKey('PLAYER')) end
    if r.toowngroup then SetRelationshipBetweenGroups(r.toowngroup, group, group) end
end

local function arm(ped, w)
    local hash = type(w.name) == 'string' and GetHashKey(w.name) or w.name
    if not IsWeaponValid(hash) then return end
    SetCanPedEquipWeapon(ped, hash, true)
    GiveWeaponToPed(ped, hash, Util.int(w.ammo) or 0, w.hidden == true, true)
    SetPedCurrentWeaponVisible(ped, not w.hidden, true, true, true)
end

local function behave(ped, data)
    if data.freeze then FreezeEntityPosition(ped, true) end
    if data.invincible then SetEntityInvincible(ped, true) end
    if data.blockevents then SetBlockingOfNonTemporaryEvents(ped, true) end
    if data.animDict and data.anim and World.animDict(data.animDict) then
        TaskPlayAnim(ped, data.animDict, data.anim, 8.0, 0.0, -1, Util.int(data.flag) or 1, 0.0, false, false, false)
    end
    if data.scenario then
        SetPedCanPlayAmbientAnims(ped, true)
        TaskStartScenarioInPlace(ped, data.scenario, 0, true)
    end
    if type(data.pedrelations) == 'table' and type(data.pedrelations.groupname) == 'string' then relations(ped, data.pedrelations) end
    if type(data.weapon) == 'table' then arm(ped, data.weapon) end
end

local function hasPed(person) return (person.data.currentpednumber or 0) ~= 0 end

--- Make the ped of a person, unless it is there or its model is not.
local function appear(person, mission)
    local data = person.data
    local hash = not hasPed(person) and not person.coming and World.model(data.model)
    local x, y, z, w = Util.point(data.coords)
    if not hash or not x or person.coming then return end
    person.coming = true
    if data.minusOne then z = z - 1.0 end
    local ped = CreatePed(0, hash, x + 0.0, y + 0.0, z + 0.0, w + 0.0, data.networked == true, mission)
    data.currentpednumber = ped
    behave(ped, data)
    SetModelAsNoLongerNeeded(hash)
    person.coming = nil
    if type(data.target) == 'table' then
        local kind, what = data.target.useModel and 'model' or 'entity', data.target.useModel and hash or ped
        local key, adds = KINDS[kind](what)
        local spot = spots[kind][key] or newSpot(kind, key, adds())
        for _, o in ipairs(read(data.target)) do
            owners[o[2]] = person.owner
            put(spot, o[2].label, o[2])
        end
        changed(spot)
    end
    if data.action then data.action(data) end
end

local function vanish(ped)
    if not ped or ped == 0 then return end
    if not DoesEntityExist(ped) then return end
    removeFrom(find('entity', ped))
    SetEntityAsMissionEntity(ped, true, true)
    DeletePed(ped)
end

local function remove(person)
    vanish(person.data.currentpednumber)
    person.data.currentpednumber = 0
end

--- One person or a list: at once with `spawnNow`, else with the character.
function out.SpawnPed(data)
    if type(data) ~= 'table' or not next(data) then return end
    local key, value = next(data)
    local owner = Bridge.caller()
    for _, one in pairs(type(value) == 'table' and type(key) ~= 'string' and data or { data }) do
        local person = { data = one, owner = owner }
        people[#people + 1] = person
        if one.spawnNow then appear(person, true) end
    end
end

--- A ped, or a list of them by their numbers in GetPeds.
function out.RemoveSpawnedPed(peds)
    each(peds, function(ped)
        for _, person in pairs(people) do
            if person.data.currentpednumber == ped then person.data.currentpednumber = 0 end
        end
        vanish(ped)
    end)
end

function out.DeletePeds()
    if not ready then return end
    ready = false
    for _, person in pairs(people) do remove(person) end
end

function out.GetPeds()
    local list = {}
    for i, person in pairs(people) do list[i] = person.data end
    return list
end

function out.UpdatePedsData(index, data)
    if index ~= nil and type(data) == 'table' then people[index] = { data = data, owner = Bridge.caller() } end
end

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    if ready or not next(people) then return end
    ready = true
    for _, person in pairs(still(people)) do CreateThread(function() appear(person, false) end) end
end)
AddEventHandler('QBCore:Client:OnPlayerUnload', out.DeletePeds)

-- ------------------------------------------------------------ resources that come and go

--- Take away what a script added.
local function forget(name)
    for _, person in pairs(people) do
        if person.owner == name then remove(person) end
    end
    local left = {}
    for i, person in pairs(people) do
        if person.owner ~= name then left[i] = person end
    end
    people = left
    for kind, all in pairs(spots) do
        for _, spot in pairs(still(all)) do
            if kind == 'zone' then
                if spot.owner == name then drop(spot) end
            else
                local labels = {}
                for label, data in pairs(spot.options) do
                    if owners[data] == name then labels[#labels + 1] = label end
                end
                if #labels > 0 then removeFrom(spot, labels) end
            end
        end
    end
end

AddEventHandler('onClientResourceStop', function(name)
    if name ~= EYE then return forget(name) end
    for _, all in pairs(spots) do
        for _, spot in pairs(all) do spot.ids = {} end
    end
end)

AddEventHandler('onClientResourceStart', function(name)
    if name ~= EYE then return end
    for _, all in pairs(spots) do
        for _, spot in pairs(still(all)) do
            spot.ids = {}
            changed(spot)
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= Bridge.NAME then return end
    for _, person in pairs(people) do remove(person) end
end)

Bridge.answer('qb-target', out)
