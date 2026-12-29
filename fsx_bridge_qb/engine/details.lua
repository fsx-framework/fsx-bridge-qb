-- SPDX-License-Identifier: Apache-2.0
-- Details of items. The core keeps text, whole numbers from 0 on and
-- true or false, with names of a-z 0-9 _. Scripts keep anything: what the
-- core has no form for becomes text with a mark, and is turned back when a
-- script reads it.

local NUMBER, JSON, MORE = '#n:', '#j:', '_more'
local MOST, LONGEST, WHOLE = 1000, 32, 2147483647
local MARK = NUMBER:byte()

--- A framework's files replace these: other names for the same detail of
--- an item (`id` in fsx.toml), changed in place.
function Items.toScript(info) return info end
function Items.toCore(info) return info end

local function decode(v)
    if type(v) == 'table' then
        local out = {}
        for k, x in pairs(v) do out[k] = decode(x) end
        return out
    end
    if type(v) ~= 'string' or v:byte() ~= MARK then return v end
    local mark, rest = v:sub(1, 3), v:sub(4)
    if mark == NUMBER then return tonumber(rest) or v end
    if mark ~= JSON then return v end
    local ok, value = pcall(json.decode, rest)
    if ok and value ~= nil then return value end
    return v
end

--- The details as the script gave them: `firstName` is kept as
--- `first_name`, and both can be read.
function Items.info(metadata, id)
    local out = {}
    for k, v in pairs(metadata or {}) do
        if k ~= MORE then out[k] = decode(v) end
    end
    local more = metadata and metadata[MORE] and decode(metadata[MORE])
    for k, v in pairs(type(more) == 'table' and more or {}) do out[k] = v end
    for k, v in pairs(metadata or {}) do
        if type(k) == 'string' and k ~= MORE and k:find('_%l') then
            local camel = k:gsub('_(%l)', string.upper)
            if out[camel] == nil then out[camel] = out[k] end
        end
    end
    return id and Items.toScript(out, id) or out
end

local function fits(key) return type(key) == 'string' and #key <= LONGEST and key:match('^[a-z0-9_]+$') ~= nil end

local function number(v)
    if v ~= v or v == math.huge or v == -math.huge then return nil end
    local whole = math.tointeger(v)
    if whole and whole >= 0 and whole <= WHOLE then return whole end
    return NUMBER .. (whole and ('%d'):format(whole) or ('%.14g'):format(v))
end

--- Whether a table is a list without holes.
local function isList(v)
    local n = 0
    for _ in pairs(v) do n = n + 1 end
    return n == #v
end

--- Only what JSON can hold: a table is a list, or has text for names.
local function pure(v, depth)
    local t = type(v)
    if t == 'string' or t == 'boolean' then return v end
    if t == 'number' then return v == v and math.abs(v) ~= math.huge and v or nil end
    if t ~= 'table' or depth == 0 then return nil end
    local out, list = {}, isList(v)
    for k, x in pairs(v) do
        if list then
            out[k] = pure(x, depth - 1) or false
        elseif type(k) == 'string' or type(k) == 'number' then
            out[tostring(k)] = pure(x, depth - 1)
        end
    end
    return out
end
Bridge.pure = pure

--- A table of plain values with plain names, or a list of them, else nil.
local function flat(v)
    local out, list = {}, isList(v)
    for k, x in pairs(v) do
        if not (list or fits(k)) or type(x) == 'table' then return nil end
        out[k] = type(x) == 'number' and number(x) or pure(x, 0)
    end
    return out
end

local function encode(v)
    if type(v) == 'number' then return number(v) end
    if type(v) ~= 'table' then return pure(v, 0) end
    if type(getmetatable(v)) == 'table' and getmetatable(v).__call then return nil end
    return flat(v) or JSON .. json.encode(pure(v, 8))
end

--- Leave out the largest details until the core can keep the rest.
local function shrink(out)
    while #json.encode(out) > MOST do
        local largest, size
        for k, v in pairs(out) do
            local n = #json.encode(v)
            if not size or n > size then largest, size = k, n end
        end
        Bridge.warn('details|' .. largest, ('"%s" of an item is too long to keep (%d letters): the core keeps 1 KiB of details.'):format(largest, size))
        out[largest] = nil
    end
    return out
end

--- Details as the core keeps them with a unique item, or nil for none.
function Items.details(info, id)
    if type(info) ~= 'table' then return nil end
    if id then info = Items.toCore(Util.copy(info), id) end
    local out, renamed, more = {}, {}, {}
    for k, v in pairs(info) do
        local key = k
        if type(k) == 'string' and not fits(k) then key = k:gsub('%u', function(c) return '_' .. c:lower() end) end
        if key == k and fits(k) then
            out[k] = encode(v)
        elseif fits(key) then
            renamed[key] = encode(v)
        elseif type(k) == 'string' or type(k) == 'number' then
            more[tostring(k)] = pure(v, 8)
        end
    end
    for k, v in pairs(renamed) do out[k] = v end
    if next(more) then out[MORE] = JSON .. json.encode(more) end
    return next(out) and shrink(out) or nil
end
