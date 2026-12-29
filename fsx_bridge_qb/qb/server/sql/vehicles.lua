-- SPDX-License-Identifier: Apache-2.0
-- The table `player_vehicles`: the vehicles of the core, one row each.
-- `bridge_vehicles` says which row is which vehicle, and what of it was
-- written last. Columns that the core does not know (finance, distance,
-- status ...) are the scripts' own and stay as they write them.

local CORE = { 'citizenid', 'license', 'vehicle', 'hash', 'mods', 'plate', 'garage', 'state', 'fuel', 'engine', 'body' }

VehicleRows = { key = 'id', columns = { id = true } }
for _, name in ipairs(CORE) do VehicleRows.columns[name] = true end
Query.owned.player_vehicles, Mirror.tables.player_vehicles = true, VehicleRows

local waiting, any = {}, false -- vehicle ID -> true, or the vehicle when it is known already
local CARE = 8                 -- questions to the core at a time

function VehicleRows.touch(vehicleId, vehicle)
    waiting[vehicleId], any = vehicle or waiting[vehicleId] or true, true
end
function VehicleRows.stale() return any end

local function decode(text)
    local ok, value = pcall(json.decode, text or 'null')
    return ok and type(value) == 'table' and value or {}
end

-- ------------------------------------------------------------ garages and states

local OUT, IN, IMPOUND = 0, 1, 2
local strange = {} -- garages that fsx.toml does not have
local anyGarage    -- one that it has
VehicleRows.missing = {} -- garages for `setup` to write (qb/server/setup.lua)

--- The garage of a place in the core, which is one that fsx.toml has.
local function known(stored)
    local id = stored and stored:match('^garage:(.+)$')
    anyGarage = id or anyGarage
    return id
end

--- `state` and the garage of a place in the core.
local function place(stored)
    if stored == 'out' then return OUT end
    if stored == 'impound' then return IMPOUND end
    return IN, known(stored)
end

--- A garage that some vehicle was in, else the name that the core takes
--- when fsx.toml has no list.
local function aGarage()
    local stored = Db.run('scalar', "SELECT stored FROM bridge_vehicles WHERE stored LIKE 'garage:%' LIMIT 1")
    return stored and stored:match('^garage:(.+)$') or 'default'
end

--- The garage in fsx.toml for the name of a script: the one of
--- Config.Garages or the same.
local function garageOf(name)
    if type(name) ~= 'string' or name == '' then return nil end
    return Config.Garages[name] or name:lower():gsub('[^a-z0-9_]', '_'):sub(1, 32)
end

