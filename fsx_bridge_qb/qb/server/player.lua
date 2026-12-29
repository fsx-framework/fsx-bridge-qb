-- SPDX-License-Identifier: Apache-2.0
-- Player.Functions of QB scripts. Each takes the player's state first.

Act = {}

local LOWEST, HIGHEST = 0, 100

-- ------------------------------------------------------------ money

function Act.AddMoney(st, moneyType, amount, reason) return Acts.addMoney(st, moneyType, amount, reason) end
function Act.RemoveMoney(st, moneyType, amount, reason) return Acts.removeMoney(st, moneyType, amount, reason) end

function Act.SetMoney(st, moneyType, amount, reason) return Acts.setMoney(st, moneyType, amount, reason) end

function Act.GetMoney(st, moneyType)
    if not moneyType then return false end
    return Data.part(st, 'money')[tostring(moneyType):lower()]
end

-- ------------------------------------------------------------ items

function Act.AddItem(st, item, amount, slot, info, reason) return (Items.add(st, item, amount, info, reason, slot)) end
function Act.RemoveItem(st, item, amount, slot, reason) return (Items.remove(st, item, amount, slot, reason)) end
function Act.HasItem(st, items, amount) return Items.has(st, items, amount) end
function Act.ClearInventory(st, keep) return Items.clear(st, keep) end

