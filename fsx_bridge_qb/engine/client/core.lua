-- SPDX-License-Identifier: Apache-2.0
-- The player's side: the definitions of fsx.toml, questions to the server
-- and what fsx_lib shows.

-- ------------------------------------------------------------ definitions

local reading, again = false, false
local mark -- names the definitions that are here

--- Add rows of the server (engine/server/catalog.lua) to `items`.
local function add(items, rows)
    for _, it in ipairs(rows or {}) do
        items[it[1]] = { id = it[1], label = it[2], massG = it[3], unique = it[4], use = it[5] or nil, weapon = it[6] or nil }
    end
    return items
end

--- Read all pages from the server. Returns nil when it has what is here.
local function fetch()
    local items, groups, page, tries = {}, nil, 1, 0
    while page do
        local value = FSX.rpc.call('catalog', { page = page, mark = page == 1 and mark or nil })
        if value and value.same then return nil end
        if value then
            add(items, value.items)
            groups = groups or value.groups
            page, tries = value.more and page + 1 or nil, 0
        else
            tries = tries + 1
            Wait(math.min(500 * tries, 5000))
        end
    end
    return items, groups or {}
end

--- Read the items and groups: those that came with the resource at once,
--- then what the server has.
function Catalog.load()
    if reading then
        again = true
        return
    end
    reading = true
    local old = not Catalog.known and Catalog.kept('client')
    if old then
        Catalog.items, Catalog.groups, Catalog.known, mark = add({}, old.items), old.groups, true, old.mark
        Catalog.changed()
    end
    CreateThread(function()
        local items, groups = fetch()
        if items then
            Catalog.items, Catalog.groups, mark = items, groups, nil
        end
        Catalog.known, Catalog.ready, reading = true, true, false
        if items then Catalog.changed() end
        if again then
            again = false
            Catalog.load()
        end
    end)
end

RegisterNetEvent(Bridge.NAME .. ':catalog', Catalog.load)

-- ------------------------------------------------------------ messages of the server

local queue -- messages that wait for the definitions

