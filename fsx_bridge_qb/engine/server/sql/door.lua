-- SPDX-License-Identifier: Apache-2.0
-- What scripts ask the database. A text without a table of the bridge goes
-- on to it. Before one that reads such a table, the table is brought up to
-- date. One that changes such a table runs too, and what it changed is
-- then done in the core; what the core refuses is put back.
--
-- The framework's files fill Mirror.tables[name]:
--   key               its column that never changes
--   columns           its columns that the core has a say in (name -> true)
--   flush(reading)    bring the table up to date, before a script reads or
--                     changes it
--   seen()            a script reads the table as it is now, may be missing
--   changed(before, after)   do in the core what changed in a row; returns
--                     whether all of it was done
--   begin(rows), finish()    around all changes of one text, may be missing
--   added(row)        a script added a row; false takes it away again
--   removed(row)      a script wants to delete a row; false keeps it
--   whole             a text that adds or changes compares the whole table

Mirror = { tables = {}, ready = false }

local locks = {}

--- Run `fn` while nobody else changes the bridge's tables.
local function alone(fn, ...)
    locks.all = locks.all or Db.queue()
    return locks.all(fn, ...)
end
Mirror.alone = alone

--- Wait until the tables are there. False at once on a server without a
--- database (`Mirror.off`).
function Mirror.wait()
    local tries = 0
    while not Mirror.ready and not Mirror.off and tries < 600 do
        Wait(50)
        tries = tries + 1
    end
    return Mirror.ready == true
end

local function flush(tables, reading)
    for name in pairs(tables) do Mirror.tables[name].flush(reading) end
end

--- Before a script reads: only what changed is written, and nobody waits
--- when nothing did.
local function refresh(tables)
    for name in pairs(tables) do
        local t = Mirror.tables[name]
        if not t.stale or t.stale() then
            alone(flush, tables, true)
            break
        end
    end
    for name in pairs(tables) do
        local t = Mirror.tables[name]
        if t.seen then t.seen() end
    end
end

-- ------------------------------------------------------------ writes

local function byKey(rows, key)
    local out = {}
    for _, row in ipairs(rows or {}) do out[row[key]] = row end
    return out
end

