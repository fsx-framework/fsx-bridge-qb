-- SPDX-License-Identifier: Apache-2.0
-- What scripts do with the items of stashes, trunks and glove boxes. A
-- container is named as scripts name it: `trunk-<plate>`, `glovebox-<plate>`
-- or any other name for a stash that a script made.
-- Every function waits for the core.

Boxes = {}

local PARTS = { { '^trunk[-_ ]?(.+)$', 'trunk' }, { '^glovebox[-_ ]?(.+)$', 'glovebox' }, { '^glove[-_ ]?(.+)$', 'glovebox' } }

--- The container of a name: a part of a vehicle that the core knows, else
--- a stash.
function Boxes.find(name)
    name = tostring(name)
    for _, part in ipairs(PARTS) do
        local plate = name:match(part[1])
        local v = plate and FSX.vehicles.get({ plate = Util.trim(plate):upper() })
        if v and not v.deregistered then return { kind = 'vehicle', id = v.vehicleId, part = part[2], plate = v.plate } end
    end
    return { kind = 'stash', id = Stores.stashId(name) }
end

--- One look at a container, or nil and the error.
local function look(at)
    local box, cursor = { stacks = {}, at = at }, nil
    repeat
        local page, err = FSX.inventory.listContainer(at, cursor)
        if not page then return nil, err end
        box.slotLimit, box.massLimit = page.slotLimit, page.massLimitG
        for _, stack in ipairs(page.items or {}) do box.stacks[stack.slot] = stack end
        cursor = page.nextCursor
    until not cursor
    return box
end

--- As Boxes.read, without a word when there is none.
function Boxes.peek(name, at)
    at = at or Boxes.find(name)
    local box, err
    for _ = 1, 3 do -- it changed between two pages: from the start
        box, err = look(at)
        if box or not err or err.code ~= 'STALE_CURSOR' then break end
    end
    return box, err
end

--- What a container holds: `{ stacks = { [slot] = stack }, slotLimit,
--- massLimit }`, as Items.room reads a bag. Nil when there is none.
function Boxes.read(name, at)
    if not Bridge.canWait('the call that reads a stash') then return nil end
    local box, err = Boxes.peek(name, at)
    if not box then Boxes.trouble('reading stashes', err, name) end
    return box
end

--- Say why a container could not be used.
function Boxes.trouble(doing, err, name, id)
    if not err or err.code ~= 'INVALID_ARGUMENT' then return Bridge.explain(doing, err, id) end
    local script = Bridge.caller()
    Bridge.warn(script .. '|box|' .. tostring(name), ('%s uses the stash "%s", which no script has made.'):format(script, tostring(name)))
end

function Boxes.count(box, id)
    local n = 0
    for _, stack in pairs(box.stacks) do if stack.itemId == id then n = n + stack.quantity end end
    return n
end

function Boxes.canCarry(name, item, amount)
    local def, box = Items.def(item), Boxes.read(name)
    if not def or not box then return false end
    return Items.fits(box, def, amount)
end

function Boxes.add(name, item, amount, info, reason)
    local def = Items.def(item)
    amount = Items.amount(amount)
    if not def or not amount then return false, 'invalid_item' end
    if not Bridge.canWait('the call that fills a stash') then return false, 'not_waiting' end
    if Items.fresh then info = Items.fresh(def, info) end
    if not def.unique and type(info) == 'table' and next(info) then Items.stacks(def) end
    local at = Boxes.find(name)
    if not Items.oneCall(def, amount) then
        local box = Boxes.read(name, at)
        if not box then return false, 'invalid_inventory' end
        if not Items.fits(box, def, amount) then return false, 'inventory_full' end
    end
    local why, details = Bridge.reason(reason), def.unique and Items.details(info, def.id) or nil
    local ok, err = Items.inSteps(def, amount, function(part)
        return Bridge.commit(nil, function(id)
            return FSX.inventory.grantTo({ container = at, itemId = def.id, quantity = part, metadata = details, reason = why }, id)
        end)
    end, function(part)
        return Bridge.commit(nil, function(id)
            return FSX.inventory.takeFrom({ container = at, itemId = def.id, quantity = part, metadata = details, reason = 'undo' }, id)
        end)
    end)
    if ok then return true end
    Boxes.trouble('giving items', err, name, def.id)
    if err and err.code == 'INVALID_ARGUMENT' then return false, 'invalid_inventory' end
    return false, err and err.code == 'NO_CAPACITY' and 'inventory_full' or 'refused'
