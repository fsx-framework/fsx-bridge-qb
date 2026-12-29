-- SPDX-License-Identifier: Apache-2.0
-- Runs inside a script on the server. In QB nothing else of a script runs
-- between two of its lines, so scripts give something first and write down
-- that they did after it. Here a call to the core waits. Until it is done
-- the events of players for that script wait too, one after the other.

local LONGEST = 10000 -- ms

return function()
    local busy = 0  -- calls to the core that this script waits for
    local line = {} -- what waits, as promises
    local coming = false

    --- Let the first one go on. Later than now: whoever has just had an
    --- answer runs to its next wait before.
    local function following()
        if coming or #line == 0 then return end
        coming = true
        SetTimeout(0, function()
            coming = false
            if busy > 0 then return end
            local first = table.remove(line, 1)
            if first then first:resolve(true) end
            following()
        end)
    end

    local function done(ok, ...)
        busy = busy - 1
        if busy == 0 then following() end
        if not ok then error((...), 0) end
        return ...
    end

    local Turns = {}

    --- Call the bridge: events that come meanwhile wait.
    function Turns.call(fn, ...)
        busy = busy + 1
        return done(pcall(fn, ...))
    end

    --- `fn` as something that players start.
    function Turns.wrap(fn)
        return function(...)
            if busy > 0 or #line > 0 then
                local mine = promise.new()
                line[#line + 1] = mine
                SetTimeout(LONGEST, function()
                    for i, one in ipairs(line) do
                        if one == mine then
                            table.remove(line, i)
                            return mine:resolve(true)
                        end
                    end
                end)
                Citizen.Await(mine)
            end
            return fn(...)
        end
    end

    -- What a player's game sends. An event of the server itself runs at once:
    -- the one who triggers it goes on when it is done.
    local net, on, sent = RegisterNetEvent, AddEventHandler, {}
    local function handler(fn)
        local waits = Turns.wrap(fn)
        return function(...)
            if type(source) == 'number' then return waits(...) end
            return fn(...)
        end
    end
    function AddEventHandler(name, fn)
        return on(name, sent[name] and type(fn) == 'function' and handler(fn) or fn)
    end
    function RegisterNetEvent(name, fn)
        sent[name] = true
        if type(fn) ~= 'function' then return net(name, fn) end
        return net(name, handler(fn))
    end
    RegisterServerEvent = RegisterNetEvent

    --- The exports of another resource, as calls to the core.
    function Turns.exports(name)
        local whole = exports[name]
        rawset(exports, name, setmetatable({}, { __index = function(_, fn)
            return function(_, ...) return Turns.call(whole[fn], whole, ...) end
        end }))
    end
    return Turns
end
