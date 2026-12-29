-- SPDX-License-Identifier: Apache-2.0
-- The players who are playing, with a copy of what the core knows about
-- each: kept until the core says that it changed, so most questions of a
-- script are answered without asking anything.
--
-- The framework's own files listen here:
--   Players.on.loaded(st)            the character is ready
--   Players.on.closing(st, reason)   it is about to go (optional)
--   Players.on.closed(st, reason)    it is gone
--   Players.on.changed(st, fields)   a set of field names; `meta` and
--                                    `items` are the bridge's own two
--   Players.on.money(st, kind, delta, reason, own, set)   after `changed`;
--       `own`: a money type of Config.OwnMoney, with `delta` in whole units;
--       `set`: the amount when a script set it to one
--   Players.on.tell(st)              send all to the player's game
--
-- `st.cache` is theirs: what they make from a field and want to keep until
-- it changes. Players.uses names the cache keys of each field.

Players = { on = { closing = function() end }, byCharacter = {}, uses = {} }

local players = Bridge.players
local MAX_PAGES = 16

--- The player with this server ID, once ready. Takes text too.
function Players.get(source)
    local st = players[source] or players[Util.source(source) or 0]
    return st and st.ready and st or nil
end

function Players.isCurrent(st)
    return st.ready == true and players[st.source] == st
end

local ready -- the list of Players.all, until somebody comes or goes