end

--- Take items: from `slot` when it is given, else from anywhere. All of
--- them or none.
function Boxes.remove(name, item, amount, slot, reason, filter, at)
    local def = Items.def(item)
    amount, slot = Items.amount(amount), Util.int(slot)
    if not def or not amount then return false, 'invalid_item' end
    if not Bridge.canWait('the call that empties a stash') then return false, 'not_waiting' end
    local box = Boxes.read(name, at)
    if not box then return false, 'invalid_inventory' end
    local stack = slot and box.stacks[slot]
    if slot and not (stack and stack.itemId == def.id and stack.quantity >= amount) then
        if def.unique then return false, 'not_enough_items' end
        slot = nil
    end
    if Boxes.count(box, def.id) < amount then return false, 'not_enough_items' end
    local why, details = Bridge.reason(reason), def.unique and Items.details(filter) or nil
    local ok, err = Items.inSteps(def, amount, function(part)
        return Bridge.commit(nil, function(id)
            return FSX.inventory.takeFrom({ container = box.at, itemId = def.id, quantity = part, slot = slot, metadata = details, reason = why }, id)
        end)
    end, not def.unique and function(part)
        return Bridge.commit(nil, function(id)
            return FSX.inventory.grantTo({ container = box.at, itemId = def.id, quantity = part, reason = 'undo' }, id)
        end)
    end or nil)
    if ok then return true end
    Bridge.explain('taking items', err)
    return false, 'not_enough_items'
end

--- Take out everything but the items named in `keep` (a name or a list).
function Boxes.clear(name, keep, at)
    local box = Boxes.read(name, at)
    if not box then return false end
    local kept, all = {}, true
    for _, item in ipairs(type(keep) == 'table' and keep or { keep }) do kept[Items.id(item) or ''] = true end
    for slot, stack in pairs(box.stacks) do
        if not kept[stack.itemId] then all = Boxes.remove(name, Items.name(stack.itemId), stack.quantity, slot, 'clear', nil, box.at) and all end
    end
    return all
end

--- Make the container hold `list` ({ name, amount, info }) and nothing
--- else. What stays the same is not touched.
function Boxes.set(name, list, reason)
    local box = Boxes.read(name)
    if not box then return false end
    local wanted, all = {}, true
    for _, it in pairs(list or {}) do
        local def = type(it) == 'table' and it.name and Items.def(it.name)
        if def then
            local entry = { def = def, amount = Items.amount(it.amount or it.count) or 1, info = it.info or it.metadata }
            if def.unique then entry.details = Items.details(entry.info, def.id) or {} end
            wanted[#wanted + 1] = entry
        end
    end
    for slot, stack in pairs(box.stacks) do
        local left = stack.quantity
        for _, w in ipairs(wanted) do
            if left > 0 and w.amount > 0 and w.def.id == stack.itemId and (not w.details or Util.same(w.details, stack.metadata or {})) then
                local same = math.min(left, w.amount)
                left, w.amount = left - same, w.amount - same
            end
        end
        if left > 0 then all = Boxes.remove(name, Items.name(stack.itemId), left, slot, reason) and all end
    end
    for _, w in ipairs(wanted) do
        if w.amount > 0 then all = Boxes.add(name, Items.name(w.def.id), w.amount, w.info, reason) and all end
    end
    return all
end
