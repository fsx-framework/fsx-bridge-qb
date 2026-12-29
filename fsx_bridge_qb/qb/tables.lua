-- SPDX-License-Identifier: Apache-2.0
-- QBCore.Shared on both sides: the jobs, gangs and items of fsx.toml as
-- scripts know them, and the vehicles and locations of config.lua.

Shared = { Jobs = {}, Gangs = {}, Items = {}, StarterItems = {}, ForceJobDefaultDutyAtLogin = false, QBJobsStatus = false }
for name, fn in pairs(load(LoadResourceFile(Bridge.NAME, 'qb/helpers.lua'), '@qb/helpers.lua')()) do Shared[name] = fn end

Tables = {}

--- A copy of what the owner's file says, for what the core has no place for.
local function base(list, name)
    local out = {}
    for k, v in pairs(Owner.entry(list, name) or {}) do out[k] = v end
    return out
end

--- What the owner's file says of a grade.
local function ownGrade(entry, grade)
    local grades = entry and entry.grades
    return type(grades) == 'table' and (grades[tostring(grade)] or grades[grade]) or nil
end

--- Whether scripts see the grade as a boss. Every group of the core has a
--- grade that manages it; the owner's file may say that none is a boss.
function Tables.isBoss(id, def, grade)
    local entry = Owner.entry('Jobs', id) or Owner.entry('Gangs', id)
    local own = ownGrade(entry, grade)
    if own then return own.isboss == true end
    return Catalog.isBoss(def, grade)
end

--- 'leo', 'ems' and so on.
function Tables.jobType(id)
    local entry = Owner.entry('Jobs', id)
    return Config.JobTypes[id] or entry and entry.type or 'none'
end

local function groups(kind, isJob)
    local out = {}
    -- also those that fsx.toml lacks: scripts read them. Players get only what
    -- a script adds while the server runs (qb/server/made.lua).
    for id, entry in pairs(Owner.shared()[isJob and 'Jobs' or 'Gangs'] or {}) do out[id] = entry end
    for id, def in pairs(Catalog.groups) do
        if def.type == kind then
            local grades, offDuty = {}, false
            for _, g in ipairs(def.grades or {}) do
                grades[tostring(g.grade)] = {
                    name = g.label, isboss = Tables.isBoss(id, def, g.grade) or nil, payment = isJob and Bridge.major(g.salary) or nil,
                }
                offDuty = offDuty or (tonumber(g.offDutyPay) or 0) > 0
            end
            out[id] = base(isJob and 'Jobs' or 'Gangs', id)
            out[id].label, out[id].grades = def.label, grades
            if isJob then
                out[id].type, out[id].defaultDuty, out[id].offDutyPay = Tables.jobType(id), def.defaultDuty == true, offDuty
            end
        end
    end
    local none = isJob and Config.NoJob or Config.NoGang
    out[none.name] = out[none.name] or {
        label = none.label, grades = { ['0'] = { name = none.grade or 'none', payment = isJob and 0 or nil } },
        type = isJob and 'none' or nil, defaultDuty = isJob or nil, offDutyPay = isJob and false or nil,
    }
    return out
end

--- AMMO_PISTOL for a weapon that takes pistol_ammo.
function Tables.ammoType(weapon)
    local name = weapon.ammoItem and Items.name(weapon.ammoItem)
    return name and 'AMMO_' .. (name:match('^(.+)_ammo$') or name:match('^ammo_(.+)$') or name):upper() or nil
end

local function item(def)
    local weapon, name = def.weapon, Items.name(def.id)
    local out = base('Items', name)
    out.name, out.label, out.weight, out.unique, out.useable = name, def.label, def.massG, def.unique == true, def.use ~= nil
    out.type = weapon and 'weapon' or out.type or 'item'
    out.ammotype = out.ammotype or weapon and Tables.ammoType(weapon) or nil
    if not out.image or name ~= def.id then out.image = Config.ItemImage:format(def.id) end
    if out.shouldClose == nil then out.shouldClose = true end
    out.description = out.description or ''
    return out
