-- SPDX-License-Identifier: Apache-2.0
-- Items: giving, taking and their details.
-- Every function that changes something waits for the core and returns
-- true, or false and the reason.

--- The definition in fsx.toml, or nil. A script that asks for one that is
--- missing is told once.
function Items.def(name)
    local id = Items.id(name)
    local def = id and Catalog.items[id]
    if not def and id and Catalog.ready then
        Bridge.warn('item|' .. id, ('%s uses the item "%s", which is not in fsx.toml.'):format(Bridge.caller(), tostring(name)))
    end
    return def
end

--- How many a script means, or nil.
function Items.amount(v)
    if v == nil then return 1 end
    v = Util.int(Util.round(v))
    return v and v > 0 and v or nil
end
local amountOf = Items.amount

--- How many more of an item a bag or a container can take, by weight and by slots.
function Items.room(st, def)
    local limit, room, used = def.unique and 1 or (def.stackLimit or 1), 0, 0
    for _, stack in pairs(st.stacks) do
        used = used + 1
        if stack.itemId == def.id and not def.unique then room = room + limit - stack.quantity end
    end
    local free = math.max(0, (st.massLimit or 0) - Players.mass(st))
    return def.massG > 0 and free // def.massG or math.maxinteger, math.max(0, room + ((st.slotLimit or 0) - used) * limit)
end

--- Whether `amount` more fit in a bag or a container, else false and what
--- is missing.
function Items.fits(st, def, amount)
    amount = amountOf(amount)
    if not def or not amount then return false end
    local byWeight, bySlots = Items.room(st, def)
    if byWeight < amount then return false, 'weight' end
    if bySlots < amount then return false, 'slots' end
    return true
end

function Items.canCarry(st, name, amount) return Items.fits(st, Items.def(name), amount) end

local AT_ONCE, UNIQUE_AT_ONCE = 100, 16 -- the most that the core moves in one call

--- Run `call(part)` until `amount` is done. When one is refused, `back`
--- undoes the ones before it, in the same way. Returns the last receipt, or
--- nil and the error.
function Items.inSteps(def, amount, call, back)
    local step, done = def.unique and UNIQUE_AT_ONCE or AT_ONCE, 0
    local receipt, err
    while done < amount do
        local part = math.min(step, amount - done)
        receipt, err = call(part)
        if not receipt then
            if done > 0 and back then Items.inSteps(def, done, back) end
            return nil, err
        end
        done = done + part
    end
    return receipt
end

--- Whether the core takes `amount` in one call.
function Items.oneCall(def, amount) return amount <= (def.unique and UNIQUE_AT_ONCE or AT_ONCE) end

--- A framework's files may add what every new item of a kind has:
--- `fn(def, info)` returns the details.
Items.fresh = nil

--- A script gave details to an item that is not unique: they are lost.
function Items.stacks(def)
    Bridge.missing.unique[def.id] = true
    Bridge.warn('unique|' .. def.id, ('%s gives "%s" with details. Set unique = true and stack_limit = 1 for it in fsx.toml, or they are not kept.'):format(Bridge.caller(), Items.name(def.id)))
end

--- Bridge.commit of a change of this bag. The notice about it may come
--- before the receipt (Players: bagChanged).
local function commit(st, call)
    st.changing = (st.changing or 0) + 1
    local ok, receipt, err = pcall(Bridge.commit, st.actor, call)
    st.changing = st.changing - 1
    if not ok then error(receipt, 0) end
    return receipt, err
end

--- `amount` of an item came into the bag, which held `before` (slot ->
--- amount of that item): put it where the script wants it, if that slot is
--- free or holds the same.
local function place(st, def, amount, slot, before)
    local from
    for s, stack in pairs(st.stacks) do
        if stack.itemId == def.id and stack.quantity - (before[s] or 0) == amount then from = s end
    end
    local there = st.stacks[slot]
    if not from or from == slot or slot > (st.slotLimit or 0) or there and (def.unique or there.itemId ~= def.id) then return end
    local receipt = commit(st, function(id)
        return FSX.inventory.move(st.actor, {
            fromSlot = from, toSlot = slot, itemId = def.id, quantity = amount, expectedVersion = st.bagVersion,
            instanceId = st.stacks[from].instanceId,
        }, id)
    end)
    if receipt then Players.readBag(st) end
