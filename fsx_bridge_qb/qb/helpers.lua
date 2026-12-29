-- SPDX-License-Identifier: Apache-2.0
-- The helpers of QBCore.Shared. Also loaded inside each script by
-- link/, so it needs nothing else.

local S = {}

local LETTERS, DIGITS = {}, {}
for c = 65, 90 do LETTERS[#LETTERS + 1] = string.char(c) end
for c = 97, 122 do LETTERS[#LETTERS + 1] = string.char(c) end
for c = 48, 57 do DIGITS[#DIGITS + 1] = string.char(c) end

local function pick(set, length)
    local out = {}
    for i = 1, math.max(0, math.floor(tonumber(length) or 0)) do out[i] = set[math.random(#set)] end
    return table.concat(out)
end

function S.RandomStr(length) return pick(LETTERS, length) end

function S.RandomInt(length) return pick(DIGITS, length) end

function S.SplitStr(text, delimiter)
    local out, from = {}, 1
    text = tostring(text)
    if type(delimiter) ~= 'string' or delimiter == '' then return { text } end
    while true do
        -- a pattern, as in QB: '.' is any character there
        local ok, a, b = pcall(string.find, text, delimiter, from)
        if not ok then a, b = text:find(delimiter, from, true) end
        if not a or b < a then break end
        out[#out + 1] = text:sub(from, a - 1)
        from = b + 1
    end
    out[#out + 1] = text:sub(from)
    return out
end

function S.Trim(value)
    if not value then return nil end
    value = tostring(value)
    local from, to = value:find('%S'), #value
    if not from then return '' end
    while value:find('^%s', to) do to = to - 1 end
    return value:sub(from, to)
end

function S.FirstToUpper(value)
    if not value then return nil end
    return (tostring(value):gsub('^%l', string.upper))
end

--- Rounded to `places` decimals; without places, to a whole number.
function S.Round(value, places)
    if not value then return nil end
    if not places then return math.floor(value + 0.5) end
    local scale = 10 ^ places
    return math.floor(value * scale + 0.5) / scale
end

function S.IsFunction(v)
    if type(v) == 'function' then return true end
    if type(v) ~= 'table' then return false end
    if rawget(v, '__cfx_functionReference') then return true end
    local mt = getmetatable(v)
    return type(mt) == 'table' and type(mt.__call) == 'function'
end

if not IsDuplicityVersion() then -- players only
    function S.ChangeVehicleExtra(vehicle, extra, on)
        if not DoesExtraExist(vehicle, extra) then return end
        SetVehicleExtra(vehicle, extra, not on)
    end

    function S.SetDefaultVehicleExtras(vehicle, config)
        for extra = 0, 20 do
            if DoesExtraExist(vehicle, extra) then SetVehicleExtra(vehicle, extra, true) end
        end
        for id, on in pairs(config or {}) do
            if on then S.ChangeVehicleExtra(vehicle, tonumber(id), true) end
        end
    end
end

return S
