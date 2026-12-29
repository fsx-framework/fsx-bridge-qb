-- SPDX-License-Identifier: Apache-2.0
-- What both sides need: units, the definitions of fsx.toml and the names
-- that scripts use for items.

Bridge = { NAME = GetCurrentResourceName() }
-- `known`: there are definitions, maybe those of the last start. `ready`: they
-- are from the core that runs.
Catalog = { items = {}, groups = {}, known = false, ready = false }
Items = {}

local told = {}

--- Print `text`, once for each `key`.
function Bridge.warn(key, text)
    if told[key] then return end
    told[key] = true
    print(('[%s] %s'):format(Bridge.NAME, text))
end

local acting = setmetatable({}, { __mode = 'k' }) -- thread -> script

--- From here on this thread works for `script`, also after a wait.
function Bridge.actFor(script) acting[coroutine.running()] = script end

--- Before a wait: who called is not known any more after it.
function Bridge.remember()
    local thread = coroutine.running()
    if not acting[thread] then acting[thread] = GetInvokingResource() end
end

--- The script that called, for messages and clean-up.
function Bridge.caller()
    return acting[coroutine.running()] or GetInvokingResource() or Bridge.NAME
end

--- A stand-in for a call that cannot work here: it names the script and
--- what to use, once for each script, and returns false.
function Bridge.refuse(api, why)
    return function()
        local script = Bridge.caller()
        Bridge.warn(script .. '|' .. api, ('%s uses %s: %s.'):format(script, api, why))
        return false
    end
end

--- Minor units as an amount in whole units.
function Bridge.major(minor)
    local n = (tonumber(minor) or 0) / Config.MinorUnits
    return math.tointeger(n) or n
end

--- Answer `exports['<name>']:<fn>()` for another resource's name.
function Bridge.answer(name, list)
    for fn, impl in pairs(list) do
        AddEventHandler(('__cfx_export_%s_%s'):format(name, fn), function(set) set(impl) end)
    end
end

--- Whether a resource with exactly this name runs beside the bridge. The
--- bridge then leaves that name to it. FXServer answers for a name in
--- `provide` with the bridge's own state and manifest, also while a folder
--- of that name lies there and is not started: only a manifest without the
--- bridge's mark is another resource.
function Bridge.isRunning(name)
    local state = GetResourceState(name)
    return (state == 'started' or state == 'starting') and GetResourceMetadata(name, 'fsx_bridge', 0) == nil
end

local mine = {} -- the names in `provide`
for i = 0, GetNumResourceMetadata(Bridge.NAME, 'provide') - 1 do mine[i + 1] = GetResourceMetadata(Bridge.NAME, 'provide', i) end

--- Whether the bridge stands in for this resource: its manifest provides
--- the name, and no other resource of that name runs.
function Bridge.standsFor(name)
    for _, own in ipairs(mine) do
        if own == name then return not Bridge.isRunning(name) end
    end
    return false
end

--- The names in `provide` that also have a folder on this server, but for
--- the running ones of setup/, which are marked `name`.
function Bridge.folders()
    local out = {}
    for i = 0, GetNumResources() - 1 do
        local name = GetResourceByFindIndex(i)
        if Bridge.standsFor(name) and GetResourceMetadata(name, 'fsx_bridge', 0) ~= 'name' then out[#out + 1] = name end
    end
    return out
end

-- Scripts keep the exports they have called until the resource of that name
-- stops. After a restart of the bridge nobody says so for its other names.
for _, name in ipairs(mine) do
    if Bridge.standsFor(name) then TriggerEvent(IsDuplicityVersion() and 'onServerResourceStop' or 'onClientResourceStop', name) end
end

-- ------------------------------------------------------------ definitions of the last start

--- The framework's files replace this: the definitions are new.
function Catalog.changed() end

-- where the server writes them; players' games get setup/client
Catalog.KEPT = { server = 'setup/catalog.json', client = 'setup/client/catalog.json' }

--- What was written the last time, or nil. Scripts read items and jobs
--- while they start, before the core has answered.
function Catalog.kept(side)
    local text = LoadResourceFile(Bridge.NAME, Catalog.KEPT[side])
    local ok, value = pcall(json.decode, text or 'null')
    if ok and type(value) == 'table' and type(value.items) == 'table' and type(value.groups) == 'table' then return value end
    return nil
end

--- Wait up to `ms` for definitions; with `live`, for those of the core that
--- runs.
function Catalog.wait(ms, live)
    local tries = (ms or 10000) // 50
    local which = live and 'ready' or 'known'
    while not Catalog[which] and tries > 0 and coroutine.isyieldable() do
        Wait(50)
        tries = tries - 1
    end
    return Catalog[which]
end

-- ------------------------------------------------------------ jobs and gangs

--- The group and the grade with this number.
function Catalog.grade(groupId, grade)
    local def = Catalog.groups[groupId]
    for _, g in ipairs(def and def.grades or {}) do
        if g.grade == grade then return def, g end
    end
    return def, nil
end

--- Whether the grade runs its group.
function Catalog.isBoss(def, grade)
    return def ~= nil and grade >= (def.managerMinGrade or math.huge)
end

-- ------------------------------------------------------------ item names

local toCore, toScript = {}, {}
for script, core in pairs(Config.ItemNames) do
    toCore[script] = core
    toScript[core] = toScript[core] or script
end

--- The name in fsx.toml of a script's item. Capitals do not matter.
function Items.id(name)
    if type(name) == 'table' then name = name.name end
    if type(name) ~= 'string' then return nil end
    if toCore[name] then return toCore[name] end
    if Catalog.items[name] then return name end
    local low = name:lower()
    -- the core wants a letter first: 9mm_ammo is i_9mm_ammo there
    return toCore[low] or (low:find('^%d') and 'i_' .. low or low)
end

--- The name that scripts know an item of fsx.toml by.
function Items.name(id)
    return toScript[id] or id:match('^i_(%d.*)$') or id
end
