-- SPDX-License-Identifier: Apache-2.0
-- PlayerData of a player. Each part is made when it is asked for and kept
-- until the core says that it changed.

Data = {}

-- a field of the core -> the parts made from it
Players.uses = {
    profile = { 'who' }, job = { 'job' }, groups = { 'job', 'gang' }, primaries = { 'job', 'gang' },
    balance = { 'money' }, accounts = { 'money' }, status = { 'metadata' }, session = { 'metadata' },
    licenses = { 'metadata' }, meta = { 'metadata', 'who', 'money' }, items = { 'items' },
}

--- The name that scripts know a character by.
function Players.idFor(st) return Data.part(st, 'who').citizenid end

local NEEDS_AGE = 5000 -- ms that hunger and thirst may be old

--- How each part is made.
local build = {}
Data.build, Data.EXTRA = build, {}

--- The same for all characters of the account (F.GetIdentifier).
local function licenseOf(st)
    local real = Config.RealIdentifiers and GetPlayerIdentifierByType(tostring(st.source), 'license')
    if real then return real end
    local account = FSX.accountRef(st.source)
    return Config.IdentifierPrefix .. (account and account:gsub('^acct_', '') or st.characterId)
end

function build.who(st)
    local profile = Players.field(st, 'profile') or {}
    local numbers = profile.numbers or {}
    local first, last = profile.firstName, profile.lastName
    if not first then first, last = (profile.displayName or ''):match('^(%S*)%s*(.*)$') end
    local papers = {
        firstname = first or '', lastname = last or '', birthdate = profile.birthDate or '',
        gender = Config.Gender[profile.gender or 'male'] or 0, nationality = profile.nationality or '',
        phone = numbers[Config.Numbers.phone] or '', account = numbers[Config.Numbers.account] or '',
        cid = Util.int(profile.slot) or 1, backstory = '',
    }
    -- what scripts wrote beside it (qb/server/sql/players.lua)
    for key, value in pairs(st.meta[PlayerRows.PAPERS] or {}) do
        if papers[key] == nil or key == 'backstory' then papers[key] = Util.copy(value) end
    end
    return {
        citizenid = numbers[Config.Numbers.citizen] or st.characterId,
        cid = Util.int(profile.slot) or 1,
        license = licenseOf(st),
        name = GetPlayerName(st.source),
        charinfo = papers,
    }
end

function build.job(st)
    local made = Made.of(st, 'job')
    if made then return made end
    local id, grade = Acts.primary(st, Config.JobType)
    if not id then
        return {
            name = Config.NoJob.name, label = Config.NoJob.label, payment = 0, type = 'none', onduty = true, isboss = false,
            grade = { name = Config.NoJob.grade, level = 0, payment = 0, isboss = false },
        }
    end
    local def, g = Catalog.grade(id, grade)
    local pay, boss, duty = g and Bridge.major(g.salary) or 0, Tables.isBoss(id, def, grade), Players.expected(st, 'duty')
    if duty == nil then duty = Players.field(st, 'job').duty == true end
    return {
        name = id, label = def and def.label or id, payment = pay, type = Tables.jobType(id),
        onduty = duty, isboss = boss,
        grade = { name = g and g.label or tostring(grade), level = grade, payment = pay, isboss = boss },
    }
end

function build.gang(st)
    local made = Made.of(st, 'gang')
    if made then return made end
    local id, grade = Acts.primary(st, Config.GangType)
    if not id then
        return { name = Config.NoGang.name, label = Config.NoGang.label, isboss = false, grade = { name = 'none', level = 0, isboss = false } }
    end
    local def, g = Catalog.grade(id, grade)
    local boss = Tables.isBoss(id, def, grade)
    return { name = id, label = def and def.label or id, isboss = boss, grade = { name = g and g.label or tostring(grade), level = grade, isboss = boss } }
end

function build.money(st)
    return Acts.money(st)
end

local function needs(st, meta)
    for key, id in pairs(Config.MetaStatus) do meta[key] = Acts.status(st, id) or meta[key] end
    st.needsAt = GetGameTimer()
end

function build.metadata(st)
    local meta = Util.copy(Config.Metadata)
    for k, v in pairs(st.meta) do
        if k ~= PlayerRows.PAPERS and k ~= Acts.PURSE and k ~= Made.KEYS.job and k ~= Made.KEYS.gang then meta[k] = Util.copy(v) end
    end
    local session = Players.field(st, 'session') or {}
    for key, flag in pairs(Config.MetaState) do
        local wanted = Players.expected(st, 'state.' .. flag)
        if wanted == nil then wanted = session[flag] == true end
        meta[key] = wanted
    end
    local armour = Players.expected(st, 'armour') or session.armour
    if armour then meta.armor = armour end
    local licences = Players.field(st, 'licenses')
    if licences then
        meta.licences = meta.licences or {}
        for name, id in pairs(Config.Licences) do
            local wanted = Players.expected(st, 'licence.' .. id)
            if wanted == nil and licences[id] then wanted = Players.licenceCounts(licences[id]) end
            if wanted ~= nil then meta.licences[name] = wanted end
        end
    end
    needs(st, meta)
    return meta
