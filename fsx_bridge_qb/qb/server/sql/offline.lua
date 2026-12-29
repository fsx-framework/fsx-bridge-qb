-- SPDX-License-Identifier: Apache-2.0
-- Characters who are not playing, from their row in the table `players`.
-- Money, jobs and gangs change in the core at once. Metadata waits in the
-- table `bridge_players` until the character plays again.

Offline = {}

local function decode(text)
    local ok, value = pcall(json.decode, text or 'null')
    return ok and type(value) == 'table' and value or {}
end

local function characterOf(citizenid)
    local found = FSX.character.lookup({ kind = Config.Numbers.citizen, value = citizenid })
    return found and found.characterId or nil
end

local function told(api, receipt, err)
    if not receipt then Bridge.explain(api, err) end
    return receipt ~= nil
end

-- ------------------------------------------------------------ money

--- Pay (`up`) or charge the character.
local function move(row, moneyType, amount, reason, up)
    local kind, minor, id = Acts.kind(moneyType), Bridge.minor(amount), characterOf(row.citizenid)
    if not kind or not minor or not id then return false end
    local call = up and FSX.money.payAny or FSX.money.chargeAny
    if not call then return false end
    return told('money of offline players', Bridge.commit(nil, function(op)
        return call({ characterId = id, kind = kind, amount = minor, reason = Bridge.reason(reason) }, op)
    end))
end

-- ------------------------------------------------------------ jobs and gangs

local function setGroup(row, column, kind, none, name, grade)
    if not Acts.allowed('SetJob') then return false end
    local id, before = characterOf(row.citizenid), decode(row[column])
    if not id then return false end
    local old = before.name ~= none.name and not Made.entry(column, before.name) and before.name or nil
    local level = type(before.grade) == 'table' and Util.int(before.grade.level) or 0
    local function staff(call, input)
        input.targetId, input.reason = id, 'script'
        return told('changing a job', Bridge.commit(nil, function(op) return call(input, op) end))
    end
    name = type(name) == 'string' and name:lower() or none.name
    if name == none.name then return old == nil or staff(FSX.groups.removeAny, { groupId = old, expectedGrade = level }) end
    local def, g = Catalog.grade(name, Util.int(grade) or 0)
    if not def or def.type ~= kind or not g then return false end
    if old == name and level == g.grade then return true end
    if not staff(FSX.groups.assignAny, { groupId = name, grade = g.grade, expectedGrade = old == name and level or 'absent' }) then return false end
    if old == name then return true end
    staff(FSX.groups.setPrimaryAny, { groupId = name })
    if old and Config.OneJob then staff(FSX.groups.removeAny, { groupId = old, expectedGrade = level }) end
    return true
end

--- How a job or gang is written in a row.
local function described(column, name, grade)
    local none = column == 'job' and Config.NoJob or Config.NoGang
    local def, g = Catalog.grade(name, Util.int(grade) or 0)
    if not def or not g then
        return { name = none.name, label = none.label, payment = 0, type = 'none', onduty = true, isboss = false, grade = { name = none.grade or 'none', level = 0, isboss = false } }
    end
    local boss, pay = Tables.isBoss(name, def, g.grade), Bridge.major(g.salary or 0)
    return { name = name, label = def.label, payment = pay, type = Tables.jobType(name), onduty = false, isboss = boss, grade = { name = g.label, level = g.grade, payment = pay, isboss = boss } }
end

-- ------------------------------------------------------------ metadata

local single = Db.queue() -- one after the other: each writes all values

--- Keep values until the character plays again.
local function keep(row, key, value)
    local found = Db.run('single', 'SELECT later FROM bridge_players WHERE citizenid = ?', { row.citizenid })
    local all = decode(found and found.later)
    all[key] = value == nil and { gone = true } or { value = value }
    Db.run('query', 'INSERT INTO bridge_players (citizenid, later) VALUES (?, ?) ON DUPLICATE KEY UPDATE later = VALUES(later)', { row.citizenid, json.encode(all) })
end

local function later(...) return single(keep, ...) end

local function arrive(st)
    local id = Players.idFor(st)
    local found = Db.run('single', 'SELECT later FROM bridge_players WHERE citizenid = ?', { id })
    if not found or not found.later then return end
    for key, entry in pairs(decode(found.later)) do Act.SetMetaData(st, key, entry.value) end
    Players.saveNow(st)
    Db.run('query', 'UPDATE bridge_players SET later = NULL WHERE citizenid = ?', { id })
end

--- What was kept for a character who comes back.
function Offline.arrive(st) single(arrive, st) end

-- ------------------------------------------------------------ the object of a script

--- Give (or take) money of Config.OwnMoney.
local function turn(row, name, change)
    local money, own = decode(row.money), {}
    local value = change == change and Acts.sum(money[name], change)
    if not value then return false end
    money[name] = value
    for _, other in ipairs(Config.OwnMoney) do own[other] = tonumber(money[other]) end
    row.money = json.encode(money)
    later(row, Acts.PURSE, own)
    return true
end

--- Player.Functions.SetJob and SetGang. One that a script made is only kept
--- (qb/server/made.lua).
local function groupSetter(row, column, kind, none)
    return function(name, grade)
        name = type(name) == 'string' and name:lower() or none.name
        local kept = Made.entry(column, name) and Made.kept(column, name, grade)
        local had = Made.entry(column, decode(row[column]).name) ~= nil
        if kept then
            if not Acts.allowed('SetJob') then return false end
            if Config.OneJob and not had then setGroup(row, column, kind, none, none.name) end
        elseif not setGroup(row, column, kind, none, name, grade) then
            return false
        end
        if kept or had then later(row, Made.KEYS[column], kept or false) end
        row[column] = json.encode(kept and Made.view(column, kept) or described(column, name, grade))
        return true
    end