local function select(t, name, rows)
    if #rows == 0 then return {} end
    local keys = {}
    for i, row in ipairs(rows) do keys[i] = row[t.key] end
    return byKey(Db.run('query', ('SELECT * FROM %s WHERE %s IN (%s)'):format(name, t.key, Db.marks(#keys)), keys), t.key)
end

local function nothing(name, script, what)
    Bridge.warn(('%s|%s|%s'):format(script, name, what), ('%s: %s'):format(script, what))
    return { affectedRows = 0, changedRows = 0, insertId = 0, warningStatus = 0 }
end

local write = {}

--- Give rows the values that they had, here and in the core. It starts
--- from what the core has now: a part of the change may have been refused.
local function takeBack(t, name, rows, script)
    t.flush()
    local current = select(t, name, rows)
    for _, before in ipairs(rows) do
        local row, set, values = current[before[t.key]], {}, {}
        for column, value in pairs(row and before or {}) do
            if t.columns[column] and value ~= row[column] then set[#set + 1], values[#values + 1] = column .. ' = ?', value end
        end
        if #set > 0 then
            values[#values + 1] = before[t.key]
            Db.run('query', ('UPDATE %s SET %s WHERE %s = ?'):format(name, table.concat(set, ', '), t.key), values)
            t.changed(row, before, script)
        end
    end
end

function write.update(q, method, sql, values, script, undo)
    local t = Mirror.tables[q.target]
    local rows, err = Db.call('query', q.rows, Query.values(q, values), script)
    if err then return nil, err end
    local result
    result, err = Db.call(method, sql, values, script)
    if err or #rows == 0 then return result, err end
    local after, refused = select(t, q.target, rows), 0
    if undo then
        local old = {}
        for i, row in ipairs(rows) do old[i] = Util.copy(row) end
        undo[#undo + 1] = function() takeBack(t, q.target, old, script) end
    end
    if t.begin then t.begin(rows) end
    local ok, wrong = pcall(function()
        for _, before in ipairs(rows) do
            local row = after[before[t.key]]
            if not row or not t.changed(before, row, script) then refused = refused + 1 end
        end
    end)
    if t.finish then t.finish() end
    if not ok then error(wrong, 0) end
    if refused > 0 and type(result) == 'table' then result.affectedRows = math.max(0, (result.affectedRows or 0) - refused) end
    return result, nil, refused
end

--- Put a deleted row back, here and in the core.
local function again(t, name, row, script)
    local names, values = {}, {}
    for column, value in pairs(row) do names[#names + 1], values[#values + 1] = column, value end
    Db.run('query', ('INSERT INTO %s (%s) VALUES (%s)'):format(name, table.concat(names, ', '), Db.marks(#names)), values)
    t.added(row, script)
end

function write.delete(q, _, _, values, script, undo)
    local t = Mirror.tables[q.target]
    if q.hard then return nothing(q.target, script, ('deletes from %s together with other tables, which the bridge does not do'):format(q.target)) end
    local rows, err = Db.call('query', q.rows, Query.values(q, values), script)
    if err then return nil, err end
    local keys = {}
    for _, row in ipairs(rows) do
        if t.removed(row, script) then
            keys[#keys + 1] = row[t.key]
            if undo then undo[#undo + 1] = function() again(t, q.target, row, script) end end
        end
    end
    if #keys > 0 then Db.run('query', ('DELETE FROM %s WHERE %s IN (%s)'):format(q.target, t.key, Db.marks(#keys)), keys) end
    return { affectedRows = #keys, changedRows = 0, insertId = 0, warningStatus = 0 }, nil, #rows - #keys
end

--- Rows that a text adds, or changes when they are there already.
local function either(q, method, sql, values, script, undo)
    local t = Mirror.tables[q.target]
    local function rows() return byKey(Db.run('query', 'SELECT * FROM ' .. q.target), t.key) end
    local before = rows()
    local result, err = Db.call(method, sql, values, script)
    if err then return nil, err end
    local refused = 0
    for key, row in pairs(rows()) do
        local old = before[key]
        if not old or not Util.same(old, row) then
            if undo then undo[#undo + 1] = function() if old then takeBack(t, q.target, { old }, script) else t.removed(row, script) end end end
            local ok
            if old then ok = t.changed(old, row, script) else ok = t.added(row, script) end
            if not ok then refused = refused + 1 end
        end
    end
    return result, nil, refused
end

function write.insert(q, method, sql, values, script, undo)
    local t = Mirror.tables[q.target]
    if t.whole and q.again then return either(q, method, sql, values, script, undo) end
    if not t.added then return nothing(q.target, script, ('adds a row to %s: %s'):format(q.target, t.closed)), nil, 1 end
    local result, err = Db.call(method, sql, values, script)
    if err then return nil, err end
    local first, n = Util.int(result.insertId) or 0, Util.int(result.affectedRows) or 0
    if first == 0 or n == 0 then return result end
    local rows = Db.run('query', ('SELECT * FROM %s WHERE %s >= ? AND %s < ?'):format(q.target, t.key, t.key), { first, first + n }) or {}
    local function gone(row) Db.run('query', ('DELETE FROM %s WHERE %s = ?'):format(q.target, t.key), { row[t.key] }) end
    local refused = 0
    for _, row in ipairs(rows) do
        if not t.added(row, script) then
            gone(row)
            refused = refused + 1
            if row[t.key] == first then result.insertId = 0 end
        elseif undo then
            undo[#undo + 1] = function()
                t.removed(row, script)
                gone(row)
            end
        end
    end
    result.affectedRows = result.affectedRows - refused
    return result, nil, refused
end
write.replace = write.insert

--- Whether an UPDATE names only columns that are the scripts' own.
local function theirs(q)
    if q.theirs == nil then
        q.theirs = q.verb == 'update' and q.set ~= nil
        for column in pairs(q.theirs and Mirror.tables[q.target].columns or {}) do
            if q.set:find('%f[%w_]' .. column .. '%f[^%w_]') then q.theirs = false end
        end
    end
    return q.theirs
end

local function change(q, sql, values, script)
    flush(q.tables)
    return write[q.verb](q, 'query', sql, values, script)
end

-- ------------------------------------------------------------ the answers of each function

--- How a changed table is told to a script.
local shape = {
    update = function(r) return r.affectedRows end,
    insert = function(r) return r.insertId end,
    scalar = function() return nil end,
    single = function(r) return r end,
    query = function(r) return r end,
    rawExecute = function(r) return r end,
    prepare = function(r, q) return q.verb == 'insert' and r.insertId or r.affectedRows end,
}

--- One text with one set of values.
local function one(method, q, sql, values, script)
    if q.breaks then return shape[method](nothing('all', script, 'drops or empties a table of the bridge, which it keeps'), q) end
    if not q.target then
        refresh(q.tables)
        return Db.call(method, sql, values, script)
    end
    local result, err
    if theirs(q) then
        result, err = Db.call('query', sql, values, script)
    else
        result, err = alone(change, q, sql, values, script)
    end
    if err or not result then return nil, err end
    return shape[method](result, q)
end

local function isSets(values)
    return type(values) == 'table' and type(values[1]) == 'table' and not values[1].buffer
end

--- What the core has a part in comes first, then the rest as one
--- transaction of the database. When something is refused, all of it is
--- taken back.
local function together(mine, rest, script)
    local undo, ok, err = {}, true, nil
    for _, e in ipairs(mine) do
        flush(e.q.tables)
        local result, wrong, refused = write[e.q.verb](e.q, 'query', e.query, e.values, script, undo)
        ok, err = result ~= nil and not wrong and (refused or 0) == 0, wrong
        if not ok then break end
    end
    if ok and #rest > 0 then
        ok, err = Db.call('transaction', rest, nil, script)
        ok = ok == true
    end
    if not ok then
        for i = #undo, 1, -1 do undo[i]() end
    end
    return ok, err
end

local function transaction(list, shared, script)
    local mine, rest = {}, {}
    for i, entry in ipairs(type(list) == 'table' and list or {}) do
        local text, values = entry, shared
        if type(entry) == 'table' then
            text = entry.query or entry[1]
            values = entry.parameters or entry.values or entry[2]
        end
        local q = Query.read(tostring(text))
        local e = { query = text, values = values, q = q, at = (q.verb == 'delete' and #list or 0) + i }
        if q.breaks then return false, ('%s drops or empties a table of the bridge, which it keeps'):format(script) end
        if q.target and not theirs(q) then mine[#mine + 1] = e else rest[#rest + 1] = { query = text, values = values } end
    end
    if #mine == 0 or not Mirror.wait() then return Db.call('transaction', list, shared, script) end
    table.sort(mine, function(a, b) return a.at < b.at end)
    return alone(together, mine, rest, script)
end

--- Answer a script. Waits.
local function ask(method, sql, values, script)
    Bridge.actFor(script)
    if not Db.name and not Db.find() then return nil, 'there is no database: start oxmysql before the bridge' end
    if method == 'transaction' then return transaction(sql, values, script) end
    local q = type(sql) == 'string' and Query.read(sql) or {}
    if q.tables and not Mirror.wait() then q = {} end
    if not q.tables then return Db.call(method, sql, values, script) end
    if not (isSets(values) and (method == 'prepare' or method == 'rawExecute')) then return one(method, q, sql, values, script) end
    local out = {}
    for i, set in ipairs(values) do
        local result, err = one(method, q, sql, set, script)
        if err then return nil, err end
        out[i] = result
    end
    if #out == 1 then return out[1] end
    return out
end
Mirror.ask = ask

-- ------------------------------------------------------------ exports.oxmysql

local function answers(method)
    local function asked(sql, values, cb, script, strict)
        if cb == nil and Util.isFunction(values) then values, cb = nil, values end
        script = script or GetInvokingResource() or Bridge.NAME
        -- now, not at the next tick
        Citizen.CreateThreadNow(function()
            local result, err = ask(method, sql, values, script)
            if err and not strict then print(('[%s] %s: %s'):format(Bridge.NAME, script, tostring(err))) end
            if not cb or err and not strict then return end
            cb(result, strict and err or nil)
        end)
    end
    local function waited(sql, values, script)
        local result, err = ask(method, sql, values, script or GetInvokingResource() or Bridge.NAME)
        if err then error(err, 0) end
        return result
    end
    return asked, waited
end

--- The names of the functions as each resource has them: the bridge's
--- function for each.
local NAMES = {
    oxmysql = {
        query = 'query', single = 'single', scalar = 'scalar', update = 'update', insert = 'insert',
        transaction = 'transaction', prepare = 'prepare', rawExecute = 'rawExecute', execute = 'query', fetch = 'query',
    },
    ghmattimysql = { execute = 'query', scalar = 'scalar', transaction = 'transaction' },
    ['mysql-async'] = {
        mysql_execute = 'update', mysql_insert = 'insert', mysql_fetch_all = 'query', mysql_fetch_scalar = 'scalar', mysql_transaction = 'transaction',
    },
}

local function connected()
    while not Db.find() do Wait(100) end
    local db = exports[Db.name]
    return db:awaitConnection()
end

--- Answer for the database. The real one keeps its own names when the
--- owner did not rename it.
function Mirror.open()
    local names = {}
    for name in pairs(Query.owned) do names[#names + 1] = name end
    local more = {
        database = function() return { name = Db.find() and Db.name or nil, tables = names } end,
        isReady = function() return Db.find() and exports[Db.name]:isReady() or false end,
        awaitConnection = connected,
        store = function(sql, cb) if cb then cb(sql) end return sql end,
        startTransaction = function(fn, script)
            connected()
            return exports[Db.name]:startTransaction(fn, script or GetInvokingResource())
        end,
    }
    for resource, list in pairs(NAMES) do
        local all = {}
        for name, method in pairs(list) do
            local asked, waited = answers(method)
            all[name], all[name .. '_async'], all[name .. 'Sync'] = asked, waited, waited
        end
        if resource == 'oxmysql' then for name, fn in pairs(more) do all[name] = fn end end
        if resource == 'ghmattimysql' then all.store = more.store end
        if resource == 'mysql-async' then all.mysql_store = more.store end
        Bridge.answer(resource, all)
    end
end
