-- SPDX-License-Identifier: Apache-2.0
-- The database itself: the resource oxmysql, under the name that the owner
-- gave it (Config.Database), so that the bridge can answer for `oxmysql`.

Db = { name = nil }

--- Find the database resource. With `catches` the bridge stands before it
--- and sees what scripts change.
function Db.find()
    for _, name in ipairs({ Config.Database, 'oxmysql' }) do
        if Bridge.isRunning(name) then
            Db.name, Db.catches = name, name ~= 'oxmysql'
            return true
        end
    end
    return Db.name ~= nil
end

--- Call the database and wait. Returns the result, or nil and the error.
function Db.call(method, sql, values, script)
    local waiting, db = promise.new(), exports[Db.name]
    db[method](db, sql, values or {}, function(result, err)
        waiting:resolve({ result, err })
    end, script or Bridge.NAME, true)
    local answer = Citizen.Await(waiting)
    return answer[1], answer[2]
end

--- The same for the bridge's own texts: an error is printed once.
function Db.run(method, sql, values)
    local result, err = Db.call(method, sql, values)
    if err then
        Bridge.warn('sql|' .. sql:sub(1, 60), ('the database refused a query of the bridge: %s'):format(tostring(err):sub(1, 300)))
        return nil, err
    end
    return result
end

--- `?, ?, ?`
function Db.marks(n) return ('?'):rep(n, ', ') end

--- One caller at a time. `fn` may wait.
function Db.queue()
    local last
    return function(fn, ...)
        local before, mine = last, promise.new()
        last = mine
        if before then Citizen.Await(before) end
        local out = table.pack(pcall(fn, ...))
        if last == mine then last = nil end
        mine:resolve(true)
        if not out[1] then error(out[2], 0) end
        return table.unpack(out, 2, out.n)
    end
end
