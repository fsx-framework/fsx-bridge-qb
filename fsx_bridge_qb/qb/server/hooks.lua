-- SPDX-License-Identifier: Apache-2.0
-- AddHook and AddListener of qb-inventory. A hook refuses with `false`,
-- a listener hears it afterwards. What players do in fsx_inventory is asked
-- through its addCheck; what scripts do, in companions.lua.

QbHooks = {}

local EVENTS = { ItemMoved = true, ItemDropped = true, ItemUsed = true, ItemBought = true, ItemAdded = true, ItemRemoved = true, InventoryOpened = true, ShopOpened = true }
local PLACES = { bag = 'player', person = 'player', ground = 'drop', stash = 'inventory', item = 'inventory' }

local lists = { hooks = {}, listeners = {} }
local checking, players = false, nil

local function listen()
    if checking or GetResourceState('fsx_inventory') ~= 'started' then return end
    checking = exports.fsx_inventory:addCheck(players) ~= false
end

local function add(kind, event, fn)
    if not event or not Util.isFunction(fn) then return nil end
    if not EVENTS[event] then
        Bridge.warn('hook|' .. tostring(event), ('%s waits for "%s", which qb-inventory does not have.'):format(Bridge.caller(), tostring(event)))
        return nil
    end
    local list = lists[kind][event] or {}
    lists[kind][event] = list
    list.n = (list.n or 0) + 1
    list[list.n] = { fn = fn, resource = Bridge.caller() }
    return list.n
end

local function drop(kind, event, index)
    local list = lists[kind][event]
    if list and index then list[index] = nil end
end

function QbHooks.addHook(event, fn) return add('hooks', event, fn) end
function QbHooks.addListener(event, fn) return add('listeners', event, fn) end
function QbHooks.removeHook(event, index) drop('hooks', event, index) end
function QbHooks.removeListener(event, index) drop('listeners', event, index) end

--- Whether a script waits for this event: nothing is put together otherwise.
function QbHooks.wanted(event)
    for _, kind in pairs(lists) do
        for i = 1, (kind[event] or {}).n or 0 do
            if kind[event][i] then return true end
        end
    end
    return false
end

--- Ask the hooks. False refuses; any other answer is handed back.
function QbHooks.ask(event, kind, data)
    local list, answer = lists.hooks[event], nil
    for i = 1, list and list.n or 0 do
        local entry = list[i]
        local ok, said = pcall(entry and entry.fn or function() end, kind, data)
        if ok and said == false then return false end
        if ok and said ~= nil then answer = said end
        if not ok then print(('[%s] the hook %s of %s failed: %s'):format(Bridge.NAME, event, entry.resource, tostring(said))) end
    end
    return answer
end

--- Tell the listeners, without waiting for them.
function QbHooks.tell(event, kind, data)
    local list = lists.listeners[event]
    for i = 1, list and list.n or 0 do
        local entry = list[i]
        if entry then CreateThread(function() entry.fn(kind, data) end) end
    end
end

-- ------------------------------------------------------------ what they get

--- The bag of a player as qb-inventory shows it to hooks.
function QbHooks.bag(st)
    return { slots = st.slotLimit or 0, maxweight = st.massLimit or 0, items = Data.part(st, 'items') }
end

local function place(at, st)
    if not at then return nil end
    if at.kind == 'bag' then return 'player', QbHooks.bag(st), st.source end
    if at.kind == 'person' then
        local other = Players.get(at.id)
        return 'player', other and QbHooks.bag(other), at.id
    end
    return at.kind == 'vehicle' and at.part or PLACES[at.kind] or at.kind, nil, at.id
end

local function held(st, what)
    for _, slot in ipairs(Players.slots(st)) do
        local stack = st.stacks[slot]
        if stack.itemId == what.itemId and (not what.instanceId or stack.instanceId == what.instanceId) then return Data.item(stack, what.quantity) end
    end
    local def = Tables.item(what.itemId)
    if not def then return nil end
    local item = Util.copy(def)
    item.amount, item.info = what.quantity, {}
    return item
