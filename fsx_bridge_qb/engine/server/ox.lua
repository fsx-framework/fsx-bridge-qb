-- SPDX-License-Identifier: Apache-2.0
-- exports.ox_inventory for scripts, on fsx_inventory. A real resource of
-- that name keeps its name.

Ox = { stashes = {}, shops = {} }
local O = {}

local MOST = 1000000000 -- how much money there is room for
local STAFF_ONLY = 'only the bag of a player who is here can change this way'

-- ------------------------------------------------------------ names and stacks

--- The name of an item as ox_inventory writes it: weapons in capitals.
function Ox.name(id)
    local name = Items.name(id)
    return name:find('^weapon_') and name:upper() or name
end

--- The type of money that a script means by an item of this name, or nil.
function Ox.moneyType(name)
    local moneyType = type(name) == 'string' and (Config.MoneyItems or {})[name:lower()]
    return moneyType and not Catalog.items[Items.id(name) or ''] and moneyType or nil
end

--- Money as an item: `count` of it.
local function coins(name, count)
    return { name = name:lower(), label = L('money'), count = count, weight = 0, slot = 0, stack = true, close = true, description = '', metadata = {} }
end

--- An item of fsx.toml as ox_inventory describes it.
function Ox.definition(def)
    if not def then return nil end
    return {
        name = Ox.name(def.id), label = def.label, weight = def.massG, stack = not def.unique, close = true, description = '',
        weapon = def.weapon ~= nil and def.weapon ~= false or nil, client = { image = Config.ItemImage and Config.ItemImage:format(def.id) or nil },
    }
end

function Ox.view(stack)
    local def, info = Catalog.items[stack.itemId], Items.info(stack.metadata, stack.itemId)
    return {
        name = Ox.name(stack.itemId), label = info.label or def and def.label or stack.label, slot = stack.slot, count = stack.quantity,
        weight = (def and def.massG or 0) * stack.quantity, stack = not (def and def.unique), close = true,
        description = info.description or '', metadata = info,
    }
end

local function idOf(inv)
    if type(inv) == 'table' then return inv.id or inv.source or inv.inventory end
    return inv
end

--- The player whose bag `inv` means, or nil.
function Ox.player(inv)
    inv = idOf(inv)
    return Util.source(inv) and Players.get(inv) or nil
end

--- The name of a stash: one that gives each character their own has the
--- character behind it.
local function stashOf(inv, owner)
    local id = tostring(idOf(inv))
    owner = type(inv) == 'table' and inv.owner or owner
    return type(owner) == 'string' and (Ox.stashes[id] or {}).owner == true and ('%s:%s'):format(id, owner) or id
end

--- The container that `inv` means, or nil for something else. One that
--- nobody has opened yet is empty, not missing.
local function boxOf(inv, owner)
    if type(idOf(inv)) ~= 'string' or Util.source(idOf(inv)) then return nil end
    local name, stash = stashOf(inv, owner), Ox.stashes[tostring(idOf(inv))]
    if stash and not Stores.define(name, { label = stash.label, slots = stash.slots, weight = stash.weight }) then return nil end
    return name
end

--- `{ [slot] = stack }` of a player or a stash, or nil.
local function stacks(inv, owner)
    local st = Ox.player(inv)
    if st then
        Players.freshen(st)
        return st.stacks, st
    end
    local name = boxOf(inv, owner)
    local box = name and Boxes.read(name)
    return box and box.stacks or nil
end

