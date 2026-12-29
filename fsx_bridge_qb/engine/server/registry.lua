-- SPDX-License-Identifier: Apache-2.0
-- What scripts register here: callbacks and usable items, and commands
-- (commands.lua). All of it goes when the script stops.

Registry = {}

-- ------------------------------------------------------------ callbacks

function Registry.callback(name, fn)
    if type(name) ~= 'string' or not Util.isFunction(fn) then return false end
    Bridge.callbacks[name] = { fn = fn, resource = Bridge.caller() }
    return true
end

local ASK, ANSWER = Bridge.NAME .. ':ask', Bridge.NAME .. ':answer'
local BURST, PER_SECOND = 60, 30 -- questions of one player
local tokens = {}

--- Whether this player may ask now.
function Registry.mayAsk(source)
    local now, t = GetGameTimer(), tokens[source]
    if not t then
        t = { left = BURST, at = now }
        tokens[source] = t
    end
    t.left, t.at = math.min(BURST, t.left + (now - t.at) * PER_SECOND / 1000), now
    if t.left < 1 then return false end
    t.left = t.left - 1
    return true
end

--- A player's script asks: one answer for each question, or none.
RegisterNetEvent(ASK, function(id, name, ...)
    local src = source
    if not math.tointeger(id) or type(name) ~= 'string' then return end
    if not Registry.mayAsk(src) then return TriggerClientEvent(ANSWER, src, id, 'wait') end
    local entry, done = Bridge.callbacks[name], false
    if not entry then return TriggerClientEvent(ANSWER, src, id, 'none') end
    local ok, problem = pcall(Line.run, entry.resource, src, entry.fn, src, function(...)
        if done then return end
        done = true
        TriggerClientEvent(ANSWER, src, id, 'ok', ...)
    end, ...)
    if not ok then print(('[%s] callback %s of %s failed: %s'):format(Bridge.NAME, name, entry.resource, tostring(problem))) end
end)

local asked, nextId = {}, 0

--- Ask a player's scripts. With `fn` it gets the answer, else this waits.
function Registry.askClient(name, source, fn, ...)
    local src = Util.source(source)
    if not src or type(name) ~= 'string' then return end
    if not fn and not Bridge.canWait('a client callback') then return end
    nextId = nextId + 1
    local id, answer = nextId, not fn and promise.new() or nil
    asked[id] = { source = src, fn = fn or function(...) answer:resolve(table.pack(...)) end }
    TriggerClientEvent(ASK, src, id, name, ...)
    SetTimeout(Config.CallbackTimeout, function()
        if not asked[id] then return end
        asked[id] = nil
        if answer then answer:resolve({ n = 0 }) end
    end)
    if answer then
        local values = Citizen.Await(answer)
        return table.unpack(values, 1, values.n)
    end
end

RegisterNetEvent(ANSWER, function(id, ...)
    local entry = asked[id]
    if not entry or entry.source ~= source then return end
    asked[id] = nil
    entry.fn(...)
end)

AddEventHandler('playerDropped', function() tokens[Util.source(source) or 0] = nil end)

-- ------------------------------------------------------------ usable items

--- Run the script's function for an item in the bag.
function Registry.use(st, id, stack)
    local entry = Bridge.usable[id]
    if not entry then return false end
    local ok, problem = pcall(entry.fn, st.source, Registry.item(st, stack))
    if not ok then print(('[%s] the item %s of %s failed: %s'):format(Bridge.NAME, id, entry.resource, tostring(problem))) end
    return ok and (not entry.answers or problem ~= false)
end

--- `fn(source, item)` when a player uses the item. With `answers` it
--- refuses the use when it returns false.
function Registry.usable(name, fn, answers)
    if not Util.isFunction(fn) then return false end
    local script = Bridge.caller()
    Catalog.whenReady(function()
        local id = Items.id(name)
        local def = id and Catalog.items[id]
        if not def then
            return Bridge.warn('item|' .. tostring(id), ('%s uses the item "%s", which is not in fsx.toml.'):format(script, tostring(name)))
        end
        local old = Bridge.usable[id]
        if old and old.dispose then old.dispose() end
        local entry = { fn = fn, resource = script, answers = answers }
        Bridge.usable[id] = entry
        if not def.use or def.use.handler ~= Bridge.NAME then
            Bridge.missing.use[id] = true
            return Bridge.warn('use|' .. id, ('"%s" of %s cannot be used yet. Type %s setup in the console for the lines to add.'):format(name, script, Bridge.NAME))
        end
        entry.dispose = FSX.inventory.onUse(id, function(ctx)
            local st = Players.get(ctx.source)
            if not st then return nil, { code = 'NOT_READY', message = 'no character' } end
            local stack = { slot = ctx.slot, itemId = ctx.itemId, quantity = ctx.quantity, label = ctx.label, metadata = ctx.metadata, instanceId = ctx.instanceId }
            if not Registry.use(st, id, stack) then return nil, { code = 'UNAVAILABLE', message = 'the script failed' } end
            return { used = true }
        end)
    end)
    return true
end

-- ------------------------------------------------------------ clean-up

AddEventHandler('onResourceStop', function(name)
    if name == Bridge.NAME then return end
    for _, list in ipairs({ Bridge.callbacks, Bridge.usable, Bridge.commands }) do
        for key, entry in pairs(list) do
            if entry.resource == name then
                if entry.dispose then entry.dispose() end
                list[key] = nil
            end
        end
    end
end)