end

--- What fsx_inventory is about to do for a player.
function players(what)
    local st = Players.get(what.source)
    if not st then return end
    -- a script has the player's hands
    if Player(what.source).state.inv_busy or what.action ~= 'use' and Near.bound(st) then return false end
    local event = what.action == 'use' and 'ItemUsed' or what.action == 'drop' and 'ItemDropped' or 'ItemMoved'
    if not QbHooks.wanted(event) then return end
    local item = held(st, what)
    local kind, data = item and item.type, nil
    if event == 'ItemUsed' then
        data = { source = st.source, sourceInventory = QbHooks.bag(st), item = item }
    elseif event == 'ItemDropped' then
        data = { source = st.source, sourceInventory = QbHooks.bag(st), coords = GetEntityCoords(GetPlayerPed(st.source)), item = item, amount = what.quantity }
    else
        local fromType, from, fromId = place(what.from, st)
        local toType, to, toId = place(what.to, st)
        kind = what.action == 'give' and 'given' or what.action == 'swap' and 'swapped' or 'moved'
        data = {
            fromType = fromType, fromInventory = from, fromId = fromId, toType = toType, toInventory = to, toId = toId,
            fromSlot = item and item.slot, amount = what.quantity, item = item,
        }
    end
    if QbHooks.ask(event, kind, data) == false then return false end
    QbHooks.tell(event, kind, data)
end

--- A script keeps the player busy: the bag stays shut, also for its key.
AddStateBagChangeHandler('inv_busy', nil, function(bag, _, value)
    local source = tonumber(tostring(bag):match('^player:(%d+)$'))
    if source then Player(source).state:set('fsx:busy', value == true, true) end
end)

AddEventHandler('onResourceStart', function(name)
    if name == 'fsx_inventory' then listen() end
end)

AddEventHandler('onResourceStop', function(name)
    if name == 'fsx_inventory' then checking = false end
    for _, kind in pairs(lists) do
        for _, list in pairs(kind) do
            for i = 1, list.n or 0 do
                if list[i] and list[i].resource == name then list[i] = nil end
            end
        end
    end
end)

-- ------------------------------------------------------------ what scripts do

local add, remove, ask = Items.add, Items.remove, Hooks.ask

local function said(st, prefix, item, slot, amount, reason)
    return {
        [prefix .. 'Id'] = st.source, [prefix .. 'Inventory'] = QbHooks.bag(st), [prefix .. 'Type'] = 'player', [prefix .. 'Slot'] = slot,
        item = item, amount = amount, reason = reason, resource = Bridge.caller(),
    }
end

-- What a script writes into the database asks nobody, as on QB.
local SQL = 'sql'

function Items.add(st, name, amount, info, reason, slot)
    if reason == SQL or not QbHooks.wanted('ItemAdded') then return add(st, name, amount, info, reason, slot) end
    local def = Items.def(name)
    if not def then return false, 'invalid_item' end
    if Items.fresh then info = Items.fresh(def, info) end
    local item = Util.copy(Tables.item(def.id))
    item.amount, item.info = amount, info or {}
    local data = said(st, 'to', item, Util.int(slot), amount, reason)
    local answer = QbHooks.ask('ItemAdded', item.type, data)
    if answer == false then return false, 'refused' end
    if type(answer) == 'table' then info, item.info = answer, answer end
    local ok, why, code = add(st, name, amount, info, reason, slot)
    if ok then QbHooks.tell('ItemAdded', item.type, data) end
    return ok, why, code
end

function Items.remove(st, name, amount, slot, reason, filter)
    if reason == SQL or not QbHooks.wanted('ItemRemoved') then return remove(st, name, amount, slot, reason, filter) end
    local def = Items.def(name)
    if not def then return false, 'invalid_item' end
    local item = held(st, { itemId = def.id, quantity = amount })
    local data = said(st, 'from', item, slot or item.slot, amount, reason)
    if QbHooks.ask('ItemRemoved', item.type, data) == false then return false, 'refused' end
    local ok, why = remove(st, name, amount, slot, reason, filter)
    if ok then QbHooks.tell('ItemRemoved', item.type, data) end
    return ok, why