local function sorted(list)
    local slots = {}
    for slot in pairs(list) do slots[#slots + 1] = slot end
    table.sort(slots)
    return slots
end

local function filterOf(metadata)
    if type(metadata) == 'string' then return { type = metadata } end
    return type(metadata) == 'table' and next(metadata) and metadata or nil
end

--- The stacks of an item in slot order. `strict`: with exactly these
--- details.
local function find(inv, item, metadata, strict)
    local list, id, out = stacks(inv), Items.id(item), {}
    if not list then return nil end
    metadata = filterOf(metadata)
    local exact = strict and metadata and Items.details(metadata)
    for _, slot in ipairs(sorted(list)) do
        local stack = list[slot]
        local fits = stack.itemId == id and (not metadata or exact and Util.same(stack.metadata, exact) or not exact and Items.matches(stack, metadata))
        if fits then out[#out + 1] = stack end
    end
    return out
end

local function total(list)
    local n = 0
    for _, stack in ipairs(list or {}) do n = n + stack.quantity end
    return n
end

--- The player whose money `item` means, the type and how much there is.
local function purse(inv, item)
    local moneyType = Ox.moneyType(item)
    local st = moneyType and Ox.player(inv)
    if st then return st, moneyType, math.floor(Acts.amount(st, moneyType) or 0) end
end

local function count(inv, item, metadata, strict)
    local st, _, amount = purse(inv, item)
    return st and amount or total(find(inv, item, metadata, strict))
end

local function notHere(call)
    local script = Bridge.caller()
    Bridge.warn(script .. '|ox|' .. call, ('%s calls ox_inventory:%s for a stash: %s.'):format(script, call, STAFF_ONLY))
    return false, 'invalid_inventory'
end

-- ------------------------------------------------------------ giving and taking

function O.AddItem(inv, item, count, metadata, _, cb)
    local st = Ox.player(inv)
    local ok, response
    if st and Ox.moneyType(item) then
        local _, moneyType, has = purse(inv, item)
        local amount = Items.amount(count)
        ok = amount ~= nil and Acts.addMoney(st, moneyType, amount, 'script')
        response = ok and coins(item, has + amount) or 'invalid_count'
    elseif st then
        ok, response = Items.add(st, item, count, filterOf(metadata), 'script')
        if ok then
            local list = find(st.source, item, nil)
            response = list[#list] and Ox.view(list[#list]) or nil
        end
    else
        local name = boxOf(inv)
        if not name then ok, response = false, 'invalid_inventory' else ok, response = Boxes.add(name, item, count, filterOf(metadata), 'script') end
    end
    if Util.isFunction(cb) then return cb(ok, response) end
    return ok, response
end

function O.RemoveItem(inv, item, count, metadata, slot)
    local st = Ox.player(inv)
    if not st then
        local name = boxOf(inv)
        if not name then return false, 'invalid_inventory' end
        return Boxes.remove(name, item, count, slot, 'script', filterOf(metadata))
    end
    local moneyType, amount = Ox.moneyType(item), Items.amount(count)
    if moneyType then
        if amount and Acts.removeMoney(st, moneyType, amount, 'script') then return true end
        return false, amount and 'not_enough_items' or 'invalid_count'
    end
    return Items.remove(st, item, count, slot, 'script', filterOf(metadata))
end

function O.SetItem(inv, item, count, metadata)
    local st = Ox.player(inv)
    if not st then
        local name, id = boxOf(inv), Items.id(item)
        local box = name and Boxes.read(name)
        if not box then return false, 'invalid_inventory' end
        local diff = (Util.int(count) or 0) - Boxes.count(box, id)
        if diff == 0 then return true end
        if diff > 0 then return Boxes.add(name, item, diff, filterOf(metadata), 'script') end
        return Boxes.remove(name, item, -diff, nil, 'script')
    end
    local moneyType = Ox.moneyType(item)
    if moneyType then return Acts.setMoney(st, moneyType, count, 'script') end
    return Items.set(st, item, count, filterOf(metadata), 'script')
end

function O.ClearInventory(inv, keep)
    local st = Ox.player(inv)
    if not st then
        local name = boxOf(inv)
        if not name then return false, 'invalid_inventory' end
        return Boxes.clear(name, keep)
    end
    return Items.clear(st, keep)
end

function O.SetMetadata(inv, slot, metadata)
    local st = Ox.player(inv)
    if not st then return notHere('SetMetadata') end
    return Items.setInfo(st, slot, filterOf(metadata) or {})
end

function O.SetDurability(inv, slot, durability)
    local st = Ox.player(inv)
    if not st then return notHere('SetDurability') end
    local stack = st.stacks[Util.int(slot) or -1]
    if not stack then return false end
    local info = Items.info(stack.metadata, stack.itemId)
    info.durability = tonumber(durability)
    return Items.setInfo(st, slot, info)
end

-- ------------------------------------------------------------ reading

function O.Items(name)
    if Ox.moneyType(name) then return coins(name) end
    if name ~= nil then return Ox.definition(Catalog.items[Items.id(name) or '']) end
    local out = {}
    for _, def in pairs(Catalog.items) do
        local it = Ox.definition(def)
        out[it.name] = it
    end
    return out
end
O.ItemList = O.Items

--- 'count' or 'slots' of one item or of a list of them.
function O.Search(inv, search, items, metadata)
    if not items then return false end
    local one = type(items) == 'string' or #items == 1
    local out = {}
    for _, item in ipairs(type(items) == 'table' and items or { items }) do
        local st, _, amount = purse(inv, item)
        local list = st and {} or find(inv, item, metadata)
        if not list then return false end
        if search == 'count' or search == 2 then
            out[item] = amount or total(list)
        else
            local views = { amount and amount > 0 and coins(item, amount) or nil }
            for i, stack in ipairs(list) do views[i] = Ox.view(stack) end
            out[item] = views
        end
        if one then return out[item] end
    end
    return next(out) and out or false
end

local function strictly(strict) return strict ~= false end

function O.GetItemCount(inv, item, metadata, strict) return count(inv, item, metadata, strictly(strict)) end

function O.GetItem(inv, item, metadata, countOnly)
    local st, _, amount = purse(inv, item)
    if st then return countOnly and amount or coins(item, amount) end
    local def = Catalog.items[Items.id(item) or '']
    if not def then return nil end
    local n = total(find(inv, item, metadata, true))
    if countOnly then return n end
    local out = Ox.definition(def)
    out.count = n
    return out
end

function O.GetSlot(inv, slot)
    local list, st = stacks(inv)
    if st and coroutine.isyieldable() and GetGameTimer() - (st.readAt or 0) > 250 then
        Players.readBag(st)
        list = st.stacks
    end
    local stack = list and list[Util.int(slot) or -1]
    return stack and Ox.view(stack) or nil
end

function O.GetSlotsWithItem(inv, item, metadata, strict)
    local out = {}
    for i, stack in ipairs(find(inv, item, metadata, strictly(strict)) or {}) do out[i] = Ox.view(stack) end
    return out
end

function O.GetSlotIdsWithItem(inv, item, metadata, strict)
    local out = {}
    for i, stack in ipairs(find(inv, item, metadata, strictly(strict)) or {}) do out[i] = stack.slot end
    return out
end

function O.GetSlotWithItem(inv, item, metadata, strict) return O.GetSlotsWithItem(inv, item, metadata, strict)[1] end
function O.GetSlotIdWithItem(inv, item, metadata, strict) return O.GetSlotIdsWithItem(inv, item, metadata, strict)[1] end

--- { [slot] = count }, the sum and how many slots are empty.
function O.GetItemSlots(inv, item, metadata, strict)
    local list, st = stacks(inv)
    if not list then return nil end
    local out, sum = {}, 0
    for _, stack in ipairs(find(inv, item, metadata, strictly(strict))) do
        out[stack.slot], sum = stack.quantity, sum + stack.quantity
    end
    return out, sum, math.max(0, (st and st.slotLimit or Config.Stash.slots) - #sorted(list))
end

function O.GetEmptySlot(inv)
    local st = Ox.player(inv)
    for slot = 1, st and st.slotLimit or 0 do
        if not st.stacks[slot] then return slot end
    end
    return nil
end

function O.GetSlotForItem(inv, item, metadata)
    local def = Catalog.items[Items.id(item) or '']
    if def and not def.unique then
        for _, stack in ipairs(find(inv, item, metadata) or {}) do
            if stack.quantity < (def.stackLimit or 1) then return stack.slot end
        end
    end
    return O.GetEmptySlot(inv)
end

function O.GetInventoryItems(inv, owner)
    local list, out = stacks(inv, owner), {}
    if not list then return nil end
    for slot, stack in pairs(list) do out[slot] = Ox.view(stack) end
    return out
end

function O.GetInventory(inv, owner)
    local list, st = stacks(inv, owner)
    if not list then return false end
    local items, weight = {}, 0
    for slot, stack in pairs(list) do
        items[slot] = Ox.view(stack)
        weight = weight + items[slot].weight
    end
    local stash = not st and Ox.stashes[idOf(inv)] or {}
    return {
        id = st and st.source or idOf(inv), type = st and 'player' or 'stash', label = st and GetPlayerName(st.source) or stash.label, items = items, weight = weight,
        slots = st and st.slotLimit or stash.slots, maxWeight = st and st.massLimit or stash.weight, owner = st and Players.idFor(st) or nil, open = false,
    }
end
O.Inventory = O.GetInventory

--- The unique item or the weapon that the player holds.
function O.GetCurrentWeapon(inv)
    local st = Ox.player(inv)
    if not st then return nil end
    local hash = GetSelectedPedWeapon(GetPlayerPed(st.source)) & 0xFFFFFFFF
    for _, slot in ipairs(Players.slots(st)) do
        local def = Catalog.items[st.stacks[slot].itemId]
        if def and def.weapon and def.weapon.hash and GetHashKey(def.weapon.hash) & 0xFFFFFFFF == hash then return Ox.view(st.stacks[slot]) end
    end
    return nil
end

-- ------------------------------------------------------------ room

function O.CanCarryItem(inv, item, count)
    local st = Ox.player(inv)
    if not st then
        local name = boxOf(inv)
        if not name then return false, 'invalid_inventory' end
        return (Boxes.canCarry(name, item, count))
    end
    if Ox.moneyType(item) then return true end
    return (Items.canCarry(st, item, count))
end

function O.CanCarryAmount(inv, item)
    if purse(inv, item) then return MOST end
    local st, def = Ox.player(inv), Items.def(item)
    if not st or not def then return 0 end
    return math.min(Items.room(st, def))
end

function O.CanCarryWeight(inv, weight)
    local st = Ox.player(inv)
    if not st then return false, 0 end
    local free = (st.massLimit or 0) - Players.mass(st)
    return free >= (tonumber(weight) or 0), free
end

function O.CanSwapItem(inv, first, firstCount, second, secondCount)
    local st, a, b = Ox.player(inv), Items.def(first), Items.def(second)
    if not st or not a or not b or Players.count(st, a.id) < (Util.int(firstCount) or 1) then return false end
    return Players.mass(st) - a.massG * (Util.int(firstCount) or 1) + b.massG * (Util.int(secondCount) or 1) <= (st.massLimit or 0)
end

-- ------------------------------------------------------------ stashes and shops

--- A stash that scripts and players may open. `owner` true gives each
--- character one of their own.
function O.RegisterStash(name, label, slots, weight, owner, groups, coords)
    if type(name) ~= 'string' and type(name) ~= 'number' then return end
    Ox.stashes[tostring(name)] = { label = label, slots = slots, weight = weight, owner = owner, groups = groups, coords = coords, resource = Bridge.caller() }
end

function O.CreateTemporaryStash(o)
    if type(o) ~= 'table' then return nil end
    local name = ('temp-%s-%06d'):format(os.time(), math.random(0, 999999))
    O.RegisterStash(name, o.label, o.slots, o.maxWeight, o.owner, o.groups, o.coords)
    return name
end

function O.RegisterShop(name, o)
    if type(name) ~= 'string' or type(o) ~= 'table' then return end
    local items = {}
    for _, it in pairs(o.inventory or o.items or {}) do
        local currency = type(it) == 'table' and it.currency
        local payWith = currency and (Ox.moneyType(currency) or Acts.kind(currency) and currency:lower() or Acts.own(currency))
        if type(it) == 'table' and (not currency or payWith) then
            local copy = { payWith = payWith }
            for k, v in pairs(it) do copy[k] = v end
            items[#items + 1] = copy
        elseif type(it) == 'table' then
            Bridge.warn('currency|' .. tostring(it.currency), ('a shop of %s asks for "%s", which is no money type of config.lua: "%s" is left out.'):format(Bridge.caller(), tostring(it.currency), tostring(it.name)))
        end
    end
    local at = {}
    for _, t in pairs(o.targets or {}) do at[#at + 1] = t.loc or t.coords end
    for _, l in pairs(o.locations or {}) do at[#at + 1] = l.coords or l end
    Ox.shops[name] = true
    Stores.shop(name, { label = o.name or o.label, items = items, groups = o.groups, coords = #at > 0 and at or nil })
end

local function near(st, at)
    if type(at) == 'table' and not at.x then
        for _, one in pairs(at) do
            if near(st, one) then return true end
        end
        return next(at) == nil
    end
    local x, y, z = Util.point(at)
    if not x then return true end
    local c = GetEntityCoords(GetPlayerPed(st.source))
    return (c.x - x) ^ 2 + (c.y - y) ^ 2 + (c.z - z) ^ 2 <= Config.Shop.distance ^ 2
end

--- A player asks to search another: near, and down, with hands up, or in
--- one of the groups that may (Config.SearchGroups).
local function maySearch(st, target)
    local other = Players.get(target)
    if not other or other == st then return false end
    local a, b = GetEntityCoords(GetPlayerPed(st.source)), GetEntityCoords(GetPlayerPed(other.source))
    if #(a - b) > 3.0 then return false end
    local session = Players.field(other, 'session') or {}
    return Player(other.source).state['fsx:handsUp'] == true or session.dead == true or session.lastStand == true
        or Acts.inGroup(Acts.groups(st), Config.SearchGroups or {})
end

--- Open something for a player. `trusted`: a server script asked, not the
--- player's game.
function Ox.open(st, kind, data, trusted)
    local id = data
    if type(data) == 'table' then id = kind == 'shop' and data.type or data.id end
    if kind == 'shop' then return Stores.openShop(st, id) end
    if kind == 'player' then
        local target = Util.source(id)
        if not target or not (trusted or maySearch(st, target)) then return false end
        return Stores.search(st, target, trusted or Acts.inGroup(Acts.groups(st), Config.SearchGroups or {}))
    end
    if kind == 'stash' then
        local stash = Ox.stashes[tostring(id)]
        if not stash and not trusted or id == nil then return false end
        stash = stash or {}
        if not trusted and (stash.groups and not Acts.inGroup(Acts.groups(st), stash.groups) or not near(st, stash.coords)) then return false end
        local own = Players.idFor(st)
        if type(stash.owner) == 'string' and not trusted and stash.owner ~= own then return false end
        local name = stashOf({ id = id, owner = trusted and type(data) == 'table' and data.owner or own })
        return Stores.open(st, name, { label = stash.label, slots = stash.slots, weight = stash.weight })
    end
    if GetResourceState('fsx_inventory') == 'started' then exports.fsx_inventory:open(st.source) end
    return true
end

function O.forceOpenInventory(source, kind, data)
    local st = Ox.player(source)
    return st ~= nil and Ox.open(st, kind, data, true)
end

function O.InspectInventory(source, target)
    local st = Ox.player(source)
    if not st then return false end
    return Ox.open(st, Util.source(idOf(target)) and 'player' or 'stash', idOf(target), true)
end

RegisterNetEvent(Bridge.NAME .. ':ox:open', function(kind, data)
    local st = Players.get(source)
    if st and type(kind) == 'string' then Ox.open(st, kind, data, false) end
end)

RegisterNetEvent(Bridge.NAME .. ':ox:close', function()
    local st = Players.get(source)
    if st then Stores.close(st) end
end)

AddEventHandler('onResourceStop', function(name)
    for id, stash in pairs(Ox.stashes) do
        if stash.resource == name then Ox.stashes[id] = nil end
    end
end)

-- ------------------------------------------------------------ items with functions of their own

local using = {} -- server ID -> { id, slot, count, until }

local function call(target, ...)
    local resource, fn = tostring(target):match('^([^.]+)%.(.+)$')
    if not resource or GetResourceState(resource) ~= 'started' then
        Bridge.warn('export|' .. tostring(target), ('%s of Config.ItemExports is not running.'):format(tostring(target)))
        return false
    end
    local script = exports[resource]
    return script[fn](script, ...)
end

Catalog.whenReady(function()
    for name, how in pairs(Config.ItemExports or {}) do
        Registry.usable(name, function(source, item, details)
            local id = Items.id(name)
            local def, slot = Ox.definition(Catalog.items[id]), (type(details) == 'table' and details or item).slot
            if how.server then
                local inventory = O.GetInventory(source)
                if call(how.server, 'usingItem', def, inventory, slot) == false then return false end
                if not how.client then
                    local count = Util.int(how.consume) or 0
                    if count > 0 and not Items.remove(Players.get(source), name, count, slot, 'use') then return false end
                    call(how.server, 'usedItem', def, inventory, slot)
                end
            end
            if how.client then
                using[source] = { id = id, slot = slot, server = how.server, count = Util.int(how.consume) or 0, till = GetGameTimer() + 120000 }
                TriggerClientEvent(Bridge.NAME .. ':ox:use', source, how.client, def, O.GetSlot(source, slot))
            end
            return true
        end, true)
    end
end)

--- The player's game finished the use that the server started.
Bridge.callbacks[Bridge.NAME .. ':ox:used'] = { resource = Bridge.NAME, fn = function(source, reply, slot)
    local st, use = Players.get(source), using[source]
    using[source] = nil
    if not st or not use or use.slot ~= slot or GetGameTimer() > use.till then return reply(false) end
    if use.count > 0 and not Items.remove(st, Items.name(use.id), use.count, slot, 'use') then return reply(false) end
    if use.server then call(use.server, 'usedItem', Ox.definition(Catalog.items[use.id]), O.GetInventory(st.source), slot) end
    reply(true)
end }

AddEventHandler('playerDropped', function() using[Util.source(source) or 0] = nil end)

-- ------------------------------------------------------------ what cannot be

for name, why in pairs({
    CustomDrop = 'give the items with AddItem, or put them in a stash', CreateDropFromPlayer = 'players leave items on the ground themselves',
    ConfiscateInventory = 'take the items with RemoveItem', ReturnInventory = 'give the items with AddItem',
    RemoveInventory = 'a stash stays', UpdateVehicle = 'trunks belong to the vehicles of the core', SwapSlots = 'only players move items',
    SetSlotCount = 'set the size of bags in fsx_inventory', SetMaxWeight = 'set the size of bags in fsx_inventory',
    GetContainerFromSlot = 'bags are in fsx_inventory', GetInventories = 'ask for one with GetInventory', setPlayerInventory = 'the core keeps the bags',
}) do
    O[name] = Bridge.refuse('ox_inventory:' .. name, why)
end

O.registerHook, O.removeHooks = Hooks.register, Hooks.remove
Ox.exports = O
if not Bridge.isRunning('ox_inventory') then Bridge.answer('ox_inventory', O) end
