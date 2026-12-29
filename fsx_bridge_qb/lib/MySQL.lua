-- SPDX-License-Identifier: Apache-2.0
-- '@oxmysql/lib/MySQL.lua' and '@mysql-async/lib/MySQL.lua' inside a
-- script. A query goes straight to the database. Only one that names a
-- table of the framework goes through the bridge.

local door, script = exports.oxmysql, GetCurrentResourceName()
local real, names   -- the database resource, and the bridge's tables
local ways, known = {}, 0
local MOST = 1000   -- texts to remember
local loud = true   -- errors stop the script, unless it asked for them

local function start()
    real, names = nil, {}
    local found = door:database()
    names, real = found.tables, found.name and exports[found.name] or door
end
AddEventHandler('onServerResourceStart', function(name)
    if name == 'oxmysql' or real and name ~= script then real = nil end
end)

--- Who answers a text.
local function way(sql)
    if not real then
        start()
        ways, known = {}, 0
    end
    local to = ways[sql]
    if to then return to end
    to = real
    if type(sql) == 'string' then
        local low = sql:lower()
        for i = 1, #names do
            if low:find(names[i], 1, true) then
                to = door
                break
            end
        end
    else
        to = door
    end
    if known >= MOST then ways, known = {}, 0 end
    ways[sql], known = to, known + 1
    return to
end

local function sort(sql, values, cb)
    if type(sql) == 'number' then error('a query is text, not a number', 3) end
    if cb == nil and values ~= nil and type(values) ~= 'table' or type(values) == 'table' and values.__cfx_functionReference then
        return nil, values
    end
    return values, cb
end

local function call(method, sql, values, cb)
    values, cb = sort(sql, values, cb)
    local to = way(sql)
    return to[method](to, sql, values, cb, script, false)
end

local function await(method, sql, values)
    values = sort(sql, values)
    local waiting, to = promise.new(), way(sql)
    to[method](to, sql, values, function(result, err)
        if err then return waiting:reject(err) end
        waiting:resolve({ result })
    end, script, true)
    local ok, result = pcall(Citizen.Await, waiting)
    if ok then return result[1] end
    if loud then error(result, 3) end
    return nil, result
end

local function pair(method)
    return setmetatable({ await = function(sql, values) return await(method, sql, values) end }, {
        __call = function(_, sql, values, cb) return call(method, sql, values, cb) end,
    })
end

MySQL = { Sync = {}, Async = {} }
for _, method in ipairs({ 'scalar', 'single', 'query', 'insert', 'update', 'prepare', 'transaction', 'rawExecute' }) do
    MySQL[method] = pair(method)
end

local old = {
    fetchAll = 'query', fetchScalar = 'scalar', fetchSingle = 'single', insert = 'insert',
    execute = 'update', transaction = 'transaction', prepare = 'prepare',
}
for name, method in pairs(old) do
    MySQL.Async[name] = function(sql, values, cb) return call(method, sql, values, cb) end
    MySQL.Sync[name] = function(sql, values) return await(method, sql, values) end
end

--- A text to use later: the text is its own handle.
function MySQL.Async.store(sql, cb) if cb then cb(sql) end end
function MySQL.Sync.store(sql) return sql end

local function wait()
    while GetResourceState('oxmysql') ~= 'started' and GetResourceState('oxmysql') ~= 'missing' do Wait(50) end
    door:awaitConnection()
    return true
end
MySQL.ready = setmetatable({ await = wait }, {
    __call = function(_, cb)
        CreateThread(function()
            wait()
            cb()
        end)
    end,
})

--- `fn(query)` runs as one transaction: `query(sql, values)` waits for its
--- answer, and `return false` undoes everything.
function MySQL.startTransaction(fn) return door:startTransaction(fn, script) end

for i = 0, GetNumResourceMetadata(script, 'mysql_option') - 1 do
    if GetResourceMetadata(script, 'mysql_option', i) == 'return_callback_errors' then loud = false end
end

pcall(function()
    local name = exports['qb-core']:name()
    for _, file in ipairs({ 'lib/watch.lua', 'lib/source.lua' }) do load(LoadResourceFile(name, file), '@' .. file)()(name) end
end)
