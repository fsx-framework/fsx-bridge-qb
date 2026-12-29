-- SPDX-License-Identifier: Apache-2.0
-- Stashes and shops of scripts, opened in fsx_inventory and fsx_lib.

Stores = { shops = {} }

local INVENTORY = 'fsx_inventory'
local known = {} -- stash ID -> what it was defined with
local labels = {} -- stash ID -> its label

--- Any name as a stash ID: 1 to 48 of a-z 0-9 . _ -, a letter first. A name
--- that had to change gets a mark of its own, so two never become one.
function Stores.stashId(name)
    name = Trunks.name(tostring(name))
    local id = name:lower():gsub('[^a-z0-9._%-]', '_')
    if not id:match('^%l') then id = 's' .. id end
    if id == name and #id <= 48 then return id end
    return ('%s-%08x'):format(id:sub(1, 39), GetHashKey(name) & 0xFFFFFFFF)
end

local function gone()
    if GetResourceState(INVENTORY) == 'started' then return false end
    Bridge.warn('inventory', 'fsx_inventory is not running, so stashes and bags of others do not open.')
    return true
end

--- Say it once when the manifest of fsx_inventory does not name the bridge:
--- the core then refuses the stash, and only the player hears of it.
local asked = false
local function askForStashes()
    if asked then return end
    asked = true
    for _, key in ipairs({ 'fsx_stashes', 'fsx_stashe' }) do -- FXServer cuts the s when there is a list
        for i = 0, GetNumResourceMetadata(INVENTORY, key) - 1 do
            if GetResourceMetadata(INVENTORY, key, i) == '@' .. Bridge.NAME then return end
        end
    end
    Bridge.warn('openstash', ("a script opens a stash, but fsx_inventory may not: add '@%s' to fsx_stashes in its fxmanifest.lua and approve it again (docs/installation.md)."):format(Bridge.NAME))
end

--- A framework's files may keep the names of stashes.
function Stores.made() end

local MOST_SLOTS, MOST_WEIGHT = 64, 1000000 -- of the core, in one stash

