-- SPDX-License-Identifier: Apache-2.0
-- The table `players`: a copy of what the core knows, one row for each
-- character who has played since the bridge is here. What a script changes
-- in it is done in the core.

PlayerRows = { key = 'citizenid', columns = { citizenid = true }, closed = 'characters are made by the character script of FSX' }
Query.owned.players, Mirror.tables.players = true, PlayerRows

local TEXT = { 'money', 'charinfo', 'job', 'gang', 'position', 'metadata', 'inventory' }
local COLUMNS = { 'citizenid', 'cid', 'license', 'name', table.unpack(TEXT) }
for _, name in ipairs(COLUMNS) do PlayerRows.columns[name] = true end

local waiting, any = {}, false -- citizenid -> true (look again) or a last row to write
local kept = {}                -- citizenid -> what was written, for who is here

--- The row has to be written again. `whole`: also what looks the same.
function PlayerRows.touch(st, whole)
    local id = Players.idFor(st)
    if whole then kept[id] = nil end
    waiting[id], any = st, true
end

function PlayerRows.stale() return any end

-- ------------------------------------------------------------ a row

local function spot(st)
    local session = Players.field(st, 'session')
    local p = session and session.position
    return { x = p and p.x or 0.0, y = p and p.y or 0.0, z = p and p.z or 0.0, w = p and (p.heading or p.w) or 0.0 }
end

