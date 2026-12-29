-- SPDX-License-Identifier: Apache-2.0
-- The jobs, gangs and items of fsx.toml, read once per start of the core.
-- A copy stays in setup/, so that scripts have them while they start.

local waiting, reading = {}, false
local mark -- names the definitions; a player's game says which it has

-- ------------------------------------------------------------ the copy

--- What the player's side needs of an item.
local function row(def)
    return { def.id, def.label, def.massG, def.unique == true, def.use ~= nil, def.weapon or false }
end

local function sortedIds()
    local ids = {}
    for id in pairs(Catalog.items) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

local function write(side, value)
    local text = json.encode(value)
    return SaveResourceFile(Bridge.NAME, Catalog.KEPT[side], text, #text)
end

--- Write the definitions for the next start, if they are not the ones that
--- are there.
local function keep()
    local old = Catalog.kept('server')
    if old and type(old.mark) == 'string' and Util.same(old.items, Catalog.items) and Util.same(old.groups, Catalog.groups) then
        mark = old.mark
        return
    end
    mark = ('%d-%d'):format(os.time(), GetGameTimer())
    local rows = {}
    for i, id in ipairs(sortedIds()) do rows[i] = row(Catalog.items[id]) end
    local client = write('client', { mark = mark, items = rows, groups = Catalog.groups })
    if client and write('server', { mark = mark, items = Catalog.items, groups = Catalog.groups }) then
        print(('[%s] The items and groups of fsx.toml are new to scripts. Restart the server once more, so that scripts have them while they start.'):format(Bridge.NAME))
    end
end

-- ------------------------------------------------------------ reading them

--- Read them again: at the start, and when fsx_core starts.
function Catalog.load()
    if reading then return end
    reading = true
    local old = not Catalog.known and Catalog.kept('server')
    if old then
        Catalog.items, Catalog.groups, Catalog.known = old.items, old.groups, true
        Catalog.changed()
    end
    FSX.inventory.catalog(function(value, err)
        reading = false
        local groups = FSX.groups.catalog()
        if not value or not groups then
            Bridge.explain('inventory.catalog', err)
            return SetTimeout(2000, Catalog.load)
        end
        local items = {}
        for _, def in ipairs(value.items or {}) do items[def.id] = def end
        groups = groups.groups or {}
        local same = Catalog.known and Util.same(Catalog.items, items) and Util.same(Catalog.groups, groups)
        Catalog.items, Catalog.groups, Catalog.known, Catalog.ready = items, groups, true, true
        keep()
        if not same then Catalog.changed() end
        local list = waiting
        waiting = {}
        for _, fn in ipairs(list) do fn() end
        if not same then TriggerClientEvent(Bridge.NAME .. ':catalog', -1) end
    end)
end

--- Run `fn` when the core has answered, at once if it has.
function Catalog.whenReady(fn)
    if Catalog.ready then return fn() end
    waiting[#waiting + 1] = fn
end

-- ------------------------------------------------------------ for the player's side

local PAGE = 200

--- What the player's side needs of them, a page at a time. `mark` is what it
--- has already.
FSX.rpc.register('catalog', function(_, args)
    if not Catalog.wait(8000, true) then return nil, { code = 'NOT_READY', message = 'no catalog' } end
    args = type(args) == 'table' and args or {}
    if args.mark ~= nil and args.mark == mark then return { same = true } end
    local page, ids, items = Util.int(args.page) or 1, sortedIds(), {}
    for i = (page - 1) * PAGE + 1, math.min(page * PAGE, #ids) do items[#items + 1] = row(Catalog.items[ids[i]]) end
    return { items = items, more = page * PAGE < #ids, groups = page == 1 and Catalog.groups or nil }
end)
