-- SPDX-License-Identifier: Apache-2.0
-- registerHook of ox_inventory: a script refuses what a player does. What
-- happens in fsx_inventory is asked through its addCheck.

-- KNOWN: the events that run here. A framework's files add their own.
Hooks = { KNOWN = { swapItems = true, usingItem = true, openInventory = true, openShop = true, buyItem = true } }
local KIND = { bag = 'player', ground = 'drop', stash = 'stash', vehicle = 'trunk', item = 'container', person = 'otherplayer' }
local ACTION = { transfer = 'move', swap = 'swap', drop = 'move', give = 'give', take = 'move' }

local hooks, nextId, checking = {}, 0, false

--- Whether a hook with these filters wants to hear it.
local function wanted(options, payload, item)
    if options.itemFilter and item and not options.itemFilter[item] and not options.itemFilter[item:lower()] then return false end
    if options.inventoryFilter then
        local any = false
        for _, pattern in pairs(options.inventoryFilter) do
            for _, id in ipairs({ payload.inventoryId or false, payload.fromInventory or false, payload.toInventory or false }) do
                any = any or id and tostring(id):find(pattern) ~= nil
            end
        end
        if not any then return false end
    end
    local types = options.typeFilter
    return not types or types[payload.inventoryType] == true or types[payload.fromType] == true or types[payload.toType] == true
end

--- False when a hook refuses.
function Hooks.ask(event, payload, item)
    for _, h in ipairs(hooks[event] or {}) do
        if wanted(h.options, payload, item or payload.itemName) then
            local ok, answer = pcall(h.fn, payload)
            if ok and answer == false then return false end
            if not ok then print(('[%s] the hook %s of %s failed: %s'):format(Bridge.NAME, event, h.resource, tostring(answer))) end
        end
    end
    return true
end

--- It has happened: a framework's files may replace this.
function Hooks.done() end

local function place(at, source)
    if not at then return nil, nil end
    return at.kind == 'bag' and source or at.id, at.kind == 'vehicle' and at.part or KIND[at.kind] or at.kind
end

--- What fsx_inventory is about to do, in the words of ox_inventory.
local function check(what)
    local item = Ox.name(what.itemId)
    if what.action == 'use' then
        if not hooks.usingItem then return end
        return Hooks.ask('usingItem', { source = what.source, inventoryId = what.source, item = { name = item, count = what.quantity }, consume = 1 }, item)
    end
    if not hooks.swapItems then return end
    local from, fromType = place(what.from, what.source)
    local to, toType = place(what.to, what.source)
    local def, st = Catalog.items[what.itemId], Players.get(what.source)
    local slot = { name = item, label = def and def.label, count = what.quantity, metadata = {} }
    for _, stack in pairs(st and what.instanceId and st.stacks or {}) do
        if stack.instanceId == what.instanceId then slot = Ox.view(stack) end
    end
    return Hooks.ask('swapItems', {
        source = what.source, action = ACTION[what.action] or what.action, count = what.quantity, fromSlot = slot, toSlot = nil,
        fromInventory = from, fromType = fromType, toInventory = to, toType = toType,
    }, item)
end

local function listen()
    if checking or GetResourceState('fsx_inventory') ~= 'started' then return end
    checking = exports.fsx_inventory:addCheck(check) ~= false
end

AddEventHandler('onResourceStart', function(name)
    if name == 'fsx_inventory' and (hooks.swapItems or hooks.usingItem) then listen() end
end)

local function drop(resource, id)
    for event, list in pairs(hooks) do
        for i = #list, 1, -1 do
            if list[i].resource == resource and (not id or list[i].id == id) then table.remove(list, i) end
        end
        if #list == 0 then hooks[event] = nil end
    end
end

AddEventHandler('onResourceStop', function(name)
    drop(name)
    if name == 'fsx_inventory' then checking = false end
end)

function Hooks.register(event, fn, options)
    local script = Bridge.caller()
    if not Hooks.KNOWN[event] or not Util.isFunction(fn) then
        Bridge.warn(script .. '|hook|' .. tostring(event), ('%s registers the hook "%s", which never runs here.'):format(script, tostring(event)))
        return 0
    end
    nextId = nextId + 1
    hooks[event] = hooks[event] or {}
    table.insert(hooks[event], { id = nextId, fn = fn, resource = script, options = type(options) == 'table' and options or {} })
    if event == 'swapItems' or event == 'usingItem' then listen() end
    return nextId
end

--- The hooks of the calling script, or the one with this ID.
function Hooks.remove(id) drop(Bridge.caller(), id) end
