-- SPDX-License-Identifier: Apache-2.0
-- exports.ox_inventory on the player's side. A real resource of that name
-- keeps its name.

Ox = {}
local O = {}

--- How much money of a type the player has. The framework's files say it.
function Ox.money(_) return nil end

--- The money that a script means by an item of this name, or nil.
local function coins(name)
    local moneyType = type(name) == 'string' and (Config.MoneyItems or {})[name:lower()]
    if not moneyType or Catalog.items[Items.id(name) or ''] then return nil end
    return {
        name = name:lower(), label = L('money'), count = math.floor(tonumber(Ox.money(moneyType)) or 0), weight = 0, slot = 0, stack = true, close = true,
        description = '', metadata = {},
    }
end

local function oxName(name)
    return name:find('^weapon_') and name:upper() or name
end

local function definition(name)
    local def = Catalog.items[Items.id(name) or '']
    if not def then return coins(name) end
    local script = Items.name(def.id)
    return {
        name = oxName(script), label = def.label, weight = def.massG, stack = not def.unique, close = true, description = '', count = Bag.count(script),
        weapon = def.weapon and true or nil, client = { image = Config.ItemImage and Config.ItemImage:format(def.id) or nil },
    }
end

local function view(row)
    local def, info = Catalog.items[Items.id(row[2])] or {}, row[4] or {}
    return {
        name = oxName(row[2]), label = info.label or def.label or row[2], slot = row[1], count = row[3], weight = (def.massG or 0) * row[3],
        stack = not def.unique, close = true, description = info.description or '', metadata = info,
    }
end

local function matches(info, filter, strict)
    if type(filter) == 'string' then filter = { type = filter } end
    if type(filter) ~= 'table' or not next(filter) then return true end
    if strict then return Util.same(info or {}, filter) end
    for k, v in pairs(filter) do
        if not Util.same((info or {})[k], v) then return false end
    end
    return true
end