--- Every ready player, by server ID. Do not change the list.
function Players.all()
    if ready then return ready end
    local out = {}
    for _, st in pairs(players) do
        if st.ready then out[#out + 1] = st end
    end
    table.sort(out, function(a, b) return a.source < b.source end)
    ready = out
    return out
end

-- ------------------------------------------------------------ fields

--- A field of the player as the core has it, or nil. Do not change it.
function Players.field(st, name)
    local value = st.fields[name]
    if value == nil then
        value = FSX.player(st.actor, name)
        if value == nil then value = false end
        st.fields[name] = value
    end
    return value or nil
end

--- Whether a licence of the field `licenses` counts now. The core keeps those
--- that were taken away, are suspended or have run out in the list.
function Players.licenceCounts(own)
    if not own or own.status == 'revoked' then return false end
    local now = os.time() * 1000
    if own.status == 'suspended' and now < (tonumber(own.suspendedUntil) or math.huge) then return false end
    return now < (tonumber(own.expiresAt) or math.huge)
end

local MONEY = { balance = true, accounts = true }

--- Tell the framework's files what changed, once for all changes of a
--- moment.
local function announce(st, fields)
    st.pending = st.pending or {}
    for _, f in ipairs(fields) do st.pending[f] = true end
    if st.announcing then return end
    st.announcing = true
    SetTimeout(0, function()
        st.announcing = false
        local set = st.pending
        st.pending = nil
        if not set or not Players.isCurrent(st) then return end
        Players.on.changed(st, set)
        local moves = st.moves or {}
        st.moves = nil
        for _, m in ipairs(moves) do Players.on.money(st, m[1], m[2], m[3], m.own, m.set) end
    end)
end

--- Remember one change of money, `{ kind, delta, reason, own, set }`, for the
--- next Players.announce.
function Players.moved(st, move)
    st.moves = st.moves or {}
    st.moves[#st.moves + 1] = move
end

--- Forget what was made from a field (Players.uses).
local function forget(st, field)
    for _, key in ipairs(Players.uses[field] or {}) do st.cache[key] = nil end
end
Players.forget = forget
Players.announce = announce

-- ------------------------------------------------------------ what is on its way

--- Scripts read a value back at once, the core answers later: `value` is
--- shown for `key` until then. Returns a function that ends it, unless a
--- newer value took its place.
function Players.expect(st, key, value, field)
    local mine = { value = value }
    st.expected[key] = mine
    forget(st, field)
    return function()
        if st.expected[key] ~= mine then return end
        st.expected[key] = nil
        forget(st, field)
    end
end

--- The value shown for `key` meanwhile, or nil.
function Players.expected(st, key)
    local entry = st.expected[key]
    if entry then return entry.value end
    return nil
end

--- Count `amount` of an item as gone (or back, when below 0) while the
--- core takes it: from `slot`, or from anywhere.
function Players.hold(st, id, slot, amount)
    local held = st.held
    if slot then
        local entry = held.slots[slot] or { id = id, amount = 0 }
        entry.amount = entry.amount + amount
        held.slots[slot] = entry.amount > 0 and entry or nil
    else
        local n = (held.items[id] or 0) + amount
        held.items[id] = n > 0 and n or nil
    end
    held.mark = held.mark + 1
    forget(st, 'items')
end

--- The same for money, in minor units. Returns a function that ends it.
function Players.holdMoney(st, kind, amount)
    local list = st.held.money[kind] or {}
    local mine = { amount = amount }
    st.held.money[kind] = list
    list[#list + 1] = mine
    forget(st, 'accounts')
    return function()
        for i, entry in ipairs(list) do
            if entry == mine then
                table.remove(list, i)
                return forget(st, 'accounts')
            end
        end
    end
end

--- Minor units of an account that are on their way out.
function Players.heldMoney(st, kind)
    local total = 0
    for _, entry in ipairs(st.held.money[kind] or {}) do total = total + entry.amount end
    return total
end

local MOST_ASKED = 200 -- payments whose notice has not come

--- A script moves money: `delta` minor units with its own `reason`, and
--- `set` when it asked for that amount. The core tells of it later and only
--- knows a short form of the reason. Returns `ended(ok)`: the core answered.
function Players.asked(st, kind, delta, reason, set)
    st.asking = st.asking or {}
    local list = st.asking
    if #list >= MOST_ASKED then table.remove(list, 1) end
    local mine = { kind = kind, delta = delta, short = Bridge.reason(reason), reason = type(reason) == 'string' and reason or nil, set = set }
    list[#list + 1] = mine
    return function(ok)
        mine.done = ok
        for i, one in ipairs(list) do
            if one == mine and not ok then return table.remove(list, i) end
        end
    end
end

--- What a script asked for with this change, or nothing.
local function askedFor(st, p, delta)
    for i, one in ipairs(st.asking or {}) do
        if one.kind == p.kind and one.delta == delta and one.short == p.reason then return table.remove(st.asking, i) end
    end
    return {}
end

--- The core says that a charge has happened.
local function arrived(st, kind, delta)
    local list = st.held.money[kind] or {}
    for i, entry in ipairs(list) do
        if entry.amount == -delta then return table.remove(list, i) end
    end
end

--- Forget the copy of these fields. The next question reads them again.
function Players.touch(st, fields)
    for _, f in ipairs(fields) do
        forget(st, f)
        if MONEY[f] then
            st.fields.balance, st.fields.accounts = nil, nil
        else
            st.fields[f] = nil
        end
    end
    if st.ready then announce(st, fields) end
end

-- ------------------------------------------------------------ the bag

local function list(st)
    local stacks, cursor, version = {}, nil, nil
    for _ = 1, MAX_PAGES do
        local page, err = FSX.inventory.list(st.actor, cursor)
        if not page then
            Bridge.explain('inventory.list', err)
            return nil
        end
        for _, stack in ipairs(page.items or {}) do stacks[stack.slot] = stack end
        version, cursor = page.version, page.nextCursor
        st.slotLimit, st.massLimit = page.slotLimit, page.massLimitG
        if not cursor then return stacks, version end
    end
    return stacks, version
end

local function older(version, than)
    return (tonumber(version) or 0) < (tonumber(than) or 0)
end

--- Read the bag and wait for it. A read that is already waiting when more
--- ask is shared by them.
function Players.readBag(st)
    if st.nextRead then return Citizen.Await(st.nextRead) end
    if st.reading then
        st.nextRead = promise.new()
        Citizen.Await(st.reading)
    end
    local mine = st.nextRead or promise.new()
    st.reading, st.nextRead = mine, nil
    local stacks, version = list(st)
    -- the bridge changed it while the answer was on its way
    if stacks and older(version, st.bagVersion) then stacks, version = list(st) end
    st.readAt = GetGameTimer()
    if stacks then
        local moved = version ~= st.bagVersion
        st.stacks, st.bagVersion = stacks, version
        if moved then
            st.counts = nil
            forget(st, 'items')
            if st.ready then announce(st, { 'items' }) end
        end
    end
    if st.reading == mine then st.reading = nil end
    mine:resolve(stacks ~= nil)
    return stacks ~= nil
end

--- Look again soon when the copy is older than Config.BagAge: nothing
--- tells when a player only moves things about.
function Players.freshen(st)
    local now = GetGameTimer()
    if st.reading or now - (st.readAt or 0) < Config.BagAge then return end
    st.readAt = now
    CreateThread(function() Players.readBag(st) end)
end

-- since fsx_inventory 0.2: a player put something into another slot
AddEventHandler('fsx_inventory:moved', function(source)
    local st = Players.get(source)
    if st then CreateThread(function() Players.readBag(st) end) end
end)

--- How many of the core's item the bag holds.
function Players.count(st, itemId)
    local counts = st.counts
    if not counts then
        counts = {}
        for _, stack in pairs(st.stacks) do counts[stack.itemId] = (counts[stack.itemId] or 0) + stack.quantity end
        st.counts = counts
    end
    local n = (counts[itemId] or 0) - (st.held.items[itemId] or 0)
    for _, entry in pairs(st.held.slots) do
        if entry.id == itemId then n = n - entry.amount end
    end
    return math.max(0, n)
end

--- What to read of the bag: slot -> amount, without what is on its way out.
function Players.amounts(st)
    local out, rest = {}, {}
    for id, n in pairs(st.held.items) do rest[id] = n end
    for _, slot in ipairs(Players.slots(st)) do
        local stack, entry = st.stacks[slot], st.held.slots[slot]
        local n = stack.quantity - (entry and entry.id == stack.itemId and entry.amount or 0)
        local take = math.min(math.max(n, 0), rest[stack.itemId] or 0)
        if take > 0 then rest[stack.itemId] = rest[stack.itemId] - take end
        out[slot] = n - take
    end
    return out
end

--- Changes whenever a script would read another bag.
function Players.bagMark(st) return ('%s.%d'):format(tostring(st.bagVersion), st.held.mark) end

--- The bag's slots in order.
function Players.slots(st)
    local out = {}
    for slot in pairs(st.stacks) do out[#out + 1] = slot end
    table.sort(out)
    return out
end

--- The weight of the bag in grams.
function Players.mass(st)
    local total = 0
    for _, stack in pairs(st.stacks) do
        local def = Catalog.items[stack.itemId]
        total = total + (def and def.massG or 0) * stack.quantity
    end
    return total
end

-- ------------------------------------------------------------ joining and leaving

local QUIET = 1000 -- ms

--- The core says that the bag is another one. Mostly that is what the
--- bridge did itself and the copy has it, or gets it from the receipt that
--- is on its way: then one look later is enough.
local function bagChanged(st)
    local mine = (st.changing or 0) > 0 or GetGameTimer() - (st.changedAt or -QUIET) < QUIET and Bag.fits(st)
    if not mine then return CreateThread(function() Players.readBag(st) end) end
    if st.looking then return end
    st.looking = true
    SetTimeout(QUIET, function()
        st.looking = nil
        if Players.isCurrent(st) then Players.readBag(st) end
    end)
end

local function changed(st, payload)
    local bag
    for _, f in ipairs(payload.fields or {}) do bag = bag or f == 'inventory' end
    Players.touch(st, payload.fields or {})
    if bag then bagChanged(st) end
end

--- Read all again: the core replaced its copy, or changes were lost.
local function reset(st)
    if not st.ready then return end
    st.fields, st.cache = {}, {}
    announce(st, { 'profile', 'job', 'groups', 'balance', 'status', 'session', 'licenses' })
    CreateThread(function() Players.readBag(st) end)
end

local function close(source, reason)
    local st = players[source]
    if not st then return end
    if st.ready then
        Players.on.closing(st, reason)
        Players.keepMeta(st)
    end
    players[source] = nil
    if st.characterId and Players.byCharacter[st.characterId] == st then Players.byCharacter[st.characterId] = nil end
    local was = st.ready
    st.ready, ready = false, nil
    if was then Players.on.closed(st, reason) end
end

local function open(source, actor)
    close(source, 'replaced')
    local st = {
        source = source, actor = actor, fields = {}, stacks = {}, meta = {}, ready = false, cache = {},
        expected = {}, held = { items = {}, slots = {}, money = {}, mark = 0 },
    }
    players[source] = st
    CreateThread(function()
        local tries = 0
        while players[source] == st do
            if Players.readMeta(st) and Players.readBag(st) then break end
            tries = tries + 1
            Wait(math.min(250 * tries, 5000))
        end
        if not Catalog.wait(15000, true) or players[source] ~= st then return end
        local profile = Players.field(st, 'profile')
        if not profile then return end
        st.characterId, st.ready, ready = profile.characterId, true, nil
        Players.byCharacter[st.characterId] = st
        Players.recoverMeta(st)
        Players.on.loaded(st)
    end)
end

local function sourceOf(p)
    local src = Util.source(p.source)
    if src then return src end
    local entry = p.actor and FSX.find({ sessionId = p.actor.sessionId })
    return entry and entry.source or nil
end

local bySession = {}

--- The player an event is about.
local function of(p)
    local id = p and p.actor and p.actor.sessionId
    local st = id and bySession[id]
    if st and players[st.source] == st and st.actor.generation == p.actor.generation then return st end
    return nil
end

local function opened(source, actor)
    open(source, actor)
    bySession[actor.sessionId] = players[source]
end

FSX.on('player.loaded', function(p)
    local src = p and sourceOf(p)
    if src and p.actor then opened(src, p.actor) end
end)

FSX.on('player.closed', function(p)
    local st = of(p)
    if not st then return end
    bySession[p.actor.sessionId] = nil
    close(st.source, p.reason)
end)

FSX.on('player.changed', function(p)
    local st = of(p)
    if st then changed(st, p) end
end)

FSX.on('player.resynced', function(p)
    local st = of(p)
    if st then reset(st) end
end)

FSX.on('observer.reset', function()
    for _, st in pairs(players) do reset(st) end
end)

FSX.on('money.changed', function(p)
    local st = type(p) == 'table' and p.characterId and Players.byCharacter[p.characterId]
    local delta = st and tonumber(p.delta)
    if not delta or delta == 0 then return end
    st.fields.balance, st.fields.accounts = nil, nil
    local mine = askedFor(st, p, delta)
    -- one that is over holds nothing back any more
    if not mine.done then arrived(st, p.kind, delta) end
    forget(st, 'accounts')
    if not st.ready then return end
    Players.moved(st, { p.kind, delta, mine.reason or p.reason, set = mine.set })
    announce(st, { 'accounts' })
end)

AddEventHandler('playerDropped', function()
    local src = Util.source(source)
    if src then close(src, 'dropped') end
end)

--- Players who are already playing when the bridge starts.
local function adopt()
    local list = FSX.players()
    if not list then return SetTimeout(1000, adopt) end
    for _, entry in ipairs(list) do
        if not players[entry.source] then opened(entry.source, entry.actor) end
    end
end

--- Start. Called once the framework's files are loaded.
function Players.start()
    Catalog.load()
    SetTimeout(0, adopt)
end

AddEventHandler('onResourceStart', function(name)
    if name ~= 'fsx_core' then return end
    Catalog.ready = false
    Players.start()
end)

--- The ready player whose public number of `kind` is `value`.
function Players.byNumber(kind, value)
    if value == nil then return nil end
    local entry = FSX.find({ kind = kind, value = tostring(value) })
    return entry and Players.get(entry.source) or nil
end
