-- SPDX-License-Identifier: Apache-2.0
-- Trunks and glove boxes of vehicles that the core does not know, such as
-- the van of a job: a script fills `trunk-<plate>`, which is a stash then.
-- Behind the vehicle the inventory key opens it, and scripts open the ones
-- of registered vehicles too.

--- So many at most; the oldest without a vehicle go first.
Trunks = { KEEP = 1000 }

local INVENTORY = 'fsx_inventory'
local REACH = 10.0   -- metres from the player to the vehicle a script opens
local STORE = 'trunks'

local made -- stash ID -> when a script made it
local sweeping = false

local function trim(plate) return Util.trim(tostring(plate or '')):upper() end

--- The part and the plate that a name means, or nil.
local function split(name)
    local part, plate = name:match('^(%a+)%-(.+)$')
    if part ~= 'trunk' and part ~= 'glovebox' then return nil end
    plate = trim(plate)
    if #plate == 0 or #plate > 8 then return nil end -- the game's longest plate
    return part, plate
end

--- `trunk-abc 123 ` and `trunk-ABC 123` are the same.
function Trunks.name(name)
    local part, plate = split(name)
    return part and part .. '-' .. plate or name
end

--- The vehicles in the world, by stash ID.
local function outside()
    local out = {}
    for _, entity in ipairs(GetAllVehicles()) do
        local plate = trim(GetVehicleNumberPlateText(entity))
        out[Stores.stashId('trunk-' .. plate)], out[Stores.stashId('glovebox-' .. plate)] = true, true
    end
    return out
end

--- Remove the oldest whose vehicle is gone.
local function sweep()
    local ids, there = {}, outside()
    for id in pairs(made) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b)
        if made[a] ~= made[b] then return made[a] < made[b] end
        return a < b
    end)
    local over = #ids - Trunks.KEEP
    for _, id in ipairs(ids) do
        if over <= 0 then break end
        if not there[id] then
            Boxes.clear(id, nil, { kind = 'stash', id = id })
            Bridge.commit(nil, function(op) return FSX.stash.remove({ stashId = id }, op) end)
            Stores.forget(id)
            made[id], over = nil, over - 1
        end
    end
    SetResourceKvp(STORE, json.encode(made))
end

--- A script made the stash `id` for `name`.
function Trunks.made(id, name)
    if not split(name) then return end
    if not made then made = json.decode(GetResourceKvpString(STORE) or '{}') or {} end
    made[id] = os.time()
    if sweeping then return end
    sweeping = true
    SetTimeout(5000, function()
        sweep()
        sweeping = false
    end)
end

--- Open the trunk or glove box of a vehicle near the player by its plate.
function Trunks.open(st, plate, part)
    plate = trim(plate)
    local me, best, near = GetEntityCoords(GetPlayerPed(st.source)), nil, REACH
    for _, entity in ipairs(GetAllVehicles()) do
        if trim(GetVehicleNumberPlateText(entity)) == plate then
            local c = GetEntityCoords(entity)
            local distance = math.sqrt((c.x - me.x) ^ 2 + (c.y - me.y) ^ 2 + (c.z - me.z) ^ 2)
            if distance < near then best, near = entity, distance end
        end
    end
    if not best then return false end
    local ok, opened = pcall(function() return exports[INVENTORY]:openVehicle(st.source, NetworkGetNetworkIdFromEntity(best), part) end)
    return ok and opened == true
end

--- What fsx_inventory asks behind a vehicle that is not registered.
local function find(vehicle)
    local name = vehicle.part .. '-' .. trim(vehicle.plate)
    local id = Stores.stashId(name)
    return Boxes.peek(name, { kind = 'stash', id = id }) and id or nil
end

local function offer()
    if GetResourceState(INVENTORY) ~= 'started' then return end
    pcall(function() exports[INVENTORY]:addVehicleStash(find) end) -- since fsx_inventory 0.2
end

AddEventHandler('onResourceStart', function(name)
    if name == INVENTORY or name == GetCurrentResourceName() then offer() end
end)