end

--- One stack as scripts know an item, with `amount` when it is not all.
function Data.item(stack, amount)
    local shared = Tables.item(stack.itemId)
    local out = {}
    for k, v in pairs(shared or { name = Items.name(stack.itemId), label = stack.label, weight = 0, type = 'item' }) do out[k] = v end
    out.amount, out.slot, out.info = amount or stack.quantity, stack.slot, Items.info(stack.metadata, stack.itemId)
    return Tables.view(out)
end

function build.items(st)
    local out = {}
    for slot, amount in pairs(Players.amounts(st)) do
        if amount > 0 then out[slot] = Data.item(st.stacks[slot], amount) end
    end
    return out
end

--- One part of PlayerData. Do not change it.
function Data.part(st, name)
    local value = st.cache[name]
    if not value then
        value = build[name](st)
        st.cache[name] = value
    elseif name == 'metadata' and GetGameTimer() - st.needsAt > NEEDS_AGE then
        needs(st, value)
    end
    return value
end

local function position(session)
    local p = session and session.position
    if not p then return nil end
    return { x = p.x, y = p.y, z = p.z, w = p.heading or p.w or 0.0 }
end

--- PlayerData. `bare` leaves the items out.
function Data.get(st, bare)
    local who = Data.part(st, 'who')
    local session = Players.field(st, 'session')
    local data = {
        source = st.source, citizenid = who.citizenid, cid = who.cid, license = who.license, name = who.name,
        charinfo = who.charinfo, money = Data.part(st, 'money'), job = Data.part(st, 'job'), gang = Data.part(st, 'gang'),
        metadata = Data.part(st, 'metadata'), items = not bare and Data.part(st, 'items') or nil,
        position = position(session), optin = Data.optin(st),
    }
    for key, value in pairs(st.own or {}) do data[key] = value end
    for _, name in ipairs(Data.EXTRA) do data[name] = Data.part(st, name) end
    return data
end

-- ------------------------------------------------------------ what a script sets and the core keeps

--- Whether scripts see this licence with the player.
function Stores.licensed(st, name)
    return (Data.part(st, 'metadata').licences or {})[name] == true
end

--- Say once that fsx.toml lacks a licence, or why else the core refused.
local function refused(id, err)
    if type(err) ~= 'table' or err.code ~= 'INVALID_ARGUMENT' then return Bridge.explain('licences', err) end
    Bridge.missing.licence[id] = { label = id:sub(1, 1):upper() .. id:sub(2) }
    Bridge.warn('licence|' .. id, ('fsx.toml has no licence "%s": only scripts know who has it. Type %s setup in the console for the lines to add.'):format(id, Bridge.NAME))
end

--- A script gives or takes licences: those that fsx.toml has are issued or
--- revoked in the core, the others stay with the metadata.
function Data.setLicences(st, wanted)
    if type(wanted) ~= 'table' then return end
    local before = Data.part(st, 'metadata').licences or {}
    for name, id in pairs(Config.Licences) do
        local on = wanted[name] == true
        if wanted[name] ~= nil and on ~= (before[name] == true) then
            local done = Players.expect(st, 'licence.' .. id, on, 'licenses')
            CreateThread(function()
                local receipt, err = Bridge.commit(nil, function(op)
                    local input = { characterId = st.characterId, licenseId = id, reason = 'script' }
                    if on then return FSX.licenses.issue(nil, input, op) end
                    return FSX.licenses.revoke(nil, input, op)
                end)
                done()
                if not receipt then return refused(id, err) end
                Players.touch(st, { 'licenses' })
            end)
        end
    end
    Players.setMeta(st, 'licences', wanted)
end

local ARMOUR_EVERY = 5500 -- ms: the core takes one save in five seconds

--- The armour that a script sets, as part of what the core saves.
function Data.setArmour(st, value)
    st.armourDone = Players.expect(st, 'armour', Util.int(Util.round(math.max(0, math.min(100, tonumber(value))))), 'session')
    if st.savingArmour then return end
    st.savingArmour = true
    CreateThread(function()
        while st.armourDone and Players.isCurrent(st) do
            local done = st.armourDone
            local _, err = FSX.session.save(st.actor, { armour = Players.expected(st, 'armour') })
            Bridge.explain('session', err)
            if not err and done == st.armourDone then
                st.armourDone = nil
                Players.touch(st, { 'session' })
                done()
            end
            Wait(ARMOUR_EVERY)
        end
        st.savingArmour = false
    end)