--- The garages to try for the name of a script: its own, else the one for
--- all others, else any.
local function garagesFor(name)
    local own = garageOf(name)
    if not anyGarage or strange[anyGarage] then anyGarage = aGarage() end
    local out = {}
    for _, id in ipairs({ own or anyGarage, Config.Garages.default or anyGarage, anyGarage }) do
        if not strange[id] then out[#out + 1] = id end
    end
    return out
end

-- ------------------------------------------------------------ core -> table

local owners = {} -- character ID -> citizen number, or false

local function citizenOf(characterId)
    local st = Players.byCharacter[characterId]
    if st then return Players.idFor(st) end
    if owners[characterId] == nil then
        local found = FSX.character.lookup({ characterId = characterId })
        owners[characterId] = found and found.numbers and found.numbers[Config.Numbers.citizen] or false
    end
    return owners[characterId] or nil
end

--- Ask the core for the vehicles of `ids`, some at a time.
local function fetch(ids)
    local out, at, running, done = {}, 0, 0, promise.new()
    if #ids == 0 then return out end
    local function more()
        at = at + 1
        local id = ids[at]
        if not id then
            running = running - 1
            if running == 0 then done:resolve(true) end
            return
        end
        FSX.vehicles.get({ vehicleId = id }, function(vehicle, err)
            if vehicle then out[id] = vehicle elseif err and err.code ~= 'NOT_FOUND' then out[id] = false end
            more()
        end)
    end
    running = math.min(CARE, #ids)
    for _ = 1, running do more() end
    Citizen.Await(done)
    return out
end

local function linksOf(ids)
    local out = {}
    if #ids == 0 then return out end
    local rows = Db.run('query', ('SELECT * FROM bridge_vehicles WHERE vehicle_id IN (%s)'):format(Db.marks(#ids)), ids) or {}
    for _, link in ipairs(rows) do out[link.vehicle_id] = link end
    return out
end

local TOGETHER = 64  -- links in one text
local many           -- while many rows change: links by row, and what to write at the end

local function saveLinks(list)
    for from = 1, #list, TOGETHER do
        local marks, values = {}, {}
        for i = from, math.min(from + TOGETHER - 1, #list) do
            marks[#marks + 1] = '(?, ?, ?, ?)'
            for _, v in ipairs(list[i]) do values[#values + 1] = v end
        end
        Db.run('query', ('INSERT INTO bridge_vehicles (vehicle_id, id, version, stored) VALUES %s ON DUPLICATE KEY UPDATE vehicle_id = VALUES(vehicle_id), id = VALUES(id), version = VALUES(version), stored = VALUES(stored)'):format(table.concat(marks, ', ')), values)
    end
end

local function remember(vehicleId, id, version, stored)
    local link = { vehicleId, id, tostring(version), stored }
    if many then many.new[#many.new + 1] = link else saveLinks({ link }) end
end

--- Rows are going to change together: their links are read and written at
--- once. `finish` ends that.
function VehicleRows.begin(rows)
    local ids, links = {}, {}
    for i, row in ipairs(rows) do ids[i] = row.id end
    for from = 1, #ids, TOGETHER do
        local part = table.move(ids, from, math.min(from + TOGETHER - 1, #ids), 1, {})
        for _, link in ipairs(Db.run('query', ('SELECT * FROM bridge_vehicles WHERE id IN (%s)'):format(Db.marks(#part)), part) or {}) do links[link.id] = link end
    end
    many = { links = links, new = {} }
end

function VehicleRows.finish()
    local list = many and many.new or {}
    many = nil
    saveLinks(list)
end

local function forget(vehicleId, link)
    if link then Db.run('query', 'DELETE FROM player_vehicles WHERE id = ?', { link.id }) end
    Db.run('query', 'DELETE FROM bridge_vehicles WHERE vehicle_id = ?', { vehicleId })
end

--- What the core knows of a vehicle, by column.
local function columns(v, row, stored)
    local citizenid = v.ownerKind ~= 'group' and citizenOf(v.owner) or nil
    local out = { citizenid = citizenid, vehicle = v.model, hash = tostring(GetHashKey(v.model)), plate = v.plate }
    if stored ~= v.stored then
        local state, garage = place(v.stored)
        if not row or Util.int(row.state) ~= state or state == IN and garagesFor(row.garage)[1] ~= garage then out.state, out.garage = state, garage end
    end
    local p, mods = v.props or {}, row and decode(row.mods) or {}
    out.mods = json.encode(VehicleProps.toScript(p, mods, v.model, v.plate))
    for _, name in ipairs({ 'fuel', 'engine', 'body' }) do
        local now = row and tonumber(row[name])
        if p[name] and (not now or math.floor(now + 0.5) ~= p[name]) then out[name] = p[name] end
    end
    return out, citizenid
end

--- Write one vehicle. The owner needs a row in `players` first: they get
--- it when they play.
local function write(v, link)
    local row = link and Db.run('single', 'SELECT * FROM player_vehicles WHERE id = ?', { link.id })
        or Db.run('single', 'SELECT * FROM player_vehicles WHERE plate = ?', { v.plate })
    local values, citizenid = columns(v, row, row and link and link.stored)
    local license
    if citizenid then
        license = Db.run('scalar', 'SELECT license FROM players WHERE citizenid = ?', { citizenid })
        if not license then return end
    elseif v.ownerKind ~= 'group' then
        return
    end
    values.license = license
    local names, list = {}, {}
    for name, value in pairs(values) do names[#names + 1], list[#list + 1] = name, value end
    if not citizenid and row then names[#names + 1] = 'citizenid' end -- of a group now: no value = NULL
    local id = row and row.id
    if id then
        if not citizenid then list[#names] = nil end
        local set = {}
        for i, name in ipairs(names) do set[i] = (name == 'citizenid' and not citizenid) and 'citizenid = NULL' or name .. ' = ?' end
        list[#list + 1] = id
        if Db.run('query', ('UPDATE player_vehicles SET %s WHERE id = ?'):format(table.concat(set, ', ')), list) == nil then return end
    else
        id = Db.run('insert', ('INSERT INTO player_vehicles (%s) VALUES (%s)'):format(table.concat(names, ', '), Db.marks(#names)), list)
        if not id then return end
    end
    remember(v.vehicleId, id, v.version, v.stored)
end

function VehicleRows.flush()
    if not any then return end
    local list, ids, ask = waiting, {}, {}
    waiting, any = {}, false
    for id, known in pairs(list) do
        ids[#ids + 1] = id
        if known == true then ask[#ask + 1] = id end
    end
    local links = linksOf(ids)
    local found = fetch(ask)
    for _, id in ipairs(ids) do
        local v, link = list[id], links[id]
        if v == true then v = found[id] end
        if v == nil or v and v.deregistered then
            forget(id, link)
        elseif v and not (link and (Util.int(link.version) or 0) >= (Util.int(v.version) or 0)) then
            write(v, link)
        end
    end
end

--- All vehicles of a character or a group.
function VehicleRows.look(input)
    local cursor
    repeat
        input.cursor = cursor
        local page, err = FSX.vehicles.listByOwner(input)
        if not page then return Bridge.explain('vehicles', err) end
        for _, v in ipairs(page.items or {}) do VehicleRows.touch(v.vehicleId, v) end
        cursor = page.nextCursor
    until not cursor
end

FSX.on('vehicle.changed', function(p)
    if type(p) ~= 'table' or not p.vehicleId then return end
    waiting[p.vehicleId], any = p.deregistered and { deregistered = true } or true, true
end)

-- ------------------------------------------------------------ table -> core

local WAITS = 'wait:' -- before the number of a row that the core gets later (VehicleRows.again)

--- The vehicle that has the plate and the owner of a row, or nil.
local function alike(row)
    local v = row.plate and FSX.vehicles.get({ plate = Util.trim(tostring(row.plate)):upper() })
    return v and not v.deregistered and v.ownerKind ~= 'group' and citizenOf(v.owner) == row.citizenid and v or nil
end

--- The vehicle of a row. One that moved here with its row has no link
--- until its owner plays: the plate and the owner tell it then.
local function now(row)
    local link
    if many then link = many.links[row.id] else link = Db.run('single', 'SELECT * FROM bridge_vehicles WHERE id = ?', { row.id }) end
    if link and link.vehicle_id:sub(1, #WAITS) == WAITS then return nil, link end
    if link then return FSX.vehicles.get({ vehicleId = link.vehicle_id }), link end
    return alike(row)
end

--- One change after the other, each with the version that the last one
--- left. Returns whether the core took it.
local function step(v, api, call, input)
    input.vehicleId, input.expectedVersion = v.vehicleId, v.version
    local receipt, err = Bridge.commit(nil, function(op) return call(input, op) end)
    if not receipt then
        Bridge.explain(api, err)
        return false, err and err.code
    end
    v.version = receipt.result and receipt.result.version or v.version
    v.stored = receipt.result and receipt.result.stored or v.stored
    return true
end

local function park(v, wanted)
    if wanted == v.stored then return true end
    return step(v, 'parking vehicles', function(input, op) return FSX.vehicles.setStored(nil, input, op) end, { stored = wanted })
end

--- The core did not take the garage `id`. It is one for `setup`, unless
--- Config.Garages.default takes the vehicles of `name`.
local function refuse(id, name)
    strange[id] = true
    local all = Config.Garages.default
    if id ~= all and (id ~= garageOf(name) or all and not Config.Garages[name]) then return end
    if id:find('^[a-z0-9_]+$') and #id <= 32 then VehicleRows.missing[id] = true end
    Bridge.warn('garage', ('Scripts park vehicles in garages that fsx.toml does not have. Type %s setup in the console for the lines to add (docs/configuration.md).'):format(Bridge.NAME))
end

-- fsx.toml may have them when the core starts again
AddEventHandler('onResourceStart', function(name)
    if name == 'fsx_core' then strange, VehicleRows.missing = {}, {} end
end)

--- A garage that fsx.toml does not have keeps its name in the table: the
--- core has the vehicle in another one, so that it is not out.
local function store(v, state, garage)
    if state == OUT then return park(v, 'out') end
    if state == IMPOUND then return park(v, 'impound') end
    for _, id in ipairs(garagesFor(garage)) do
        local ok, code = park(v, 'garage:' .. id)
        if ok then
            known('garage:' .. id)
            return true
        end
        if code ~= 'INVALID_ARGUMENT' then return false end
        refuse(id, garage)
    end
    return true
end

local function setProps(v, row)
    local p = VehicleProps.merge(decode(row.mods), v.props)
    for name, most in pairs({ fuel = 1000, engine = 1000, body = 1000 }) do
        local n = tonumber(row[name])
        if n then p[name] = math.floor(math.max(0, math.min(most, n)) + 0.5) end
    end
    if Util.same(p, v.props) then return true end
    return step(v, 'changing vehicles', function(input, op) return FSX.vehicles.setProps(nil, input, op) end, { props = p })
end

local function plateOf(text) return Util.trim(tostring(text)):upper() end

--- Put columns of a row back.
local function back(before, names)
    if #names == 0 then return end
    local set, values = {}, {}
    for _, name in ipairs(names) do
        if before[name] == nil then
            set[#set + 1] = name .. ' = NULL'
        else
            set[#set + 1], values[#values + 1] = name .. ' = ?', before[name]
        end
    end
    values[#values + 1] = before.id
    Db.run('query', ('UPDATE player_vehicles SET %s WHERE id = ?'):format(table.concat(set, ', ')), values)
end

function VehicleRows.changed(before, after, script)
    local function moved(...)
        for _, name in ipairs({ ... }) do
            if before[name] ~= after[name] then return true end
        end
        return false
    end
    if not moved(table.unpack(CORE)) then return true end
    local v, link = now(before)
    if not v then return true end -- a row of the scripts' own
    local restore = {}
    local function refused(...)
        for _, name in ipairs({ ... }) do restore[#restore + 1] = name end
    end
    if moved('vehicle', 'hash') then refused('vehicle', 'hash') end
    if moved('citizenid') then
        local to = after.citizenid and FSX.character.lookup({ kind = Config.Numbers.citizen, value = after.citizenid })
        if not to or not step(v, 'giving vehicles away', FSX.vehicles.transferAny, { toCharacterId = to.characterId, reason = 'script' }) then refused('citizenid', 'license') end
    end
    if moved('plate') and plateOf(after.plate) ~= v.plate then
        if step(v, 'changing plates', FSX.vehicles.setPlate, { plate = plateOf(after.plate) }) then v.plate = plateOf(after.plate) else refused('plate') end
    end
    if moved('state', 'garage') and (after.state ~= OUT or before.state ~= OUT) and not store(v, Util.int(after.state), after.garage) then refused('state', 'garage') end
    if moved('mods', 'fuel', 'engine', 'body') and not setProps(v, after) then refused('mods', 'fuel', 'engine', 'body') end
    back(before, restore)
    if link then
        remember(v.vehicleId, before.id, v.version, v.stored)
    else -- the first time: what else is different comes with the next read
        remember(v.vehicleId, before.id, '0', '')
        VehicleRows.touch(v.vehicleId)
    end
    if #restore > 0 then
        Bridge.warn(('%s|vehicles|%s'):format(script, restore[1]), ('%s changes %s in the table player_vehicles, which the core did not take.'):format(script, table.concat(restore, ', ')))
    end
    return #restore == 0
end

-- why the core does not take a vehicle now, and may take it in a while
local LATER = {
    BUDGET_EXCEEDED = true, OVERLOADED = true, UNAVAILABLE = true, NOT_READY = true, DEADLINE_EXCEEDED = true,
    OUTCOME_UNKNOWN = true, NO_RECEIPT = true, HISTORY_UNAVAILABLE = true,
}
local waits = true -- some may wait since the last time the bridge ran

--- The player has paid for the vehicle: its row stays, and the core gets
--- it later.
local function wait(row, script, code)
    waits = true
    remember(WAITS .. row.id, row.id, '0', '')
    Bridge.warn(('%s|vehicles|later'):format(script), ('%s gives somebody the vehicle "%s", which the core does not take now: %s. It gets it later.'):format(script, tostring(row.vehicle), code))
    return true
end

function VehicleRows.added(row, script)
    local to, away
    if row.citizenid then to, away = FSX.character.lookup({ kind = Config.Numbers.citizen, value = row.citizenid }) end
    if not to and away and LATER[away.code] then return wait(row, script, away.code) end
    if not to then return true end -- nobody's: a row of the scripts' own
    local state, plate = Util.int(row.state) or IN, plateOf(row.plate)
    local input = { characterId = to.characterId, model = tostring(row.vehicle):lower(), plate = plate }
    input.props = VehicleProps.toCore(decode(row.mods))
    if state == OUT then input.stored = 'out' elseif state == IMPOUND then input.stored = 'impound' end
    local receipt, err = Bridge.commit(nil, function(op) return FSX.vehicles.registerAny(input, op) end)
    if not receipt and err and LATER[err.code] then return wait(row, script, err.code) end
    if not receipt then
        Bridge.explain('vehicles of scripts', err, input.model)
        Bridge.warn(('%s|vehicles|add'):format(script), ('%s gives somebody the vehicle "%s", which the core did not take: %s.'):format(script, input.model, tostring(err and err.code)))
        return false
    end
    local v = receipt.result
    known(v.stored)
    if state == IN and row.garage then store(v, IN, row.garage) end
    remember(v.vehicleId, row.id, v.version, v.stored)
    return true
end

function VehicleRows.removed(row)
    local v, link = now(row)
    if v and not step(v, 'removing vehicles', FSX.vehicles.deregister, {}) then return false end
    if link then Db.run('query', 'DELETE FROM bridge_vehicles WHERE vehicle_id = ?', { link.vehicle_id }) end
    return true
end

--- Give the core the vehicles that wait, until it refuses one again.
function VehicleRows.again()
    if not waits then return end
    local list = Db.run('query', ("SELECT * FROM bridge_vehicles WHERE vehicle_id LIKE '%s%%' ORDER BY id"):format(WAITS)) or {}
    waits = false
    for _, link in ipairs(list) do
        if waits then return end
        local row = Db.run('single', 'SELECT * FROM player_vehicles WHERE id = ?', { link.id })
        local v = row and alike(row) -- it did take it, and the answer was lost
        if v then
            remember(v.vehicleId, row.id, v.version, v.stored)
        elseif not row or not VehicleRows.added(row, Bridge.NAME) then
            Db.run('query', 'DELETE FROM bridge_vehicles WHERE vehicle_id = ?', { link.vehicle_id })
        end
    end
end
