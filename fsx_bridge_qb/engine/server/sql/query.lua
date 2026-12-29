-- SPDX-License-Identifier: Apache-2.0
-- What an SQL text does to the tables that the bridge keeps. It reads as
-- much of the text as that needs and leaves the rest to the database.

Query = {}

local MOST = 1000 -- texts to remember: some scripts write values into them
local seen, count = {}, 0
local MARK = '\1' -- stands for ` until the start of a text is found

--- The text in small letters, of the same length, with spaces for what is
--- quoted, for comments and for the marks around names.
local function mask(sql)
    local out, i, n = {}, 1, #sql
    local function blank(to)
        out[#out + 1] = (' '):rep(to - i + 1)
        i = to + 1
    end
    while i <= n do
        local c, two = sql:sub(i, i), sql:sub(i, i + 1)
        if c == "'" or c == '"' then
            local j = i + 1
            while j <= n do
                local d = sql:sub(j, j)
                if d == '\\' then
                    j = j + 1
                elseif d == c then
                    if sql:sub(j + 1, j + 1) ~= c then break end
                    j = j + 1
                end
                j = j + 1
            end
            -- a mark, so that `= 'x'` still has a value
            out[#out + 1] = '0' .. (' '):rep(math.min(j, n) - i)
            i = math.min(j, n) + 1
        elseif two == '--' or c == '#' then
            blank((sql:find('\n', i, true) or n + 1) - 1)
        elseif two == '/*' then
            local _, stop = sql:find('*/', i + 2, true)
            blank(stop or n)
        elseif c == '`' then
            out[#out + 1], i = MARK, i + 1
        elseif c == ';' or c:match('%s') then
            blank(i)
        else
            local stop = (sql:find("[%s'\"`;#/%-]", i + 1) or n + 1) - 1
            out[#out + 1] = sql:sub(i, stop):lower()
            i = stop + 1
        end
    end
    return table.concat(out)
end

--- Where `word` stands outside of brackets, from `from` on: first and last
--- letter, or nil.
local function outside(text, word, from)
    local at = from or 1
    while true do
        local a, b = text:find('%f[%w_]' .. word .. '%f[^%w_]', at)
        if not a then return nil end
        local open = 0
        for p in text:sub(from or 1, a - 1):gmatch('[()]') do open = open + (p == '(' and 1 or -1) end
        if open == 0 then return a, b end
        at = b + 1
    end
end

--- How many `?` the text has.
local function marks(text)
    local _, n = text:gsub('%?+', '?')
    return n
end

local NOT_A_NAME = { set = true, join = true, inner = true, left = true, right = true, cross = true, on = true, using = true, where = true, order = true, limit = true, values = true, select = true, value = true }

--- The name that a statement gives to `name` in its list of tables.
local function alias(refs, name)
    local rest = refs:match('%f[%w_]' .. name .. '%f[^%w_]%s*(.*)$') or ''
    local short = rest:match('^as%s+([%w_]+)') or rest:match('^([%a_][%w_]*)')
    return short and not NOT_A_NAME[short] and short or name
end

local function tablesIn(text)
    local found, any = {}, false
    for name in pairs(Query.owned) do
        if text:find('%f[%w_]' .. name .. '%f[^%w_]') then found[name], any = true, true end
    end
    return any and found or nil
end

local read = {}

--- UPDATE: `rows` finds what it is going to change.
function read.update(q, sql, text)
    local a, b = outside(text, 'set')
    if not a then return end
    local w = outside(text, 'where', b + 1) or outside(text, 'order', b + 1) or outside(text, 'limit', b + 1) or #sql + 1
    local start = q.head
    for _, word in ipairs({ 'low_priority', 'ignore' }) do
        local _, past = text:find('^%s*' .. word .. '%s', start + 1)
        start = past or start
    end
    local refs = text:sub(start + 1, a - 1)
    q.target = Query.first(refs)
    if not q.target then return end
    q.rows = ('SELECT %s.* FROM %s %s'):format(alias(refs, q.target), sql:sub(start + 1, a - 1), sql:sub(w))
    q.before, q.after = marks(text:sub(a, w - 1)), marks(refs)
    q.set = text:sub(b + 1, w - 1)
end

--- DELETE from one table.
function read.delete(q, sql, text)
    local _, b = outside(text, 'from')
    if not b then return end
    local w = outside(text, 'where', b + 1) or outside(text, 'order', b + 1) or outside(text, 'limit', b + 1) or #sql + 1
    local refs = text:sub(b + 1, w - 1)
    q.target = Query.first(refs)
    if not q.target or refs:find('%f[%w_]join%f[^%w_]') or refs:find(',') then
        q.hard = q.target ~= nil
        return
    end
    q.rows = ('SELECT %s.* FROM %s %s'):format(alias(refs, q.target), sql:sub(b + 1, w - 1), sql:sub(w))
    q.before, q.after = 0, 0
end

function read.insert(q, _, text)
    local name = text:match('^%s*%a+%s+into%s+([%w_]+)') or text:match('^%s*%a+%s+%a+%s+into%s+([%w_]+)') or text:match('^%s*%a+%s+([%w_]+)')
    q.target = Query.owned[name] and name or nil
    q.again = text:find('%f[%w_]on%s+duplicate%s+key') ~= nil
end

function read.replace(q, sql, text)
    read.insert(q, sql, text)
    q.again = true
end

--- The first of the bridge's tables that the text names, if any.
function Query.first(text)
    local at, first
    for name in pairs(Query.owned) do
        local a = text:find('%f[%w_]' .. name .. '%f[^%w_]')
        if a and (not at or a < at) then at, first = a, name end
    end
    return first
end

--- The tables that the bridge keeps: name -> true (Mirror fills it).
Query.owned = {}

--- What a text is:
---   tables   the bridge's tables in it, or nil
---   verb     its first word
---   target   the bridge's table that it changes, or nil
---   rows     a text that finds the rows before they change
---   before   how many `?` the text has before that part, and `after`
---            how many of them come first in both
function Query.read(sql)
    local q = seen[sql]
    if q then return q end
    q = {}
    local low = sql:lower()
    if Query.first(low) then
        local text = mask(sql)
        q.head = select(2, text:find('^%s*%a+%s*')) or 0
        text = text:gsub(MARK, ' ')
        q.verb = text:match('%a+') or ''
        q.tables = tablesIn(text)
        if q.tables and read[q.verb] then read[q.verb](q, sql, text) end
        q.breaks = q.tables and ((q.verb == 'truncate' or q.verb == 'drop') and tablesIn(text) ~= nil)
    end
    if count >= MOST then seen, count = {}, 0 end
    seen[sql], count = q, count + 1
    return q
end

--- The values for `q.rows` out of those of the whole text.
function Query.values(q, values)
    if type(values) ~= 'table' or q.before == 0 then return values end
    local out, most, named = {}, 0, true
    for k in pairs(values) do
        local n = Util.int(k)
        if n then most, named = math.max(most, n), false end
    end
    if named then return values end
    local first = values[0] ~= nil and 0 or 1
    for i = 1, most do
        local at = i <= q.after and i or i + q.before
        out[i] = values[at - 1 + first]
        if out[i] == nil then out[i] = values[tostring(at - 1 + first)] end
        if at >= most + 1 - first then break end
    end
    return out
end