local function bag(st)
    local out = {}
    for _, slot in ipairs(Players.slots(st)) do
        local it = Data.part(st, 'items')[slot]
        if it then out[#out + 1] = { name = it.name, amount = it.amount, info = it.info or {}, type = it.type, slot = slot } end
    end
    return out
end

--- The values of a column, and what tells whether they are new.
local parts = {
    money = function(st) local v = Data.part(st, 'money') return v, v end,
    charinfo = function(st) local v = Data.part(st, 'who') return v.charinfo, v end,
    job = function(st) local v = Data.part(st, 'job') return v, v end,
    gang = function(st) local v = Data.part(st, 'gang') return v, v end,
    metadata = function(st) local v = Data.part(st, 'metadata') return v, v end,
    inventory = function(st) return bag(st), Data.part(st, 'items') end,
    position = function(st) return spot(st), Players.field(st, 'session') end,
}

--- The row of a player, or nil when it is as it was written.
local function rowOf(st)
    local who = Data.part(st, 'who')
    local old, row = kept[who.citizenid] or { from = {} }, { from = {} }
    row.citizenid, row.cid, row.license, row.name = who.citizenid, who.cid, who.license or '', who.name or ''
    local new = row.cid ~= old.cid or row.license ~= old.license or row.name ~= old.name
    for _, column in ipairs(TEXT) do
        local value, from = parts[column](st)
        row.from[column] = from
        row[column] = from ~= nil and old.from[column] == from and old[column] or json.encode(value)
        new = new or row[column] ~= old[column]
    end
    if not new then return nil end
    kept[who.citizenid] = row
    return row
end

local UPSERT
do
    local set = {}
    for i = 2, #COLUMNS do set[#set + 1] = ('%s = VALUES(%s)'):format(COLUMNS[i], COLUMNS[i]) end
    UPSERT = ('INSERT INTO players (%s) VALUES %%s ON DUPLICATE KEY UPDATE %s'):format(table.concat(COLUMNS, ', '), table.concat(set, ', '))
end
local ONE = '(' .. Db.marks(#COLUMNS) .. ')'
local TOGETHER = 16 -- rows in one text

local function save(rows)
    for from = 1, #rows, TOGETHER do
        local marks, values = {}, {}
        for i = from, math.min(from + TOGETHER - 1, #rows) do
            marks[#marks + 1] = ONE
            for _, column in ipairs(COLUMNS) do values[#values + 1] = rows[i][column] end
        end
        if not Db.run('query', UPSERT:format(table.concat(marks, ', ')), values) then
            for i = from, math.min(from + TOGETHER - 1, #rows) do kept[rows[i].citizenid] = nil end
        end
    end
end

function PlayerRows.flush()
    if not any then return end
    local list, rows = waiting, {}
    waiting, any = {}, false
    for _, entry in pairs(list) do
        local row = entry.citizenid and entry or Players.isCurrent(entry) and rowOf(entry)
        if row then rows[#rows + 1] = row end
    end
    save(rows)
end

--- The last row of somebody who leaves.
function PlayerRows.leave(st)
    local id = Players.idFor(st)
    local row = rowOf(st)
    kept[id] = nil
    if row or waiting[id] then waiting[id], any = row, any or row ~= nil end
end

-- ------------------------------------------------------------ what a script changed

local function read(text)
    local ok, value = pcall(json.decode, text or 'null')
    return ok and type(value) == 'table' and value or nil
end

local REASON = 'sql'
local change = {}

--- `who` changes the character: a player who is here (LivePlayer) or not
--- (Offline). Each answers whether it was done.
function change.money(who, before, after)
    local all = true
    for name, amount in pairs(after) do
        local old = tonumber(before[name]) or 0
        amount = tonumber(amount) or old
        if amount ~= old then
            local done
            if amount > old then done = who.AddMoney(name, amount - old, REASON) else done = who.RemoveMoney(name, old - amount, REASON) end
            all = done and all
        end
    end
    return all
end

local function level(group) return type(group.grade) == 'table' and Util.int(group.grade.level) or Util.int(group.grade) or 0 end

local function group(set)
    return function(who, before, after)
        if after.name ~= before.name or level(after) ~= level(before) then return who[set](after.name, level(after)) ~= false end
        if set == 'SetJob' and after.onduty ~= nil and after.onduty ~= before.onduty and who.SetJobDuty then who.SetJobDuty(after.onduty) end
        return true
    end
end
change.job, change.gang = group('SetJob'), group('SetGang')

function change.metadata(who, before, after)
    for key, value in pairs(after) do
        if not Util.same(before[key], value) then who.SetMetaData(key, value) end
    end
    return true
end

-- what the core knows of a character's papers; the rest is a script's own
local PAPERS = { firstname = true, lastname = true, birthdate = true, gender = true, nationality = true, phone = true, account = true, cid = true }

function change.charinfo(who, before, after)
    local all, own = true, {}
    for key, value in pairs(after) do
        if PAPERS[key] then
            all = all and tostring(value) == tostring(before[key])
        elseif key ~= 'backstory' or value ~= '' then
            own[key] = value
        end
    end
    if next(own) then who.SetMetaData(PlayerRows.PAPERS, own) end
    return all
end

function change.inventory(who, before, after)
    return Util.same(before, after) or who.SetInventory(after, nil, false) ~= false
end

-- the metadata that holds what scripts add to charinfo
PlayerRows.PAPERS = 'charinfo_more'

local function live(st)
    return setmetatable({}, { __index = function(_, name)
        return function(...) return Act[name](st, ...) end
    end })
end

--- Do in the core what is different. Columns of the scripts' own stay as
--- they are.
function PlayerRows.changed(before, after, script)
    local entry = FSX.find({ kind = Config.Numbers.citizen, value = before.citizenid })
    local st = entry and Players.get(entry.source)
    local who, all, touched = st and live(st) or Offline.functions(before), true, false
    for column, fn in pairs(change) do
        if before[column] ~= after[column] then
            local old, new = read(before[column]) or {}, read(after[column])
            touched = true
            local done = new ~= nil and fn(who, old, new)
            if not done then
                all = false
                Bridge.warn(('%s|players|%s'):format(script, column), ('%s changes %s of a character in the table players, which the core did not take.'):format(script, column))
            end
        end
    end
    for _, column in ipairs({ 'license', 'name', 'cid', 'position' }) do touched = touched or before[column] ~= after[column] end
    if st then
        if touched then PlayerRows.touch(st, true) end
    elseif touched then
        Offline.settle(before, after, all)
    end
    return all
end

function PlayerRows.removed(_, script)
    Bridge.warn(script .. '|players|delete', ('%s deletes a character in the table players: only the character script of FSX does that.'):format(script))
    return false
end