end

--- One call that gives items, and one that takes them from anywhere in the
--- bag. The copy of the bag has it when they return.
local function give(st, def, amount, details, reason)
    local receipt, err = commit(st, function(id)
        return FSX.inventory.grant(st.actor, { itemId = def.id, quantity = amount, reason = reason, metadata = details }, id)
    end)
    if receipt and not Bag.gave(st, def, receipt.result) then Players.readBag(st) end
    return receipt, err
end

local function take(st, def, amount, details, reason)
    local receipt, err = commit(st, function(id)
        return FSX.inventory.takeItem(st.actor, { itemId = def.id, quantity = amount, reason = reason, metadata = details }, id)
    end)
    if receipt and not Bag.took(st, receipt.result) then Players.readBag(st) end
    return receipt, err
end

function Items.add(st, name, amount, info, reason, slot)
    local def = Items.def(name)
    amount = amountOf(amount)
    if not def or not amount or not Players.isCurrent(st) then return false, 'invalid_item' end
    if not Bridge.canWait('the call that gives an item') then return false, 'not_waiting' end
    if Items.fresh then info = Items.fresh(def, info) end
    if not def.unique and type(info) == 'table' and next(info) then Items.stacks(def) end
    if not Items.oneCall(def, amount) then
        Players.readBag(st)
        if not Items.fits(st, def, amount) then return false, 'inventory_full' end
    end
    local why, details = Bridge.reason(reason), def.unique and Items.details(info, def.id) or nil
    local before = {}
    slot = Util.int(slot)
    if slot and slot > 0 then
        for s, stack in pairs(st.stacks) do before[s] = stack.itemId == def.id and stack.quantity or nil end
    end
    local receipt, err = Items.inSteps(def, amount, function(part)
        return give(st, def, part, details, why)
    end, function(part)
        return take(st, def, part, details, 'undo')
    end)
    if not receipt then
        Players.readBag(st)
        Bridge.explain('giving items', err, def.id)
        return false, err and err.code == 'NO_CAPACITY' and 'inventory_full' or 'refused', err and err.code
    end
    if slot and slot > 0 then place(st, def, amount, slot, before) end
    return true, receipt.result
end

local function stackAt(st, slot, id)
    local stack = st.stacks[slot]
    return stack and stack.itemId == id and stack or nil
end

--- What is left in a slot when the calls that wait are done.
local function left(st, stack)
    local held = st.held.slots[stack.slot]
    return stack.quantity - (held and held.id == stack.itemId and held.amount or 0)
end

--- Run `call(gone)` while `amount` of the item counts as gone: a second
--- event in the same moment cannot spend it again. `gone(n)` says that the
--- copy of the bag is without `n` of them now.
local function holding(st, id, slot, amount, call)
    local left = amount
    Players.hold(st, id, slot, amount)
    local ok, receipt, err = pcall(call, function(n)
        left = left - n
        Players.hold(st, id, slot, -n)
    end)
    if not ok or not receipt then Players.readBag(st) end
    if left > 0 then Players.hold(st, id, slot, -left) end
    if not ok then error(receipt, 0) end
    return receipt, err
end

--- Take from one slot. Returns the receipt, or nil and the error; nil and
--- nil when the slot does not hold it.
local function fromSlot(st, def, amount, slot, why, filter)
    local err
    for _ = 1, 3 do
        local stack = stackAt(st, slot, def.id)
        if not stack or left(st, stack) < amount or not Items.matches(stack, filter) then return nil, nil end
        local input = { slot = slot, itemId = def.id, quantity = amount, expectedVersion = st.bagVersion, reason = why, instanceId = stack.instanceId }
        local receipt
        receipt, err = holding(st, def.id, slot, amount, function(gone)
            local taken, problem = commit(st, function(id) return FSX.inventory.take(st.actor, input, id) end)
            if taken then
                if not Bag.took(st, taken.result) then Players.readBag(st) end
                gone(amount)
            end
            return taken, problem
        end)
        if receipt or not err or err.code ~= 'STATE_CHANGED' then return receipt, err end
    end
    return nil, err