local function find(item, metadata, strict)
    local money = coins(item)
    if money then return { money.count > 0 and money or nil } end
    local id, out = Items.id(item), {}
    for _, row in ipairs(Bag.rows) do
        if Items.id(row[2]) == id and matches(row[4], metadata, strict) then out[#out + 1] = view(row) end
    end
    return out
end

local function total(list)
    local n = 0
    for _, it in ipairs(list) do n = n + it.count end
    return n
end

-- ------------------------------------------------------------ reading

function O.Items(name)
    Catalog.wait()
    if name ~= nil then return definition(name) end
    local out = {}
    for id in pairs(Catalog.items) do
        local it = definition(id)
        out[it.name] = it
    end
    return out
end
O.ItemList = O.Items

function O.Search(search, items, metadata)
    if not items then return false end
    local out, one = {}, type(items) == 'string' or #items == 1
    for _, item in ipairs(type(items) == 'table' and items or { items }) do
        local list = find(item, metadata)
        out[item] = (search == 'count' or search == 2) and total(list) or search ~= 'count' and list
        if one then return out[item] end
    end
    return next(out) and out or false
end

function O.GetItemCount(item, metadata, strict) return total(find(item, metadata, strict)) end
function O.GetSlotsWithItem(item, metadata, strict) return find(item, metadata, strict) end
function O.GetSlotWithItem(item, metadata, strict) return find(item, metadata, strict)[1] end

function O.GetSlotIdsWithItem(item, metadata, strict)
    local out = {}
    for i, it in ipairs(find(item, metadata, strict)) do out[i] = it.slot end
    return out
end

function O.GetSlotIdWithItem(item, metadata, strict) return O.GetSlotIdsWithItem(item, metadata, strict)[1] end

function O.GetPlayerItems()
    local out = {}
    for _, row in ipairs(Bag.rows) do out[row[1]] = view(row) end
    return out
end

function O.GetPlayerWeight()
    local mass = 0
    for _, it in pairs(O.GetPlayerItems()) do mass = mass + it.weight end
    return mass
end

function O.GetPlayerMaxWeight() return Bag.massLimit end

--- The weapon in the hand, if it is in the bag.
function O.getCurrentWeapon()
    local hash = GetSelectedPedWeapon(PlayerPedId()) & 0xFFFFFFFF
    for _, row in ipairs(Bag.rows) do
        local def = Catalog.items[Items.id(row[2])]
        if def and def.weapon and def.weapon.hash and GetHashKey(def.weapon.hash) & 0xFFFFFFFF == hash then
            local out = view(row)
            out.hash, out.ammo = GetHashKey(def.weapon.hash), def.weapon.ammoItem and Items.name(def.weapon.ammoItem) or nil
            return out
        end
    end
    return nil
end

-- ------------------------------------------------------------ opening

function O.openInventory(kind, data)
    if kind == nil then return ExecuteCommand('inventory') end
    -- only what the server needs to find the place
    if type(data) == 'table' then data = { id = data.id, type = data.type } end
    TriggerServerEvent(Bridge.NAME .. ':ox:open', kind, data)
end

function O.closeInventory() TriggerServerEvent(Bridge.NAME .. ':ox:close') end

function O.openNearbyInventory()
    local player, distance = World.closestPlayer(nil)
    if player and player ~= -1 and distance <= 3.0 then O.openInventory('player', GetPlayerServerId(player)) end
end

-- the page of fsx_inventory shows the details and notices itself
function O.displayMetadata() end
function O.setStashTarget() end
function O.weaponWheel() end
function O.suppressItemNotifications() end

function O.notify(data)
    if type(data) == 'table' then Screen.notify(data.description or data.title or data.text or '', data.type, data.duration, data.description and data.title or nil) end
end

-- ------------------------------------------------------------ using

--- A script finished what an item does: the server takes it.
function O.useItem(data, cb)
    CreateThread(function()
        local ok = Callbacks.await(Bridge.NAME .. ':ox:used', type(data) == 'table' and data.slot or nil)
        if Util.isFunction(cb) then cb(ok == true and data or false) end
    end)
end

RegisterNetEvent(Bridge.NAME .. ':ox:use', function(target, def, slot)
    local resource, fn = tostring(target):match('^([^.]+)%.(.+)$')
    if not resource or GetResourceState(resource) ~= 'started' or not slot then return end
    def.slot = slot.slot
    local script = exports[resource]
    script[fn](script, def, slot)
end)

RegisterNetEvent('ox_inventory:disarm', function() SetCurrentPedWeapon(PlayerPedId(), GetHashKey('WEAPON_UNARMED'), true) end)
RegisterNetEvent('ox_inventory:notify', O.notify)
RegisterNetEvent('ox_inventory:closeInventory', O.closeInventory)
RegisterNetEvent('ox_inventory:openInventory', O.openInventory)

-- ------------------------------------------------------------ telling

local WATCH = 500 -- ms between two looks at the hand
local watching, held = false, nil

--- Whether a weapon is in the bag.
local function armed()
    for _, row in ipairs(Bag.rows) do
        local def = Catalog.items[Items.id(row[2])]
        if def and def.weapon then return true end
    end
    return false
end

--- Tell scripts which weapon is in the hand. It looks only while the bag
--- has a weapon.
local function watch()
    if watching or not armed() then return end
    watching = true
    CreateThread(function()
        repeat
            local hash = GetSelectedPedWeapon(PlayerPedId())
            if hash ~= held then
                held = hash
                TriggerEvent('ox_inventory:currentWeapon', O.getCurrentWeapon())
            end
            Wait(WATCH)
        until not armed()
        watching = false
        if held then TriggerEvent('ox_inventory:currentWeapon', nil) end
        held = nil
    end)
end

if not Bridge.isRunning('ox_inventory') then
    Bridge.answer('ox_inventory', O)
    table.insert(Bag.on, watch)
    -- the slots that changed, and the new count of each item
    table.insert(Bag.on, function(before)
        local old, changes, counts = {}, {}, {}
        for _, row in ipairs(before) do
            old[row[1]] = row
            counts[row[2]] = (counts[row[2]] or 0) + row[3]
        end
        for _, row in ipairs(Bag.rows) do
            if not Util.same(old[row[1]], row) then changes[row[1]] = view(row) end
            old[row[1]] = nil
            counts[row[2]] = (counts[row[2]] or 0) - row[3]
        end
        for slot in pairs(old) do changes[slot] = false end
        if next(changes) then TriggerEvent('ox_inventory:updateInventory', changes) end
        for name, diff in pairs(counts) do
            if diff ~= 0 then TriggerEvent('ox_inventory:itemCount', oxName(name), Bag.count(name)) end
        end
    end)
end
