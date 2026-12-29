-- SPDX-License-Identifier: Apache-2.0
-- Scripts pay first and write down that they did after it: nothing else of
-- a script runs between two of its lines where a call answers at once. Here
-- it waits for the core, so what the same player starts in that script
-- meanwhile waits in line. Nobody waits for another player, for the
-- console, or while a script waits for something else.

Line = {}

local LONGEST = 10000 -- ms that something waits at most
local MOST = 100      -- what one player may have waiting in one script
local AFTER = 50      -- ms, twice: the script goes on after a call before the next one begins

local open = {}    -- script -> { all = calls that run, [session] = those about this player }
local waiting = {} -- promises of what waits

--- Let everything that waits look again, the first one first.
local function wake()
    local list = waiting
    waiting = {}
    for _, one in ipairs(list) do one:resolve(true) end
end

local function count(script, session, n)
    local calls = open[script] or { all = 0 }
    open[script] = calls
    calls.all = calls.all + n
    if session then
        local now = (calls[session] or 0) + n
        calls[session] = now > 0 and now or nil
    end
    if calls.all == 0 then open[script] = nil end
end

local function sessionOf(who)
    local actor = type(who) == 'table' and (who.actor or who) or nil
    return actor and actor.sessionId or nil
end

--- `fn(who, ...)` as a call that scripts wait for. `who` is a player's state
--- or actor, or something else when it is about no player.
local function counted(fn)
    return function(who, ...)
        local script, session = Bridge.caller(), sessionOf(who)
        if script == Bridge.NAME then return fn(who, ...) end
        count(script, session, 1)
        local out = table.pack(pcall(fn, who, ...))
        SetTimeout(AFTER, function()
            SetTimeout(AFTER, function()
                count(script, session, -1)
                wake()
            end)
        end)
        if not out[1] then error(out[2], 0) end
        return table.unpack(out, 2, out.n)
    end
end

for _, name in ipairs({ 'add', 'remove', 'set', 'setInfo', 'clear' }) do Items[name] = counted(Items[name]) end
for _, name in ipairs({ 'addMoney', 'removeMoney', 'setMoney', 'join', 'leave', 'setMain', 'setPrimary' }) do Acts[name] = counted(Acts[name]) end
for _, name in ipairs({ 'add', 'remove', 'clear', 'set' }) do Boxes[name] = counted(Boxes[name]) end
Bridge.commit = counted(Bridge.commit)

--- Whether `mine` may begin: the ones before it have begun, and neither they
--- nor another part of the script wait for the core.
local function free(script, st, list, mine)
    local calls = open[script]
    if calls and calls[st.actor.sessionId] then return false end
    for _, one in ipairs(list) do
        if one == mine then return true end
        if calls or not one.began then return false end
    end
    return true
end

--- Wait for the turn of `mine`. False when the player left meanwhile.
local function wait(script, st, list, mine)
    if free(script, st, list, mine) then return true end
    local late = false
    SetTimeout(LONGEST, function()
        late = true
        wake()
    end)
    while not late and not free(script, st, list, mine) do
        local turn = promise.new()
        waiting[#waiting + 1] = turn
        Citizen.Await(turn)
    end
    return Players.isCurrent(st)
end

--- Run `fn(...)` of `script`, which the player `source` started. It does not
--- run when they leave meanwhile or have too much waiting.
function Line.run(script, source, fn, ...)
    local st = Players.get(source)
    if not st then return fn(...) end
    st.lines = st.lines or {}
    local list = st.lines[script] or {}
    st.lines[script] = list
    local waits = 0
    for _, one in ipairs(list) do waits = waits + (one.began and 0 or 1) end
    if waits >= MOST then return end
    local mine = {}
    list[#list + 1] = mine
    local here, ok, problem = wait(script, st, list, mine), true, nil
    mine.began = true
    if here then ok, problem = pcall(fn, ...) end
    for i, one in ipairs(list) do
        if one == mine then
            table.remove(list, i)
            break
        end
    end
    wake()
    if not ok then error(problem, 0) end
end
