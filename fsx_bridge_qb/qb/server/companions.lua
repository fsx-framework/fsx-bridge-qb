-- SPDX-License-Identifier: Apache-2.0
-- qb-inventory for scripts, on fsx_inventory. A real resource of that name
-- keeps its name.

local function stateOf(identifier) return StateOf(identifier) end

local I = {}

-- ------------------------------------------------------------ items

function I.AddItem(identifier, item, amount, slot, info, reason)
    local st = stateOf(identifier)
    if not st then return (Boxes.add(identifier, item, amount, info, reason)) end
    return (Items.add(st, item, amount, info, reason, slot))
end

function I.RemoveItem(identifier, item, amount, slot, reason)
    local st = stateOf(identifier)
    if not st then return (Boxes.remove(identifier, item, amount, slot, reason)) end
    return (Items.remove(st, item, amount, slot, reason))
end

function I.CanAddItem(identifier, item, amount)
    local st = stateOf(identifier)
    if not st then return Boxes.canCarry(identifier, item, amount) end
    return Items.canCarry(st, item, amount)
end

function I.HasItem(source, items, amount)
    local st = stateOf(source)
    return st ~= nil and Items.has(st, items, amount)
end

function I.GetItemCount(source, items)
    local st, total = stateOf(source), 0
    if not st then return nil end
    for id in pairs(Items.wanted(items, 1)) do total = total + Players.count(st, id) end
    return total
end

I.GetItemByName, I.GetItemsByName, I.GetItemBySlot = WithPlayer('GetItemByName'), WithPlayer('GetItemsByName'), WithPlayer('GetItemBySlot')
I.ClearInventory = WithPlayer('ClearInventory', false)

local setBag = WithPlayer('SetInventory', false)
function I.SetInventory(identifier, items, reason)
    if stateOf(identifier) then return setBag(identifier, items, reason) end
    return Boxes.set(identifier, items, reason)
end

function I.ClearStash(identifier) Boxes.clear(identifier) end

function I.SetItemData(source, item, key, value, slot)
    local st, id = stateOf(source), Items.id(item)
    if not st or type(key) ~= 'string' then return false end
    slot = Util.int(slot)
    for _, s in ipairs(Players.slots(st)) do
        if st.stacks[s].itemId == id and (not slot or s == slot) then
            local info = Items.info(st.stacks[s].metadata, id)
            if key == 'info' and type(value) == 'table' then info = value else info[key] = value end
            return Items.setInfo(st, s, info)
        end
    end
    return false
end

function I.UseItem(item, source, data)
    return QBCore.Functions.UseItem(source, type(data) == 'table' and data or item)
end

-- ------------------------------------------------------------ lists and weights

function I.GetSlotsByItem(items, name)
    local out = {}
    for slot, item in pairs(items or {}) do
        if item.name == tostring(name):lower() then out[#out + 1] = slot end
    end
    return out
end

function I.GetFirstSlotByItem(items, name)
    local slots = I.GetSlotsByItem(items, name)
    table.sort(slots)
    return slots[1]
end

function I.GetTotalWeight(items)
    local total = 0
    for _, item in pairs(items or {}) do total = total + (item.weight or 0) * (item.amount or 0) end
    return total
end

function I.GetFreeWeight(source)
    local st = stateOf(source)
    return st and math.max(0, (st.massLimit or 0) - Players.mass(st)) or 0
end

function I.GetSlots(identifier)
    local st = stateOf(identifier)
    if not st then
        local list, limits = Stores.list(identifier)
        if not list then return nil end
        return #list, math.max(0, (limits.slots or 0) - #list)
    end
    local used = #Players.slots(st)
    return used, (st.slotLimit or 0) - used
end

-- ------------------------------------------------------------ stashes and shops

function I.OpenInventory(source, identifier, data)
    local st = stateOf(source)
    if not st or Player(st.source).state.inv_busy then return end
    if identifier == nil then
        if GetResourceState('fsx_inventory') == 'started' then exports.fsx_inventory:open(st.source) end
        return
    end
    data = type(data) == 'table' and data or {}
    Stores.open(st, identifier, { label = data.label, slots = data.slots, weight = data.maxweight or data.maxWeight })
end

function I.OpenInventoryById(source, target)
    local st = stateOf(source)
    if st then Stores.search(st, Util.source(target) or 0) end
end

function I.CloseInventory(source)
    local st = stateOf(source)
    if st then Stores.close(st) end
end

function I.CreateInventory(identifier, data)
    data = type(data) == 'table' and data or {}
    Stores.define(identifier, { label = data.label, slots = data.slots, weight = data.maxweight })
end

function I.GetInventory(identifier)
    local list, limits = Stores.list(identifier)
    if not list then return nil end
    local items = {}
    for _, stack in ipairs(list) do items[stack.slot] = Data.item(stack) end
    return { items = items, label = limits.label or identifier, slots = limits.slots, maxweight = limits.mass, isOpen = false }
end

function I.CreateShop(data)
    if type(data) ~= 'table' then return end
    if data.name then return Stores.shop(data.name, data) end
    for key, shop in pairs(data) do
        local name = type(shop) == 'table' and (shop.name or type(key) == 'string' and key)
        if name then Stores.shop(name, shop) end
    end
end

function I.OpenShop(source, name)
    local st = stateOf(source)
    if st then Stores.openShop(st, name) end
end

function I.LoadInventory(source)
    local st = stateOf(source)
    return st and Data.part(st, 'items') or {}
end

function I.SaveInventory() return true end

I.AddHook, I.RemoveHook, I.AddListener, I.RemoveListener = QbHooks.addHook, QbHooks.removeHook, QbHooks.addListener, QbHooks.removeListener
-- forgets the stash until the next start: its items stay, as in QB
function I.RemoveInventory() end

if Bridge.standsFor('qb-inventory') then Bridge.answer('qb-inventory', I) end

-- scripts that still open a shop or a stash from the player's side
RegisterNetEvent('qb-inventory:server:closeInventory', function() end)