end

local boxAdd, boxRemove = Boxes.add, Boxes.remove

--- The same for a stash or a trunk.
local function saidBox(name, prefix, item, slot, amount, reason)
    local box = Boxes.read(name) or { stacks = {} }
    local items = {}
    for at, stack in pairs(box.stacks) do items[at] = Data.item(stack) end
    return {
        [prefix .. 'Id'] = name, [prefix .. 'Inventory'] = { slots = box.slotLimit or 0, maxweight = box.massLimit or 0, items = items },
        [prefix .. 'Type'] = 'inventory', [prefix .. 'Slot'] = slot, item = item, amount = amount, reason = reason, resource = Bridge.caller(),
    }
end

function Boxes.add(name, item, amount, info, reason)
    local def = reason ~= SQL and QbHooks.wanted('ItemAdded') and Items.def(item)
    if not def then return boxAdd(name, item, amount, info, reason) end
    if Items.fresh then info = Items.fresh(def, info) end
    local it = Util.copy(Tables.item(def.id))
    it.amount, it.info = amount, info or {}
    local data = saidBox(name, 'to', it, nil, amount, reason)
    local answer = QbHooks.ask('ItemAdded', it.type, data)
    if answer == false then return false, 'refused' end
    if type(answer) == 'table' then info, it.info = answer, answer end
    local ok, why = boxAdd(name, item, amount, info, reason)
    if ok then QbHooks.tell('ItemAdded', it.type, data) end
    return ok, why
end

function Boxes.remove(name, item, amount, slot, reason, filter, at)
    local def = reason ~= SQL and QbHooks.wanted('ItemRemoved') and Items.def(item)
    if not def then return boxRemove(name, item, amount, slot, reason, filter, at) end
    local it = Util.copy(Tables.item(def.id))
    it.amount, it.info = amount, {}
    local data = saidBox(name, 'from', it, slot, amount, reason)
    if QbHooks.ask('ItemRemoved', it.type, data) == false then return false, 'refused' end
    local ok, why = boxRemove(name, item, amount, slot, reason, filter, at)
    if ok then QbHooks.tell('ItemRemoved', it.type, data) end
    return ok, why
end

-- Stores asks before it opens or sells something.
local STORES = {}

function STORES.openInventory(p, st)
    return 'InventoryOpened', 'inventory', { source = p.source, sourceInventory = QbHooks.bag(st), inventoryId = p.inventoryId }
end
function STORES.openShop(p, st)
    return 'ShopOpened', p.shopType, { source = p.source, sourceInventory = QbHooks.bag(st), shop = Stores.shops[p.shopType] }
end
function STORES.buyItem(p)
    local shop = Stores.shops[p.shopType]
    return 'ItemBought', p.shopType, { shopType = p.shopType, shop = shop, toId = p.source, item = Util.copy(p.item), amount = p.count, totalPrice = p.totalPrice }
end

local ASKS = { openInventory = 'InventoryOpened', openShop = 'ShopOpened', buyItem = 'ItemBought' }

function Hooks.ask(event, payload, item)
    local st = ASKS[event] and QbHooks.wanted(ASKS[event]) and Players.get(payload.source)
    if st then
        local name, kind, data = STORES[event](payload, st)
        if QbHooks.ask(name, kind, data) == false then return false end
        if event ~= 'buyItem' then QbHooks.tell(name, kind, data) end
    end
    return ask(event, payload, item)
end

function Hooks.done(event, payload)
    if event ~= 'buyItem' then return end
    TriggerEvent('qb-shops:server:UpdateShopItems', payload.shopType, Util.copy(payload.item), payload.count)
    if QbHooks.wanted('ItemBought') then
        local name, kind, data = STORES.buyItem(payload)
        QbHooks.tell(name, kind, data)
    end
end

CreateThread(listen)