end

--- Player.Functions for a row. They change the core, and `row` with it.
function Offline.functions(row)
    local f = {}
    local function pay(up)
        return function(moneyType, amount, reason)
            local own = Acts.own(moneyType)
            if own then
                amount = tonumber(amount)
                return amount ~= nil and amount >= 0 and turn(row, own, up and amount or -amount)
            end
            local ok = move(row, moneyType, amount, reason, up)
            if ok then
                local money, key = decode(row.money), tostring(moneyType):lower()
                money[key] = (tonumber(money[key]) or 0) + (up and 1 or -1) * tonumber(amount)
                row.money = json.encode(money)
            end
            return ok
        end
    end
    f.AddMoney, f.RemoveMoney = pay(true), pay(false)
    function f.GetMoney(moneyType) return decode(row.money)[tostring(moneyType):lower()] end
    function f.SetMoney(moneyType, amount, reason)
        local now = tonumber(f.GetMoney(moneyType))
        amount = tonumber(amount)
        if not now or not amount or amount < 0 then return false end
        if amount == now then return true end
        return (amount > now and f.AddMoney or f.RemoveMoney)(moneyType, math.abs(amount - now), reason)
    end
    f.SetJob = groupSetter(row, 'job', Config.JobType, Config.NoJob)
    f.SetGang = groupSetter(row, 'gang', Config.GangType, Config.NoGang)
    function f.GetMetaData(key) return decode(row.metadata)[key] end
    function f.SetMetaData(key, value)
        if type(key) == 'table' then
            for k, v in pairs(key) do f.SetMetaData(k, v) end
            return
        end
        local all = decode(row.metadata)
        all[key] = value
        row.metadata = json.encode(all)
        later(row, key, value)
    end
    function f.GetName()
        local c = decode(row.charinfo)
        return ('%s %s'):format(c.firstname or '', c.lastname or '')
    end
    function f.SetInventory() return false end
    return f
end

--- Write the row back: what the core took is in it already, the rest is as
--- it was. `all`: the text of the script stands.
function Offline.settle(before, after, all)
    local row = all and after or before
    Db.run('query', 'UPDATE players SET money = ?, charinfo = ?, job = ?, gang = ?, metadata = ?, position = ?, inventory = ?, license = ?, name = ?, cid = ? WHERE citizenid = ?', {
        row.money, row.charinfo, row.job, row.gang, row.metadata, before.position, before.inventory, before.license, before.name, before.cid, before.citizenid,
    })
end

local PARTS = { 'money', 'job', 'gang', 'metadata' }

--- Write what is new in the row; `before` are the texts it had.
local function save(row, before)
    local set, values = {}, {}
    for _, key in ipairs(PARTS) do
        if row[key] ~= before[key] then set[#set + 1], values[#values + 1] = key .. ' = ?', row[key] end
    end
    if #set == 0 then return end
    values[#values + 1] = row.citizenid
    Mirror.alone(Db.run, 'query', ('UPDATE players SET %s WHERE citizenid = ?'):format(table.concat(set, ', ')), values)
end

--- The row with the money that the core has now: others pay somebody who is
--- away too.
local function paid(row)
    local id = row and FSX.money.balanceAny and characterOf(row.citizenid)
    local page = id and FSX.money.balanceAny({ characterId = id })
    if not page then return row end
    local money = decode(row.money)
    for name, kind in pairs(Config.Money) do
        if page.accounts[kind] then money[name] = Bridge.major(tonumber(page.accounts[kind]) or 0) end
    end
    row.money = json.encode(money)
    return row
end

local function object(row)
    if not row then return nil end
    local fns = Offline.functions(row)
    local data = {
        citizenid = row.citizenid, cid = row.cid, license = row.license, name = row.name,
        money = decode(row.money), charinfo = decode(row.charinfo), job = decode(row.job), gang = decode(row.gang),
        metadata = decode(row.metadata), position = decode(row.position), items = {},
    }
    for _, it in pairs(decode(row.inventory)) do
        if type(it) == 'table' and it.slot then data.items[it.slot] = it end
    end
    local out = { PlayerData = data, Functions = {}, Offline = true }
    for name, fn in pairs(Act) do
        out.Functions[name] = fns[name] and function(...)
            local before = { money = row.money, job = row.job, gang = row.gang, metadata = row.metadata }
            local answer = table.pack(fns[name](...))
            if name:find('^Set') or name:find('Money$') then
                for _, key in ipairs(PARTS) do data[key] = decode(row[key]) end
                save(row, before)
            end
            return table.unpack(answer, 1, answer.n)
        end or Bridge.refuse('Player.Functions.' .. name, 'the player is offline')
    end
    out.Functions.Save = function() return true end
    for name, fn in pairs(out.Functions) do out[name] = fn end
    return out
end

local function find(column, value)
    if type(value) ~= 'string' or not Mirror.wait() then return nil end
    return object(paid(Db.run('single', ('SELECT * FROM players WHERE %s = ? ORDER BY last_updated DESC LIMIT 1'):format(column), { value })))
end

function Offline.byCitizen(id) return find('citizenid', id) end
function Offline.byLicense(license) return find('license', license) end
