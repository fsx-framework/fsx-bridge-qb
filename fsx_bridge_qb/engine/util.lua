-- SPDX-License-Identifier: Apache-2.0
-- Small helpers for the server and the client.

Util = {}

--- A function, or a function of another resource.
function Util.isFunction(v)
    if type(v) == 'function' then return true end
    if type(v) ~= 'table' then return false end
    if rawget(v, '__cfx_functionReference') then return true end
    local mt = getmetatable(v)
    return type(mt) == 'table' and type(mt.__call) == 'function'
end

function Util.copy(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = Util.copy(x) end
    return out
end

--- Whether two values are equal, tables by their contents.
function Util.same(a, b)
    if type(a) ~= 'table' or type(b) ~= 'table' then return a == b end
    for k, v in pairs(a) do
        if not Util.same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

--- A whole number from a number or its text, else nil.
function Util.int(v)
    v = tonumber(v)
    return v and math.tointeger(v) or nil
end

--- A server ID from a number or its text, else nil.
function Util.source(v)
    v = Util.int(v)
    return v and v > 0 and v or nil
end

function Util.words(text)
    local out = {}
    for w in tostring(text or ''):gmatch('%S+') do out[#out + 1] = w end
    return out
end

function Util.trim(v)
    if type(v) ~= 'string' then return v end
    local from, to = v:find('%S'), #v
    if not from then return '' end
    while v:find('^%s', to) do to = to - 1 end
    return v:sub(from, to)
end

--- `value` rounded to `places` decimals, halves away from zero. A whole
--- result is an integer.
function Util.round(value, places)
    value = tonumber(value)
    if not value then return nil end
    local scale = 10 ^ (Util.int(places) or 0)
    local r = value >= 0 and math.floor(value * scale + 0.5) / scale or math.ceil(value * scale - 0.5) / scale
    return math.tointeger(r) or r
end

--- 1234567 -> 1,234,567
function Util.grouped(value, mark)
    local sign, digits, rest = tostring(value):match('^([^%d]*)(%d+)(.*)$')
    if not digits then return tostring(value) end
    return sign .. digits:reverse():gsub('(%d%d%d)', '%1' .. (mark or ',')):reverse():gsub('^[^%d]+', '') .. rest
end

--- `length` random characters of `set`.
function Util.random(length, set)
    local out = {}
    for i = 1, math.max(0, Util.int(length) or 0) do
        local k = math.random(#set)
        out[i] = set:sub(k, k)
    end
    return table.concat(out)
end

--- `text` without the colour codes of the game (`~r~`) and HTML tags.
function Util.plain(text)
    return (tostring(text):gsub('<br%s*/?>', '\n'):gsub('<[^<>]->', ''):gsub('&nbsp;', ' '):gsub('~[%w_]-~', ''):gsub('%^%d', ''))
end

--- At most `most` bytes of `text`, without half a character at the end.
function Util.cut(text, most)
    if #text <= most then return text end
    local at = most + 1
    while at > 1 and text:byte(at) & 0xC0 == 0x80 do at = at - 1 end
    return text:sub(1, at - 1)
end

local FAR = 100000.0 -- metres: nothing of the game is there

--- `x, y, z, w` of a vector or a table, else nil.
function Util.point(c)
    local t = type(c)
    if t ~= 'table' and t ~= 'vector3' and t ~= 'vector4' then return nil end
    local x, y, z = tonumber(c.x), tonumber(c.y), tonumber(c.z)
    if not (x and y and z) then return nil end
    for _, n in ipairs({ x, y, z }) do
        if n ~= n or math.abs(n) > FAR then return nil end
    end
    local w = t ~= 'vector3' and tonumber(c.w or (t == 'table' and (c.h or c.heading)) or nil) or 0
    if w ~= w or math.abs(w) > FAR then w = 0 end
    return x + 0.0, y + 0.0, z + 0.0, w + 0.0
end