--- The slots and the weight a stash gets. A script that asks for more than
--- the core allows is named once.
local function size(name, o)
    local slots = Util.int(Util.round(o.slots)) or Config.Stash.slots
    local mass = Util.int(Util.round(o.weight)) or Config.Stash.weight
    if slots > MOST_SLOTS or mass > MOST_WEIGHT then
        local script = Bridge.caller()
        Bridge.warn('stashsize|' .. script, ('%s makes the stash "%s" with %d slots and %s kg. The core allows %d slots and %s kg in one stash, so it gets no more than that.'):format(
            script, Util.plain(name), slots, Util.grouped(mass // 1000), MOST_SLOTS, Util.grouped(MOST_WEIGHT // 1000)))
    end
    return math.max(1, math.min(slots, MOST_SLOTS)), math.max(1, math.min(mass, MOST_WEIGHT))
end

--- Make the stash if it is new. `o`: label, slots, weight in grams and
--- owner, a character ID for one that only this character may open. With
--- `there` it is one that exists, and stays as it is. Returns its ID, or
--- nil.
function Stores.define(name, o)
    if Boxes.find(name).kind == 'vehicle' then return nil end -- the core has made it
    local id = Stores.stashId(name)
    o = type(o) == 'table' and o or {}
    if o.there then return id end
    local slots, mass = size(name, o)
    local label = tostring(o.label or name):sub(1, 48)
    local mark = ('%d|%d|%s|%s'):format(slots, mass, label, o.owner or '')
    if known[id] == mark then return id end
    if not Bridge.canWait('the call that makes a stash') then return nil end
    local receipt, err = Bridge.commit(nil, function(op)
        return FSX.stash.define({
            stashId = id, label = label, slotLimit = slots, massLimitG = mass, owner = o.owner and { characterId = o.owner } or nil,
        }, op)
    end)
    if not receipt then
        if known[id] then return id end
        -- it holds more than the new size allows, so it stays as it is. The
        -- same answer for one that is not there: stash_limit is used up.
        if err and err.code == 'LIMIT_EXCEEDED' and Boxes.peek(name, { kind = 'stash', id = id }) then return id end
        Bridge.explain('making a stash', err)
        Bridge.warn('stash|' .. tostring(err and err.code), ('the stash "%s" was not made: %s.'):format(tostring(name), tostring(err and err.code)))
        return nil
    end
    known[id], labels[id] = mark, label
    Stores.made(id, name)
    Trunks.made(id, tostring(name))
    return id
end

--- The stash `id` is gone: the next script that names it makes it again.
function Stores.forget(id) known[id], labels[id] = nil, nil end

function Stores.open(st, name, o)
    if gone() then return false end
    if not Hooks.ask('openInventory', { source = st.source, inventoryId = name, inventoryType = 'stash' }) then return false end
    local at = Boxes.find(name)
    if at.kind == 'vehicle' then return Trunks.open(st, at.plate, at.part) end
    local id = Stores.define(name, o)
    if not id then return false end
    askForStashes()
    return exports[INVENTORY]:openStash(st.source, id) == true
end

--- Show the bag of the player `target` to `st`. `forced` false: only while
--- they are down or have their hands up (since fsx_inventory 0.2).
function Stores.search(st, target, forced)
    return not gone() and exports[INVENTORY]:search(st.source, target, forced ~= false) == true
end

function Stores.close(st)
    if GetResourceState(INVENTORY) == 'started' then exports[INVENTORY]:close(st.source) end
end

--- What a stash holds: a list of stacks and { label, slots, mass }, or
--- nil.
function Stores.list(name)
    local box = Boxes.read(name)
    if not box then return nil end
    local out = {}
    for _, stack in pairs(box.stacks) do out[#out + 1] = stack end
    table.sort(out, function(a, b) return a.slot < b.slot end)
    return out, { label = labels[Stores.stashId(name)], slots = box.slotLimit, mass = box.massLimit }
end

-- ------------------------------------------------------------ shops

--- A shop: `o` has label, items { { name, price, amount?, info?, payWith? } },
--- moneyTypes to pay with, and coords and groups to limit it. `payWith` is
--- the one money type of a price.
function Stores.shop(name, o)
    local list = {}
    for _, it in pairs(type(o.items) == 'table' and o.items or {}) do
        local price = tonumber(it.price)
        if type(it.name) == 'string' and price and price >= 0 then
            list[#list + 1] = { name = it.name, price = price, amount = Util.int(it.amount or it.count), info = it.info or it.metadata,
                slot = Util.int(it.slot) or #list + 1, grade = it.grade, license = it.license or it.requiredLicense, payWith = it.payWith }
        end
    end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    Stores.shops[name] = {
        name = name, label = tostring(o.label or name), items = list, coords = o.coords, groups = o.groups,
        moneyTypes = o.moneyTypes or Config.Shop.moneyTypes, resource = Bridge.caller(),
    }
end

local function near(st, at)
    local x, y, z = Util.point(at)
    if not x then return true end
    local c = GetEntityCoords(GetPlayerPed(st.source))
    local dx, dy, dz = c.x - x, c.y - y, c.z - z
    return dx * dx + dy * dy + dz * dz <= Config.Shop.distance ^ 2
end

--- The framework's files say which licences a player has for scripts:
--- (st, name) -> true or false. Without this only the core's count.
Stores.licensed = nil

--- Whether the player has the grade and the licence that a thing needs.
local function entitled(st, shop, it)
    if it.grade and shop.groups then
        local held, ok = Acts.groups(st), false
        for group in pairs(type(shop.groups) == 'table' and shop.groups or { [shop.groups] = 0 }) do
            ok = ok or (held[group] or -1) >= (Util.int(it.grade) or 0)
        end
        if not ok then return false end
    end
    if not it.license then return true end
    local held = Players.field(st, 'licenses') or {}
    for _, name in ipairs(type(it.license) == 'table' and it.license or { it.license }) do
        local own = held[(Config.Licences or {})[name] or name]
        if Players.licenceCounts(own) or Stores.licensed and Stores.licensed(st, name) then return true end
    end
    return false
end

local function mayBuy(st, shop)
    if shop.groups and not Acts.inGroup(Acts.groups(st), shop.groups) then return false end
    if type(shop.coords) ~= 'table' or shop.coords.x then return near(st, shop.coords) end
    for _, at in pairs(shop.coords) do
        if near(st, at) then return true end
    end
    return next(shop.coords) == nil
end

--- Sell `amount` of one thing. The money comes back when the item does not
--- fit.
local function sell(st, shop, item, amount, moneyType)
    if not mayBuy(st, shop) then return 'far' end
    if not entitled(st, shop, item) then return 'right' end
    local sale = {
        source = st.source, shopType = shop.name, item = item, itemName = item.name, count = amount, price = item.price,
        totalPrice = item.price * amount, currency = moneyType,
    }
    if not Hooks.ask('buyItem', sale) then return 'right' end
    if item.amount and item.amount < amount then return 'stock' end
    local function stock(n) if item.amount then item.amount = item.amount + n end end
    stock(-amount) -- before anything waits: somebody else buys too
    if not Items.canCarry(st, item.name, amount) then
        stock(amount)
        return 'room'
    end
    local total = item.price * amount
    if not Acts.removeMoney(st, moneyType, total, 'shop') then
        stock(amount)
        return 'money'
    end
    if Items.add(st, item.name, amount, item.info, 'shop') then
        Hooks.done('buyItem', sale)
        return nil
    end
    stock(amount)
    Acts.addMoney(st, moneyType, total, 'shop-refund')
    return 'room'
end

local NAMED = 5 -- missing items that the console names

--- Say once what a shop leaves out.
local function without(shop, missing)
    if #missing == 0 then return end
    local rest = #missing - NAMED
    Bridge.warn('shop|' .. shop.name, ('the shop "%s" of %s leaves out what fsx.toml does not have: %s%s.'):format(
        Util.plain(shop.name), shop.resource, Util.plain(table.concat(missing, ', ', 1, math.min(#missing, NAMED))), rest > 0 and (' and %d more'):format(rest) or ''))
end

--- The price of a thing as text: `$5`, or `5 crypto` for money that the core
--- does not have.
local function priced(it)
    local own = it.payWith and Acts.own(it.payWith)
    return L(own and 'shop_price_own' or 'shop_price', Util.grouped(it.price), own)
end

--- What a thing can be paid with, for the form.
local function payments(shop, it)
    local out = {}
    for _, moneyType in ipairs(it.payWith and { it.payWith } or shop.moneyTypes) do
        local key = 'money_' .. moneyType
        local label = L(key)
        if Acts.kind(moneyType) then out[#out + 1] = { value = moneyType, label = label ~= key and label or moneyType } end
    end
    if #out == 0 and it.payWith then out[1] = { value = it.payWith, label = it.payWith } end
    return out
end

--- Show a shop as a menu of fsx_lib: the thing, then how many and how.
function Stores.openShop(st, name)
    local shop = Stores.shops[name]
    if not shop or not mayBuy(st, shop) or not Hooks.ask('openShop', { source = st.source, shopType = shop.name }) then return false end
    local here = GetEntityCoords(GetPlayerPed(st.source))
    local rows, missing = {}, {}
    for i, it in ipairs(shop.items) do
        local def = Catalog.items[Items.id(it.name) or '']
        if def then
            rows[#rows + 1] = {
                label = def.label, value = i, disabled = it.amount == 0 or not entitled(st, shop, it) or nil,
                description = it.amount and L('shop_stock', priced(it), it.amount) or priced(it),
            }
        else
            missing[#missing + 1] = it.name
        end
    end
    without(shop, missing)
    if #rows == 0 then
        exports.fsx_lib:notify(st.source, { text = L('shop_empty'), kind = 'error' })
        return false
    end
    CreateThread(function()
        local pick = promise.new()
        if not exports.fsx_lib:menu(st.source, { title = shop.label, items = rows, timeout = 120000 }, function(value) pick:resolve(value or false) end) then return end
        local item = shop.items[Citizen.Await(pick) or 0]
        if not item then return end
        local pay = payments(shop, item)
        local values = exports.fsx_lib:inputDialog(st.source, Catalog.items[Items.id(item.name)].label, {
            { type = 'number', label = L('shop_amount'), min = 1, max = math.min(item.amount or 100, 100), default = 1, step = 1, required = true },
            { type = 'select', label = L('shop_pay'), options = pay, default = pay[1] and pay[1].value, required = true },
        })
        if not values or not Players.isCurrent(st) then return end
        local at = GetEntityCoords(GetPlayerPed(st.source))
        local amount = Util.int(values[1])
        local why = (not amount or amount < 1 or amount > 100) and 'stock' or #(at - here) > Config.Shop.distance and 'far'
            or sell(st, shop, item, amount, item.payWith or values[2])
        exports.fsx_lib:notify(st.source, { text = L(why and 'shop_no_' .. why or 'shop_done'), kind = why and 'error' or 'success' })
    end)
    return true
end

AddEventHandler('onResourceStop', function(name)
    for id, shop in pairs(Stores.shops) do
        if shop.resource == name then Stores.shops[id] = nil end
    end
end)
