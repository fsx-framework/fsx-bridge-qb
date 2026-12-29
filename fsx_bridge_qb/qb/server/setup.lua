-- SPDX-License-Identifier: Apache-2.0
-- What `setup` writes beside the items: the garages that scripts use, and
-- from the owner's files in setup/shared the items, jobs and gangs that
-- fsx.toml does not have.

local MOST = 100       -- the most units the core keeps in one slot
local LONGEST = 48     -- letters in a label

local function text(value, fallback)
    local out = tostring(value or fallback):gsub('[%c"\\]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if out == '' then out = fallback end
    local cut = utf8.offset(out, LONGEST + 1)
    return '"' .. (cut and out:sub(1, cut - 1) or out) .. '"'
end

local function names(list)
    local out = {}
    for name, entry in pairs(type(list) == 'table' and list or {}) do
        if type(name) == 'string' and type(entry) == 'table' then out[#out + 1] = name end
    end
    table.sort(out)
    return out
end

local function valid(id)
    return #id <= LONGEST and id:match('^[a-z][a-z0-9._-]*$') ~= nil
end

local function item(out, id, entry, ammo)
    local unique = entry.unique == true or entry.type == 'weapon'
    local mass = math.min(1000000, math.max(1, Util.int(Util.round(entry.weight)) or 1))
    out[#out + 1] = ''
    out[#out + 1] = ('[items."%s"]'):format(id)
    out[#out + 1] = ('label = %s'):format(text(entry.label, id))
    out[#out + 1] = ('mass_g = %d'):format(mass)
    out[#out + 1] = ('stack_limit = %d'):format(unique and 1 or MOST)
    if unique then out[#out + 1] = 'unique = true' end
    if entry.type == 'weapon' then
        local uses = entry.ammotype and ammo[tostring(entry.ammotype):upper()]
        out[#out + 1] = ('weapon = { hash = "%s"%s }'):format(id:upper(), uses and (', ammo_item = "%s"'):format(uses) or '')
    end
    if entry.type == 'weapon' and Weapons.wanted() or entry.type ~= 'weapon' and entry.useable then
        out[#out + 1] = ('use = { consume = 0, handler = "%s" }'):format(Bridge.NAME)
    end
    return unique
end

--- AMMO_PISTOL -> the item that is its ammunition.
local function ammunition(items)
    local out = {}
    for name in pairs(items) do
        local kind = type(name) == 'string' and name:match('^(.+)_ammo$')
        if kind then out['AMMO_' .. kind:upper()] = Items.id(name) end
    end
    return out
end

local function addItems(out, items)
    local added, ammo = {}, ammunition(items)
    for _, name in ipairs(names(items)) do
        local id = Items.id(name)
        if not Catalog.items[id] and added[id] == nil then
            if valid(id) then
                added[id] = item(out, id, items[name], ammo)
            else
                out[#out + 1] = ('# %s: this name cannot be an item'):format(text(name, '?'))
            end
        end
    end
    return added
end

--- The grades from 0 on, as the core wants them.
local function grades(entry)
    local list = {}
    for key, g in pairs(type(entry.grades) == 'table' and entry.grades or {}) do
        local n = Util.int(tonumber(key))
        if n and n >= 0 and type(g) == 'table' then list[#list + 1] = { n = n, g = g } end
    end
    table.sort(list, function(a, b) return a.n < b.n end)
    return list
end

local function group(out, id, entry, kind)
    local list = grades(entry)
    if #list == 0 then return end
    local boss = #list - 1
    for i = #list, 1, -1 do if list[i].g.isboss then boss = i - 1 end end
    out[#out + 1] = ''
    out[#out + 1] = ('[groups."%s"]'):format(id)
    out[#out + 1] = ('label = %s'):format(text(entry.label, id))
    out[#out + 1] = ('type = "%s"'):format(kind)
    out[#out + 1] = ('manager_min_grade = %d'):format(boss)
    out[#out + 1] = 'account = true'
    if kind == Config.JobType and entry.defaultDuty then out[#out + 1] = 'default_duty = true' end
    out[#out + 1] = ('[groups."%s".grades]'):format(id)
    for i, row in ipairs(list) do
        if row.n ~= i - 1 then out[#out + 1] = ('# this was grade %d'):format(row.n) end
        local pay = Bridge.minor(row.g.payment)
        out[#out + 1] = ('"%d" = { label = %s%s }'):format(i - 1, text(row.g.name, 'Grade ' .. i - 1), pay and (', salary = "%s"'):format(pay) or '')
    end
end

local function addGroups(out, list, kind, none)
    for _, name in ipairs(names(list)) do
        if name ~= none and not Catalog.groups[name] then
            if valid(name) then
                group(out, name, list[name], kind)
            else
                out[#out + 1] = ('# %s: this name cannot be a job or a gang'):format(text(name, '?'))
            end
        end
    end
end

--- The licences that scripts gave and fsx.toml does not have.
local function addLicences(out)
    local missing = Bridge.missing.licence
    if not next(missing) then return end
    out[#out + 1] = ''
    out[#out + 1] = '# Licences that scripts give.'
    for _, id in ipairs(names(missing)) do
        out[#out + 1] = ('[licenses."%s"]'):format(id)
        out[#out + 1] = ('label = %s'):format(text(missing[id].label, id))
    end
end

--- The garages in which scripts parked vehicles (sql/vehicles.lua).
local function addGarages(out)
    local list = {}
    for id in pairs(VehicleRows.missing) do list[#list + 1] = ('"%s"'):format(id) end
    if #list == 0 then return end
    table.sort(list)
    for _, line in ipairs({
        '', '# Garages that scripts use and fsx.toml does not have. Put them into the',
        '# list `garages` that your table [vehicles] has already, or give them the',
        '# name of one of yours in Config.Garages (docs/configuration.md).', '# ' .. table.concat(list, ', '),
    }) do out[#out + 1] = line end
end

function Bridge.moreSetup()
    local own, garages = Owner.shared(), {}
    local out = { '', '# From your files in setup/shared.' }
    addLicences(garages)
    addGarages(garages)
    local added = addItems(out, own.Items or {})
    addGroups(out, own.Jobs, Config.JobType, Config.NoJob.name)
    addGroups(out, own.Gangs, Config.GangType, Config.NoGang.name)
    if #out == 2 then out = {} end
    table.move(garages, 1, #garages, #out + 1, out)
    return out, added, Weapons.wanted() and Weapons.open() or {}
end
