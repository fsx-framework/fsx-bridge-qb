-- SPDX-License-Identifier: Apache-2.0
-- The table `inventories`: what stashes and trunks hold, one row for each
-- that ever held something. What a script changes in it is done in the
-- core.

BoxRows = { key = 'id', columns = { id = true, identifier = true, items = true }, whole = true }
Query.owned.inventories, Mirror.tables.inventories = true, BoxRows

local names = {}              -- stash ID -> the name that scripts use
local waiting, any = {}, false -- name -> true
local known = {}              -- name -> the items a script last read or wrote, when players have moved some since

local function touch(name) waiting[name], any = true, true end

function BoxRows.stale() return any end

function Stores.made(id, name) names[id] = tostring(name) end

--- The rows that are there from an earlier run.
function BoxRows.open()
    for _, row in ipairs(Db.run('query', 'SELECT identifier FROM inventories') or {}) do
        if Boxes.find(row.identifier).kind == 'stash' then Stores.made(Stores.stashId(row.identifier), row.identifier) end
        touch(row.identifier)
    end
end

FSX.on('inventory.container', function(p)
    local at = p.container
    if not Mirror.ready or at.kind == 'drop' or at.kind == 'stash' and at.characterId then return end
    if at.kind == 'stash' then return touch(names[at.id] or at.id) end
    CreateThread(function()
        local v = FSX.vehicles.get({ vehicleId = at.id })
        if v then touch(at.part .. '-' .. v.plate) end
    end)
end)

local function items(box)
    local out = {}
    for slot, stack in pairs(box.stacks) do
        local it = Data.item(stack)
        out[#out + 1] = { name = it.name, amount = it.amount, info = it.info or {}, type = it.type, slot = slot }
    end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return #out > 0 and json.encode(out) or '[]'
end

--- A script has read all of it: what it writes next starts from there.
function BoxRows.seen() known = {} end

--- Before a script writes: keep what was there when scripts last looked.
local function remember(list)
    local all = {}
    for name in pairs(list) do
        if not known[name] then all[#all + 1] = name end
    end
    if #all == 0 then return end
    for _, row in ipairs(Db.run('query', ('SELECT identifier, items FROM inventories WHERE identifier IN (%s)'):format(Db.marks(#all)), all) or {}) do
        known[row.identifier] = row.items
    end
end

function BoxRows.flush(reading)
    if not any then return end
    local list = waiting
    waiting, any = {}, false
    if not reading then remember(list) end
    for name in pairs(list) do
        local box, err = Boxes.peek(name)
        if not box and err and err.code ~= 'INVALID_ARGUMENT' then touch(name) end -- there may be one: next time
        local text = box and items(box)
        if text == '[]' then
            Db.run('query', 'UPDATE inventories SET items = ? WHERE identifier = ?', { text, name })
        elseif text then
            Db.run('query', 'INSERT INTO inventories (identifier, items) VALUES (?, ?) ON DUPLICATE KEY UPDATE items = VALUES(items)', { name, text })
        end
    end
end

-- ------------------------------------------------------------ what a script changed

local function read(text)
    local ok, list = pcall(json.decode, text or '[]')
    return ok and type(list) == 'table' and list or nil
end

local function many(it) return tonumber(it.amount or it.count) or 1 end

--- Take from the lists `a` and `b` what both have.
local function cancel(a, b)
    for _, x in pairs(a) do
        for _, y in pairs(b) do
            if x.name == y.name and many(x) > 0 and many(y) > 0 and Util.same(x.info or {}, y.info or {}) then
                local both = math.min(many(x), many(y))
                x.amount, y.amount = many(x) - both, many(y) - both
            end
        end
    end
end

--- The list that a script writes, with what players took and put in since
--- it looked.
local function current(name, list, now)
    local base = known[name] and known[name] ~= now and next(list) and read(known[name])
    now = base and read(now)
    if not now then return list end
    cancel(base, now)
    cancel(base, list)
    local out = {}
    for _, from in ipairs({ list, now }) do
        for _, it in pairs(from) do
            if type(it) == 'table' and many(it) > 0 then out[#out + 1] = it end
        end
    end
    return out
end

local function fill(name, text, now)
    local list = read(text)
    if not list then return false end
    list = current(name, list, now)
    known[name] = text
    if not Boxes.peek(name) and not Stores.define(name) then return false end
    local all = Boxes.set(name, list, 'sql')
    touch(name)
    return all
end

function BoxRows.changed(before, after)
    if before.identifier ~= after.identifier then
        -- a trunk goes with its vehicle when the plate changes
        if Boxes.find(after.identifier).kind == 'vehicle' then return before.items == after.items or fill(after.identifier, after.items) end
        return fill(after.identifier, after.items) and Boxes.clear(before.identifier)
    end
    return before.items == after.items or fill(after.identifier, after.items, before.items)
end

function BoxRows.added(row) return fill(row.identifier, row.items) end

function BoxRows.removed(row) return Boxes.peek(row.identifier) == nil or Boxes.clear(row.identifier) end
