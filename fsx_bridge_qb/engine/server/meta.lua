-- SPDX-License-Identifier: Apache-2.0
-- What scripts keep with a character, in the core's character data. Small
-- values are together under one key. A long one has keys of its own, so it
-- never stops the others from being saved.

local KEY, PREFIX = 'metadata', 'm.'
local PAGES, TRIES = 16, 5
local ROOM = 7000            -- letters of all small values together
local LONG, WIDE, DEEP = 1024, 64, 4 -- letters, entries and depth of a small value
local PIECE, PIECES = 3500, 16 -- letters in one key, and keys of one value

local function versionOf(st, key) return st.metaVersions[key] or '0' end

-- ------------------------------------------------------------ writing one key

--- Write or delete one key. Returns true, or false and the code.
local function put(st, key, value)
    for _ = 1, TRIES do
        if value == nil and versionOf(st, key) == '0' then return true end
        local receipt, err = Bridge.commit(st.actor, function(id)
            return FSX.data.set(st.actor, { key = key, value = value, expectedVersion = versionOf(st, key) }, id)
        end)
        if receipt then
            st.metaVersions[key] = value ~= nil and receipt.result and receipt.result.version or nil
            return true
        end
        if not err or err.code ~= 'STATE_CHANGED' then
            Bridge.explain('data.set', err)
            return false, err and err.code
        end
        local page = FSX.data.get(st.actor, { keys = { key } })
        local found = page and page.items and page.items[1]
        st.metaVersions[key] = found and found.version or nil
    end
    return false, 'STATE_CHANGED'
end

-- ------------------------------------------------------------ long values

--- The key of a long value: the name as far as the core can keep it, and a
--- mark so that two names never become one.
local function longKey(name)
    return ('%s%s-%08x'):format(PREFIX, name:lower():gsub('[^a-z0-9_-]', '_'):sub(1, 40), GetHashKey(name) & 0xFFFFFFFF)
end

local function tooWide(v, depth)
    if type(v) ~= 'table' then return false end
    if depth == 0 then return true end
    local n = 0
    for _, x in pairs(v) do
        n = n + 1
        if n > WIDE or tooWide(x, depth - 1) then return true end
    end
    return false
end