--- Listen to a message that needs the definitions. All of them are handled
--- in the order they came.
function Bridge.listen(name, fn)
    RegisterNetEvent(Bridge.NAME .. name, function(...)
        if Catalog.known and not queue then return fn(...) end
        local first = not queue
        queue = queue or {}
        queue[#queue + 1] = { fn = fn, args = table.pack(...) }
        if not first then return end
        CreateThread(function()
            Catalog.wait()
            local list = queue
            queue = nil
            for _, m in ipairs(list) do
                CreateThread(function() m.fn(table.unpack(m.args, 1, m.args.n)) end)
            end
        end)
    end)
end

--- Say that this game listens now.
function Bridge.hello() TriggerServerEvent(Bridge.NAME .. ':hello') end

--- The table `before` with a change of Wire.change.
function Bridge.apply(before, change)
    local out = {}
    for k, v in pairs(before or {}) do out[k] = v end
    for k, v in pairs(change[1]) do out[k] = v end
    for _, k in ipairs(change[2]) do out[k] = nil end
    return out
end

-- ------------------------------------------------------------ the bag

-- What the player has: `rows` of { slot, name, quantity, details? }.
Bag = { rows = {}, mass = 0, massLimit = 0, slotLimit = 0, on = {} }

--- The rows with the changed ones of the server in their place.
local function merged(rows, changed, gone)
    local bySlot, out = {}, {}
    for _, row in ipairs(rows) do bySlot[row[1]] = row end
    for _, slot in ipairs(gone) do bySlot[slot] = nil end
    for _, row in ipairs(changed) do bySlot[row[1]] = row end
    for _, row in pairs(bySlot) do out[#out + 1] = row end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    return out
end

--- The server sent the bag, or what changed in it (engine/server/wire.lua).
--- Returns the rows there were before.
function Bag.set(bag)
    local before = Bag.rows
    local rows = bag and bag[1] or {}
    if bag and bag[4] then rows = merged(before, rows, bag[4]) end
    Bag.rows, Bag.massLimit, Bag.slotLimit = rows, bag and bag[2] or 0, bag and bag[3] or 0
    return before
end

--- Tell the functions in Bag.on what the rows were before.
function Bag.tell(before)
    for _, fn in ipairs(Bag.on) do fn(before) end
end

--- How many of the item the player has, by its name in scripts.
function Bag.count(name)
    local total = 0
    for _, row in ipairs(Bag.rows) do
        if row[2] == name then total = total + row[3] end
    end
    return total
end

-- ------------------------------------------------------------ callbacks

-- `elsewhere(question)`, when the framework's files set it, may ask another
-- way for a callback that the bridge does not have; it returns true then.
Callbacks = { mine = {}, elsewhere = nil }

local ASK, ANSWER = Bridge.NAME .. ':ask', Bridge.NAME .. ':answer'
local waiting, nextId = {}, 0
local RETRY = 400 -- ms

--- Ask a callback of the server; `fn` gets the answer.
function Callbacks.ask(name, fn, ...)
    nextId = nextId + 1
    waiting[nextId] = { name = name, fn = fn, args = table.pack(...), tries = 0 }
    TriggerServerEvent(ASK, nextId, name, ...)
end

--- The same, but wait and return the answer.
function Callbacks.await(name, ...)
    local answer = promise.new()
    local id = nextId + 1
    Callbacks.ask(name, function(...) answer:resolve(table.pack(...)) end, ...)
    SetTimeout(Config.CallbackTimeout, function()
        waiting[id] = nil
        answer:resolve({ n = 0 })
    end)
    local values = Citizen.Await(answer)
    return table.unpack(values, 1, values.n)
end

RegisterNetEvent(ANSWER, function(id, how, ...)
    local entry = waiting[id]
    if not entry then return end
    if how == 'wait' and entry.tries < 10 then
        entry.tries = entry.tries + 1
        SetTimeout(RETRY * entry.tries, function()
            if waiting[id] then TriggerServerEvent(ASK, id, entry.name, table.unpack(entry.args, 1, entry.args.n)) end
        end)
        return
    end
    waiting[id] = nil
    if how == 'ok' then return entry.fn(...) end
    if Callbacks.elsewhere and Callbacks.elsewhere(entry) then return end
    Bridge.warn('callback|' .. entry.name, ('no script on the server answers the callback "%s".'):format(entry.name))
end)

--- `fn(reply, ...)` answers when the server asks for `name`.
function Callbacks.add(name, fn)
    if type(name) == 'string' and Util.isFunction(fn) then Callbacks.mine[name] = { fn = fn, resource = Bridge.caller() } end
end

RegisterNetEvent(ASK, function(id, name, ...)
    local entry = Callbacks.mine[name]
    if not entry then return TriggerServerEvent(ANSWER, id) end
    entry.fn(function(...) TriggerServerEvent(ANSWER, id, ...) end, ...)
end)

AddEventHandler('onClientResourceStop', function(name)
    for key, entry in pairs(Callbacks.mine) do
        if entry.resource == name then Callbacks.mine[key] = nil end
    end
end)

-- ------------------------------------------------------------ screens

Screen = {}

local KINDS = { success = 'success', error = 'error', warning = 'warning', warn = 'warning' }

local function plain(text, most) return Util.cut(Util.plain(text), most) end

--- `text` when it shows anything, else nil.
function Screen.said(text)
    return text ~= nil and Util.plain(text):find('%S') and text or nil
end

--- The plain text cut to `most` bytes when that shows anything, else nil.
local function short(text, most)
    return Screen.said(plain(text or '', most))
end

--- The title and the text of a row. A row without a title, which cannot be,
--- shows the first line of its text as one.
local function words(row)
    local title, text = short(row.title, 60), short(row.text, 230)
    if title then return title, text end
    if not text then return '-' end
    local first, rest = text:match('^%s*([^\n]+)%s*(.-)%s*$')
    if #first > 60 then return plain(first, 60), text end
    return first, rest ~= '' and rest or nil
end

--- A notification. `kind` may be a word of any framework.
function Screen.notify(text, kind, length, title, icon)
    text = plain(text, 240)
    if text == '' then return end
    exports.fsx_lib:notify({ text = text, title = title and plain(title, 60) or nil, kind = KINDS[kind] or 'info', duration = Util.int(length), icon = icon })
end

-- why a bar does not begin and nobody is told
local LEFT_OUT = { BUSY = true, DEAD = true }

--- A progress bar in the words of fsx_lib; `done(finished)` at the end.
--- Returns whether it began. While another one runs, or when the player is
--- down, nothing happens and `done` is not called.
function Screen.progress(spec, done)
    local began, why = exports.fsx_lib:progressAsync(spec, done)
    if not began and not LEFT_OUT[why] then done(false) end
    return began == true
end

local MOST_ROWS = 200

--- A context menu for one time. `rows` have title, text, icon, image,
--- disabled, header and pick().
function Screen.menu(name, rows, closed)
    local options, picked = {}, false
    for _, row in ipairs(rows) do
        if #options == MOST_ROWS then
            Bridge.warn('rows', ('a menu has more than %d rows: the rest is left out.'):format(MOST_ROWS))
            break
        end
        local title, text = words(row)
        options[#options + 1] = {
            title = title, description = text, image = row.image, icon = row.icon,
            disabled = row.disabled == true or nil, readOnly = row.header == true or nil,
            onSelect = row.pick and function()
                picked = true
                row.pick()
            end or nil,
        }
    end
    local ok, why = exports.fsx_lib:registerContext({
        id = 'bridge', title = short(name, 60) or 'Menu', options = options,
        onExit = function() if not picked and closed then closed() end end,
    })
    if not ok then return Bridge.warn('menu|' .. tostring(why), ('a menu could not be shown: %s'):format(tostring(why))) end
    return exports.fsx_lib:showContext('bridge')
end

function Screen.closeMenu()
    if exports.fsx_lib:getOpenContextMenu() == 'bridge' then exports.fsx_lib:hideContext(false) end
end

--- A key prompt, on the left or the right.
function Screen.prompt(text, side)
    exports.fsx_lib:showTextUI(Util.plain(text), { position = side == 'left' and 'left-center' or side == 'top' and 'top-center' or 'right-center' })
end

function Screen.hidePrompt()
    exports.fsx_lib:hideTextUI()
end