end

--- Every new weapon has a number and a condition.
function Items.fresh(def, info)
    if not def.weapon or def.weapon.throwable then return info end
    local out = Util.copy(info) or {}
    if not (out.serie or out.serial) then
        out.serie = ('%s%s%s%s%s%s'):format(Shared.RandomInt(2), Shared.RandomStr(3), Shared.RandomInt(1), Shared.RandomStr(2), Shared.RandomInt(3), Shared.RandomStr(4))
    end
    out.quality = out.quality or out.durability or 100
    return out
end

local function isWeapon(id)
    local def = Catalog.items[id]
    return def ~= nil and def.weapon ~= nil
end

--- Weapons have `serial` and `durability` in FSX, `serie` and `quality` in
--- QB scripts. The condition is a whole number there, so a fraction is kept
--- beside it.
function Items.toScript(info, id)
    if not isWeapon(id) then return info end
    info.serie = info.serie or info.serial
    local whole, exact = tonumber(info.durability), tonumber(info.quality)
    if whole and (not exact or math.floor(exact) ~= whole) then info.quality = whole end
    return info
end

function Items.toCore(info, id)
    if not isWeapon(id) then return info end
    info.serial, info.serie = info.serie or info.serial, nil
    local exact = tonumber(info.quality)
    if exact then
        info.durability = math.max(0, math.min(100, math.floor(exact)))
        if exact == info.durability then info.quality = nil end
    end
    return info
end

-- ------------------------------------------------------------ telling the player's side

local EVENT = Bridge.NAME .. ':data'

--- One value of a script's own.
function Data.tellOwn(st, key, value)
    if value ~= nil then TriggerClientEvent(EVENT, st.source, { [key] = value }, false) end
end

--- All of it, when the character is ready.
function Data.sendAll(st)
    if next(Owner.added) then TriggerClientEvent(Bridge.NAME .. ':added', st.source, Owner.added) end
    local data = Data.get(st, true)
    st.sent = { job = data.job, gang = data.gang, money = data.money, metadata = Util.copy(data.metadata), who = Data.part(st, 'who') }
    for _, name in ipairs(Data.EXTRA) do st.sent[name] = data[name] end
    data.bag = Wire.bag(st, true)
    TriggerClientEvent(EVENT, st.source, data, true)
end
Players.on.tell = Data.sendAll

--- Tell the server scripts about all of it.
function Data.sayAll(st)
    local data = Data.get(st)
    TriggerEvent('QBCore:Player:SetPlayerData', data)
    TriggerEvent('QBCore:Server:OnPlayerUpdated', st.source, 'all', data)
    TriggerEvent('QBCore:Server:OnJobUpdate', st.source, data.job)
    TriggerEvent('QBCore:Server:OnGangUpdate', st.source, data.gang)
end

Data.PARTS = { 'who', 'job', 'gang', 'money', 'metadata' }

--- Only the parts that are different from what was sent before. Returns
--- them.
function Data.send(st, fields)
    local affected, parts, sent = {}, {}, {}
    for f in pairs(fields) do
        for _, name in ipairs(Players.uses[f] or {}) do affected[name] = true end
    end
    for _, name in ipairs(Data.PARTS) do
        if affected[name] then
            local value = Data.part(st, name)
            if not Util.same(value, st.sent[name]) then
                if name == 'metadata' then sent.meta = Wire.change(st.sent[name], value) else sent[name] = value end
                st.sent[name] = name == 'metadata' and Util.copy(value) or value
                if name == 'who' then
                    for k, v in pairs(value) do parts[k] = v end
                else
                    parts[name] = value
                end
            end
        end
    end
    if affected.items then sent.bag = Wire.bag(st) end
    if next(sent) then TriggerClientEvent(EVENT, st.source, sent, false) end
    return parts
end

-- ------------------------------------------------------------ hunger and thirst

local TELL_NEEDS = 60000 -- ms

--- They fall by themselves, and the core says nothing about it: tell the
--- player's side when one is a whole point lower.
CreateThread(function()
    while true do
        Wait(TELL_NEEDS)
        for _, st in ipairs(Players.all()) do
            local told = st.sent and st.sent.metadata or {}
            for key, id in pairs(Config.MetaStatus) do
                local now = Acts.status(st, id)
                if now and math.abs(now - (tonumber(told[key]) or 0)) >= 1 then
                    st.needsAt = 0
                    Players.announce(st, { 'status' })
                    break
                end
            end
        end
    end
end)