end

--- An item in a bag as scripts get it.
function Tables.view(item) return item end

local byId = {}

--- The shared entry of an item of fsx.toml.
function Tables.item(id) return byId[id] end

local function weapons()
    local out = {}
    for hash, entry in pairs(Owner.shared().Weapons or {}) do out[hash] = entry end
    for _, def in pairs(Catalog.items) do
        if def.weapon and def.weapon.hash then
            local hash = GetHashKey(def.weapon.hash)
            out[hash] = out[hash] or {
                name = def.weapon.hash:lower(), label = def.label, weapontype = def.weapon.throwable and 'Throwable' or 'Weapon',
                ammotype = Tables.ammoType(def.weapon), damagereason = 'Killed',
            }
        end
    end
    return out
end

--- Make them again from what the core says now.
function Tables.refresh()
    byId = {}
    local items, own = {}, Owner.shared()
    -- also those that fsx.toml lacks: scripts read them, nobody can get one
    for name, entry in pairs(own.Items or {}) do items[name] = entry end
    for id, def in pairs(Catalog.items) do
        byId[id] = item(def)
        items[byId[id].name] = byId[id]
    end
    Shared.Items = items
    Shared.Jobs, Shared.Gangs = groups(Config.JobType, true), groups(Config.GangType, false)
    Shared.Weapons = weapons()
    Shared.Vehicles, Shared.VehicleHashes = {}, {}
    for model, v in pairs(own.Vehicles or {}) do
        Shared.Vehicles[model], Shared.VehicleHashes[v.hash or GetHashKey(model)] = v, v
    end
    for model, v in pairs(Config.SharedVehicles) do
        local entry = {
            model = model, spawncode = model, name = v.name or model, brand = v.brand or '', price = v.price or 0,
            category = v.category or 'sedans', type = v.type or 'automobile', shop = v.shop or 'pdm', hash = GetHashKey(model),
        }
        Shared.Vehicles[model], Shared.VehicleHashes[entry.hash] = entry, entry
    end
    Shared.Locations = {}
    for _, list in ipairs({ own.Locations or {}, Config.SharedLocations }) do
        for name, place in pairs(list) do Shared.Locations[name] = place end
    end
end

--- QBCore.Config, for scripts that read it. The core has the real rules for
--- pay, needs and the first place of a player: changing it does nothing.
function Tables.config()
    local types, kept, rights = {}, {}, {}
    for moneyType in pairs(Config.Money) do
        types[moneyType] = 0
        kept[#kept + 1] = moneyType
    end
    for _, moneyType in ipairs(Config.OwnMoney or {}) do
        if not types[moneyType] then types[moneyType], kept[#kept + 1] = 0, moneyType end
    end
    for right in pairs(Config.Permissions) do rights[#rights + 1] = right end
    return {
        MaxPlayers = GetConvarInt('sv_maxclients', 48), DefaultSpawn = vector4(-1035.71, -2731.87, 12.86, 0.0),
        UpdateInterval = 5, StatusInterval = 5000,
        Money = { MoneyTypes = types, DontAllowMinus = kept, MinusLimit = 0, PayCheckTimeOut = 10, PayCheckSociety = false },
        Player = {
            HungerRate = 4.2, ThirstRate = 3.8, MaxWeight = 0, MaxInvSlots = 0,
            Bloodtypes = { 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-' },
            PlayerDefaults = { cid = 1, money = types, optin = true, charinfo = {}, metadata = Util.copy(Config.Metadata), items = {} },
        },
        Server = {
            Closed = false, ClosedReason = '', Uptime = 0, Whitelist = false, WhitelistPermission = 'admin', PVP = true, Discord = Config.Discord or '',
            CheckDuplicateLicense = true, Permissions = rights,
        },
        Commands = { OOCColor = { 255, 151, 133 } },
        Notify = { NotificationStyling = { group = false, position = 'right', progress = true }, VariantDefinitions = {} },
    }
end