function Act.GetItemsByName(st, item)
    local id, out = Items.id(item), {}
    for _, slot in ipairs(Players.slots(st)) do
        if st.stacks[slot].itemId == id then out[#out + 1] = Data.part(st, 'items')[slot] end
    end
    return out
end

--- The first one. QB keeps several of a unique item that were given together
--- in one slot, so `amount` counts all that are the same.
function Act.GetItemByName(st, item)
    local first = Act.GetItemsByName(st, item)[1]
    local stack = first and st.stacks[first.slot]
    if not stack or not stack.instanceId then return first end
    local n = #Items.alike(st, first.slot)
    return n > 1 and Data.item(stack, n) or first
end

function Act.GetItemBySlot(st, slot)
    Players.freshen(st)
    return Data.part(st, 'items')[Util.int(slot) or -1]
end

--- What is only in one of two bags, as `{ name, amount, slot, info }`.
--- An item that lies in another slot now is in none of them.
local function difference(before, wanted)
    local gone, new, changed = {}, {}, {}
    for slot, old in pairs(before) do
        local now = wanted[slot]
        local same = now and now.name == old.name
        local less = old.amount - (same and now.amount or 0)
        if less > 0 then gone[#gone + 1] = { id = old.id, name = old.name, amount = less, slot = slot, info = old.info } end
        if same and now.amount == old.amount and not Util.same(old.info, now.info) then changed[slot] = now.info end
    end
    for slot, now in pairs(wanted) do
        local old = before[slot]
        local more = now.amount - (old and old.name == now.name and old.amount or 0)
        if more > 0 then new[#new + 1] = { name = now.name, amount = more, info = now.info } end
    end
    for _, a in ipairs(gone) do
        for _, b in ipairs(new) do
            if a.name == b.name and Util.same(a.info, b.info) then
                local n = math.min(a.amount, b.amount)
                a.amount, b.amount = a.amount - n, b.amount - n
            end
        end
    end
    return gone, new, changed
end

--- The bag is to hold these items: what is different from the script's
--- copy is taken, given or changed. `mark` and `at` name the copy
--- (qb/server/given.lua).
function Act.SetInventory(st, items, _, mark, at)
    if type(items) ~= 'table' or not Bridge.canWait('SetInventory') then return false end
    local had = Given.find(st, mark, at)
    Players.readBag(st)
    had = had or Given.now(st)
    local wanted, all = {}, true
    for key, it in pairs(items) do
        local slot = type(it) == 'table' and Util.int(it.slot or key)
        local def, amount = slot and Items.def(it.name), slot and Util.int(it.amount or it.count) or 0
        if def and amount > 0 then wanted[slot] = { name = Items.name(def.id), amount = amount, info = it.info or {} } end
    end
    local gone, new, changed = difference(Given.rows(had), wanted)
    for _, it in ipairs(gone) do
        local slot = it.amount > 0 and Given.slot(st, had, it.slot)
        local there = slot and math.min(it.amount, Players.count(st, it.id)) or 0
        if there > 0 then there = Items.remove(st, it.name, there, slot, 'set-inventory') and there or 0 end
        all = all and there == it.amount
    end
    for _, it in ipairs(new) do
        if it.amount > 0 then all = Items.add(st, it.name, it.amount, it.info, 'set-inventory') and all end
    end
    for slot, info in pairs(changed) do all = Items.setInfo(st, slot, info, had.stacks[slot].instanceId) and all end
    return all
end

-- ------------------------------------------------------------ jobs and gangs

--- The grade a script names for a job or gang. A grade that is not there
--- is the lowest one, like in QB. `nil`: there is no such group.
local function gradeOf(kind, name, grade)
    grade = Util.int(grade) or 0
    local def, found = Catalog.grade(name, grade)
    if not def or def.type ~= kind or #def.grades == 0 then
        Bridge.warn(kind .. '|' .. name, ('%s: fsx.toml has no %s "%s" with grades.'):format(Bridge.caller(), kind, name))
        return nil
    end
    if found then return grade end
    local lowest = def.grades[1].grade
    for _, g in ipairs(def.grades) do lowest = math.min(lowest, g.grade) end
    Bridge.warn(name .. '|' .. grade, ('%s: %s has no grade %d in fsx.toml, so the player gets grade %d.'):format(Bridge.caller(), name, grade, lowest))
    return lowest
end

local function setGroup(what, kind, none)
    return function(st, name, grade)
        if type(name) ~= 'string' then return false end
        name = name:lower()
        if Made.entry(what, name) then return Made.join(st, what, kind, name, grade) end
        local done
        if name == none.name then
            done = Acts.setPrimary(st, kind, nil)
        else
            grade = Acts.allowed('joining') and gradeOf(kind, name, grade) or nil
            done = grade ~= nil and Acts.setPrimary(st, kind, name, grade)
        end
        if done then Made.leave(st, what) end
        return done
    end
end
Act.SetJob = setGroup('job', Config.JobType, Config.NoJob)
Act.SetGang = setGroup('gang', Config.GangType, Config.NoGang)

function Act.SetJobDuty(st, on) Acts.setDuty(st, on == true) end

-- ------------------------------------------------------------ metadata

function Act.SetMetaData(st, key, value)
    if type(key) == 'table' then
        for k, v in pairs(key) do Act.SetMetaData(st, k, v) end
        return
    end
    if type(key) ~= 'string' then return end
    if Config.MetaStatus[key] and tonumber(value) then
        if Acts.setStatus(st, Config.MetaStatus[key], math.max(LOWEST, math.min(HIGHEST, tonumber(value)))) then return end
    elseif Config.MetaState[key] then
        return Acts.setState(st, Config.MetaState[key], value)
    end
    if key == 'licences' then return Data.setLicences(st, value) end
    if key == 'armor' and tonumber(value) then Data.setArmour(st, value) end
    Players.setMeta(st, key, value)
end

function Act.GetMetaData(st, key)
    if type(key) ~= 'string' then return nil end
    return Data.part(st, 'metadata')[key]
end

local function rep(st, name, change, key)
    if type(name) ~= 'string' then return end
    key = key or 'rep'
    local all = Util.copy(Data.part(st, 'metadata')[key]) or {}
    all[name] = math.max(0, (tonumber(all[name]) or 0) + change)
    Players.setMeta(st, key, all)
end

function Act.AddRep(st, name, amount) rep(st, name, tonumber(amount) or 0) end
function Act.RemoveRep(st, name, amount) rep(st, name, -(tonumber(amount) or 0)) end
--- The one of older scripts, for the job the player has.
function Act.AddJobReputation(st, amount) rep(st, Data.part(st, 'job').name, tonumber(amount) or 0, 'jobrep') end
function Act.GetRep(st, name) return (Data.part(st, 'metadata').rep or {})[name] or 0 end

-- ------------------------------------------------------------ the rest

function Act.Notify(st, text, kind, length) TriggerClientEvent('QBCore:Notify', st.source, text, kind, length) end
function Act.GetPlayerData(st) return Data.get(st) end
function Act.Logout(st) Acts.logout(st) end

function Act.GetName(st)
    local c = Data.part(st, 'who').charinfo
    return c.firstname .. ' ' .. c.lastname
end

-- everything is kept as it happens
function Act.Save() return true end

--- Scripts call this to have everyone read the player again: with a name
--- only that part.
function Act.UpdateClient(st, key)
    if key == nil then
        Data.sendAll(st)
        Data.sayAll(st)
    elseif type(key) == 'string' and key ~= 'all' then
        local value = Data.get(st)[key]
        TriggerEvent('QBCore:Server:OnPlayerUpdated', st.source, key, value)
        TriggerClientEvent('QBCore:Client:OnPlayerUpdated', st.source, key, value)
    end
    return true
end
Act.UpdatePlayerData = Act.UpdateClient

local CORE_PART = { money = true, job = true, gang = true, items = true, charinfo = true, citizenid = true, license = true, source = true }

--- A value of a script's own stays in PlayerData until the player leaves.
function Act.SetPlayerData(st, key, value, mark, at)
    if key == 'metadata' and type(value) == 'table' then
        for k, v in pairs(value) do
            if not Util.same(Data.part(st, 'metadata')[k], v) then Act.SetMetaData(st, k, v) end
        end
        return true
    end
    if key == 'items' then return Act.SetInventory(st, value, nil, mark, at) end
    if type(key) ~= 'string' or CORE_PART[key] then
        local script = Bridge.caller()
        Bridge.warn(script .. '|SetPlayerData', ('%s calls SetPlayerData("%s"): use AddMoney, SetJob, AddItem and the like.'):format(script, tostring(key)))
        return false
    end
    st.own = st.own or {}
    st.own[key] = value
    Data.tellOwn(st, key, value)
    return true
end

local function extra(st)
    st.extra = st.extra or { mark = 0, methods = {}, fields = {} }
    st.extra.mark = st.extra.mark + 1
    return st.extra
end

--- A function that every script finds on this player from now on.
function Act.AddMethod(st, name, handler)
    if type(name) ~= 'string' or not Util.isFunction(handler) then return false end
    extra(st).methods[name] = handler
    return true
end

--- A value that every script finds on this player from now on.
function Act.AddField(st, name, value)
    if type(name) ~= 'string' or Util.isFunction(value) then return false end
    extra(st).fields[name] = value
    return true
end

-- ------------------------------------------------------------ the player object

local NAMES = {}
for name in pairs(Act) do NAMES[#NAMES + 1] = name end
table.sort(NAMES)

--- The names of Player.Functions.
function Data.functionNames() return NAMES end

--- The functions of a player for a script that keeps the object: they work
--- as long as the player has the same character.
local function functions(st)
    if st.functions then return st.functions end
    local out = {}
    for _, name in ipairs(NAMES) do
        local fn = Act[name]
        out[name] = function(...)
            if not Players.isCurrent(st) then return false end
            return fn(st, ...)
        end
    end
    st.functions = out
    return out
end

--- The Player object of QB scripts, or nil. Scripts call the functions on
--- it and in its Functions.
function PlayerObject(st)
    if not st then return nil end
    local out, all, more = {}, {}, st.extra
    for name, fn in pairs(functions(st)) do all[name] = fn end
    -- these know which bag this object has
    local mark, at = Given.give(st)
    function all.SetInventory(items, quiet) return Players.isCurrent(st) and Act.SetInventory(st, items, quiet, mark, at) end
    function all.SetPlayerData(key, value) return Players.isCurrent(st) and Act.SetPlayerData(st, key, value, mark, at) end
    if more then
        for name, fn in pairs(more.methods) do all[name] = fn end
        for name, value in pairs(more.fields) do out[name] = value end
    end
    for name, fn in pairs(all) do out[name] = fn end
    out.PlayerData, out.Functions, out.Offline = Data.get(st), all, false
    return out
end

-- ------------------------------------------------------------ the short way (link/server.lua)

-- PlayerData for a script that knows the items of `bagMark` already: then
-- they are left out. `one`: it is about this player, not about a list of
-- all. Returns the data, the character, the bag's mark and
-- how often something was added to the player.
function Data.view(source, character, bagMark, one)
    local st = Players.get(source)
    if not st then return nil end
    local mark = Given.give(st)
    local same = character == st.characterId and bagMark == mark
    local data = Data.get(st, same)
    if one then Players.freshen(st) end
    return data, st.characterId, mark, st.extra and st.extra.mark or 0
end

--- What scripts added to the player: functions and values.
function Data.more(source)
    local st = Players.get(source)
    local extra = st and st.extra
    return extra and extra.methods or {}, extra and extra.fields or {}
end

--- One of Player.Functions, for the character the script means.
function Data.act(source, character, name, ...)
    local st = Players.get(source)
    if not st or st.characterId ~= character or not Act[name] then return false end
    return Act[name](st, ...)
end