end

--- Whether the details hold everything in `filter`.
function Items.matches(stack, filter)
    if filter == nil then return true end
    local info = Items.info(stack.metadata, stack.itemId)
    if type(filter) == 'string' then return info.type == filter end
    if type(filter) ~= 'table' then return true end
    for k, v in pairs(filter) do
        if not Util.same(info[k], v) then return false end
    end
    return true
end

--- The slots that hold the same unique item as `slot`, with the same
--- details, that one first.
function Items.alike(st, slot)
    local one, out = st.stacks[slot], { slot }
    for _, s in ipairs(Players.slots(st)) do
        local stack = st.stacks[s]
        if s ~= slot and stack.itemId == one.itemId and Util.same(stack.metadata or {}, one.metadata or {}) then out[#out + 1] = s end
    end
    return out
end

--- Take `amount` of the same unique item as in `slot`, which QB has in one
--- slot when they were given together.
local function takeAlike(st, def, amount, slot, why, filter)
    local stack = stackAt(st, slot, def.id)
    local slots = stack and Items.matches(stack, filter) and Items.alike(st, slot) or {}
    if #slots < amount then return false, 'not_enough_items' end
    for i = 1, amount do
        local receipt, err = fromSlot(st, def, 1, slots[i], why)
        if not receipt then
            if i > 1 then Items.inSteps(def, i - 1, function(part) return give(st, def, part, stack.metadata, 'undo') end) end
            Bridge.explain('taking items', err)
            return false, 'refused'
        end
    end
    return true
end

--- Take them from this slot, as the copy of the bag has it.
local function fromHere(st, def, amount, slot, why, filter)
    if def.unique and amount > 1 then return takeAlike(st, def, amount, slot, why, filter) end
    local receipt, err = fromSlot(st, def, amount, slot, why, filter)
    if receipt then return true end
    if not err or err.code == 'STATE_CHANGED' then return false, 'not_enough_items' end
    Bridge.explain('taking items', err)
    return false, 'refused'
end

--- Whether the core, which goes from the first slot on, takes all of them
--- from `slot`.
local function isFirst(st, def, slot, amount)
    if def.unique then return false end
    for _, s in ipairs(Players.slots(st)) do
        if st.stacks[s].itemId == def.id then return s == slot and st.stacks[s].quantity >= amount end
    end
    return false
end

--- Take items: from `slot` when it is given and holds them, else from
--- anywhere in the bag. All of them or none.
function Items.remove(st, name, amount, slot, reason, filter)
    local def = Items.def(name)
    amount, slot = amountOf(amount), Util.int(slot)
    if not def or not amount or not Players.isCurrent(st) then return false, 'invalid_item' end
    if not Bridge.canWait('the call that takes an item') then return false, 'not_waiting' end
    local why = Bridge.reason(reason)
    if slot and not isFirst(st, def, slot, amount) then
        local taken, problem = fromHere(st, def, amount, slot, why, filter)
        if not taken and problem == 'not_enough_items' then
            Players.readBag(st) -- the player may have moved it
            taken, problem = fromHere(st, def, amount, slot, why, filter)
        end
        if taken then return true end
        if problem ~= 'not_enough_items' or def.unique then return false, problem end
    end
    if Players.count(st, def.id) < amount then
        Players.readBag(st)
        if Players.count(st, def.id) < amount then return false, 'not_enough_items' end
    end
    local details = def.unique and Items.details(filter) or nil
    local receipt, err = holding(st, def.id, nil, amount, function(gone)
        return Items.inSteps(def, amount, function(part)
            local taken, problem = take(st, def, part, details, why)
            if taken then gone(part) end
            return taken, problem
        end, not def.unique and function(part) return give(st, def, part, nil, 'undo') end or nil)
    end)
    if not receipt then
        Bridge.explain('taking items', err)
        return false, 'not_enough_items'
    end
    return true
end

--- Give or take the difference so that the bag holds `amount`.
function Items.set(st, name, amount, info, reason)
    local def = Items.def(name)
    amount = Util.int(amount)
    if not def or not amount or amount < 0 then return false end
    if not Bridge.canWait('the call that sets an item') then return false end
    Players.readBag(st)
    local diff = amount - Players.count(st, def.id)
    if diff == 0 then return true end
    if diff > 0 then return Items.add(st, name, diff, info, reason) end
    return Items.remove(st, name, -diff, nil, reason)
end

--- The slot of the unique item with this number, or nil.
function Items.slotOf(st, instance)
    for slot, stack in pairs(st.stacks) do
        if stack.instanceId == instance then return slot end
    end
    return nil
end

--- Replace the details of the unique item in `slot`, or, with `instance`,
--- of that one wherever it is now.
function Items.setInfo(st, slot, info, instance)
    slot = Util.int(slot)
    if not slot or not Players.isCurrent(st) or not Bridge.canWait('the call that changes an item') then return false end
    local function find()
        if instance then slot = Items.slotOf(st, instance) end
        return slot and st.stacks[slot]
    end
    for try = 1, 3 do
        -- the copy first: the script's event loses its player while it waits
        local stack = try == 1 and find()
        if not stack then
            Players.readBag(st)
            stack = find()
        end
        if not stack then return false end
        if not stack.instanceId then
            Items.stacks(Catalog.items[stack.itemId] or { id = stack.itemId })
            return false
        end
        instance = stack.instanceId -- this one, also when the player moves it meanwhile
        local wanted = Items.details(info, stack.itemId) or {}
        if Util.same(wanted, stack.metadata or {}) then return true end
        local receipt, err = commit(st, function(id)
            return FSX.inventory.setMetadata(st.actor, {
                slot = slot, instanceId = stack.instanceId, metadata = wanted, expectedVersion = st.bagVersion,
            }, id)
        end)
        if receipt then
            if not Bag.detailed(st, receipt.result) then Players.readBag(st) end
            return true
        end
        if not err or err.code ~= 'STATE_CHANGED' then
            Bridge.explain('changing an item', err)
            return false
        end
    end
    return false
end

--- Take everything but the items named in `keep` (a name or a list).
function Items.clear(st, keep)
    if not Bridge.canWait('the call that empties a bag') then return false end
    local kept = {}
    for _, name in ipairs(type(keep) == 'table' and keep or { keep }) do kept[Items.id(name) or ''] = true end
    Players.readBag(st)
    local totals = {}
    for _, stack in pairs(st.stacks) do
        if not kept[stack.itemId] then totals[stack.itemId] = (totals[stack.itemId] or 0) + stack.quantity end
    end
    local all = true
    for id, amount in pairs(totals) do
        all = Items.remove(st, Items.name(id), amount, nil, 'clear') and all
    end
    return all
end

--- `{ [id] = amount }` of what a script asks for: a name, a list of names
--- or a table of name = amount.
function Items.wanted(items, amount)
    amount = Util.int(amount) or 1
    if type(items) == 'string' then return { [Items.id(items)] = amount } end
    local out = {}
    for k, v in pairs(type(items) == 'table' and items or {}) do
        if type(k) == 'number' then
            local id = Items.id(v)
            if id then out[id] = amount end
        else
            out[Items.id(k)] = Util.int(v) or amount
        end
    end
    return out
end

--- Whether the bag holds all of them.
function Items.has(st, items, amount)
    local any = false
    for id, n in pairs(Items.wanted(items, amount)) do
        any = true
        if Players.count(st, id) < n then return false end
    end
    return any
end