--- The text in parts that do not cut a letter in two.
local function cut(text)
    local parts, from = {}, 1
    while from <= #text do
        local to = math.min(from + PIECE - 1, #text)
        while to < #text and to > from and (text:byte(to + 1) & 0xC0) == 0x80 do to = to - 1 end
        parts[#parts + 1] = text:sub(from, to)
        from = to + 1
    end
    return parts
end

local function putLong(st, name, text)
    local key, parts = longKey(name), text and cut(text) or {}
    if #parts > PIECES then
        Bridge.warn('long|' .. name, ('metadata "%s" is not saved: %d letters are too many.'):format(name, #text))
        return true
    end
    local stamp = text and ('%08x'):format(GetHashKey(text) & 0xFFFFFFFF) or nil
    for i, part in ipairs(parts) do
        local ok, code = put(st, ('%s.%d'):format(key, i), { name = name, of = #parts, stamp = stamp, text = part })
        if not ok then return false, code end
    end
    for i = #parts + 1, st.metaLong[name] or 0 do put(st, ('%s.%d'):format(key, i), nil) end
    st.metaLong[name] = #parts > 0 and #parts or nil
    return true
end

--- Put the parts of long values together again.
local function join(found)
    local out = {}
    for name, parts in pairs(found) do
        local list, first = {}, parts[1]
        for i = 1, first and first.of or 0 do
            local part = parts[i]
            if not part or part.stamp ~= first.stamp then break end
            list[i] = part.text
        end
        local ok, value = pcall(json.decode, table.concat(list))
        if first and #list == first.of and ok then out[name] = value end
    end
    return out
end

-- ------------------------------------------------------------ reading

--- Read all of it into `st.meta`. Returns whether that worked.
function Players.readMeta(st)
    local meta, small, versions, found, long, cursor = {}, {}, {}, {}, {}, nil
    for _ = 1, PAGES do
        local page, err = FSX.data.get(st.actor, { cursor = cursor })
        if not page then
            Bridge.explain('data.get', err)
            return false
        end
        for _, it in ipairs(page.items or {}) do
            local v, index = it.value, tonumber(it.key:match('%.(%d+)$'))
            versions[it.key] = it.version
            if it.key == KEY and type(v) == 'table' then
                small = v
            elseif it.key:sub(1, #PREFIX) == PREFIX and index and type(v) == 'table' and v.name then
                found[v.name] = found[v.name] or {}
                found[v.name][index] = v
                long[v.name] = math.max(long[v.name] or 0, index)
            end
        end
        cursor = page.nextCursor
        if not cursor then break end
    end
    for name, value in pairs(small) do meta[name] = value end
    for name, value in pairs(join(found)) do meta[name] = value end
    st.meta, st.metaSmall, st.metaVersions, st.metaLong = meta, small, versions, long
    return true
end

-- ------------------------------------------------------------ writing

--- The small values, as one table with room for all.
local function small(st)
    local out, sizes, total = {}, {}, 0
    for name, value in pairs(st.meta) do
        if not st.metaLong[name] and not st.metaMoving[name] then
            out[name], sizes[name] = value, #json.encode(value) + #name + 4
            total = total + sizes[name]
        end
    end
    return out, sizes, total
end

--- One round of writes for the names in `dirty`. Returns true, or false
--- and the code.
local function write(st, dirty)
    st.metaMoving = {}
    local shrunk = {}
    for name in pairs(dirty) do
        local value = st.meta[name]
        local text = type(value) == 'table' and json.encode(value) or type(value) == 'string' and #value > LONG and json.encode(value) or nil
        if text and (#text > LONG or tooWide(value, DEEP)) then
            local ok, code = putLong(st, name, text)
            if not ok then return false, code end
            st.metaMoving[name] = true
        elseif st.metaLong[name] then
            shrunk[name] = st.metaLong[name]
            st.metaLong[name] = nil
        end
    end
    local out, sizes, total = small(st)
    while total > ROOM do
        local largest
        for name, size in pairs(sizes) do
            if not largest or size > sizes[largest] then largest = name end
        end
        local ok, code = putLong(st, largest, json.encode(out[largest]))
        if not ok then return false, code end
        total = total - sizes[largest]
        out[largest], sizes[largest] = nil, nil
    end
    if not Util.same(out, st.metaSmall) then
        local ok, code = put(st, KEY, out)
        if not ok then return false, code end
        st.metaSmall = out
    end
    for name, parts in pairs(shrunk) do
        for i = 1, parts do put(st, ('%s.%d'):format(longKey(name), i), nil) end
    end
    return true
end

--- What was not saved when a character went, for the next time it plays:
--- the core takes nothing for a player who is gone.
local function lateKey(st) return 'late:' .. st.characterId end

--- The core has everything of the last time.
local function forgotten(st)
    if not st.late then return end
    st.late = nil
    DeleteResourceKvp(lateKey(st))
end

--- The character goes: keep what the core does not have yet.
function Players.keepMeta(st)
    if not st.metaDirty and not st.metaWriting then return end
    local out = {}
    for _, names in ipairs({ st.metaWriting or {}, st.metaDirty or {} }) do
        for name in pairs(names) do out[name] = { value = st.meta[name] } end
    end
    SetResourceKvp(lateKey(st), json.encode(out))
end

local LASTING = { INVALID_ARGUMENT = true, LIMIT_EXCEEDED = true, FORBIDDEN = true }

--- Write what changed. What the core could not take now stays for the next
--- round.
local function flush(st)
    local dirty = st.metaDirty
    if not dirty then return end
    st.metaDirty, st.metaWriting = nil, dirty
    local ok, code = write(st, dirty)
    st.metaWriting = nil
    if ok then return Players.isCurrent(st) and not st.metaDirty and forgotten(st) end
    Bridge.warn('meta|' .. tostring(code), ('metadata of a player was not saved: %s.'):format(tostring(code)))
    if LASTING[code] then return end
    st.metaDirty = st.metaDirty or {}
    for name in pairs(dirty) do st.metaDirty[name] = true end
end

--- Keep `st.meta`: the first change is written at once with all others of
--- the same moment, and the next write comes Config.SaveDelay later.
local function save(st, name)
    st.metaDirty = st.metaDirty or {}
    st.metaDirty[name] = true
    if st.savingMeta then return end
    st.savingMeta = true
    CreateThread(function()
        while st.metaDirty and Players.isCurrent(st) do
            st.writing = true
            flush(st)
            st.writing = false
            Wait(Config.SaveDelay)
        end
        st.savingMeta = false
    end)
end

--- Write what is still waiting, before the character goes.
function Players.saveNow(st)
    while st.writing do Wait(10) end
    flush(st)
end

--- Set one value that scripts keep with the character.
function Players.setMeta(st, key, value)
    if Util.same(st.meta[key], value) then return end
    local meta = {}
    for k, v in pairs(st.meta) do meta[k] = v end
    meta[key] = Bridge.pure(value, 16)
    st.meta = meta
    Players.forget(st, 'meta')
    save(st, key)
    Players.announce(st, { 'meta' })
end

--- The character is back: what was not saved the last time counts now.
function Players.recoverMeta(st)
    local ok, late = pcall(json.decode, GetResourceKvpString(lateKey(st)) or 'null')
    if not ok or type(late) ~= 'table' then return end
    st.late = true
    local meta, any = {}, false
    for k, v in pairs(st.meta) do meta[k] = v end
    for name, entry in pairs(late) do
        if not Util.same(meta[name], entry.value) then
            meta[name], any = entry.value, true
            st.metaDirty = st.metaDirty or {}
            st.metaDirty[name] = true
        end
    end
    if not any then return forgotten(st) end
    st.meta = meta
    save(st, next(st.metaDirty))
end

--- The bridge stops: nobody will write what is still waiting.
AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, st in ipairs(Players.all()) do Players.keepMeta(st) end
end)
