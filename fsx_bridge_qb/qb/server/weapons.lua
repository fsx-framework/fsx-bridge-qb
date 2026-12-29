-- SPDX-License-Identifier: Apache-2.0
-- Weapons of the bag for the server's own weapon script. qb-inventory tells
-- the player's game which weapon is used, and takes one out of the hand
-- when it leaves the bag. fsx_inventory asks the handler of the item, which
-- is the bridge here: `setup` writes the lines for fsx.toml.

local SCRIPT = 'qb-weapons'
local USE, CHECK = SCRIPT .. ':client:UseWeapon', SCRIPT .. ':client:CheckWeapon'

Weapons = {}

--- Whether a weapon script runs that waits for the inventory.
function Weapons.wanted() return Bridge.standsFor('qb-inventory') and Bridge.isRunning(SCRIPT) end

--- The weapons of fsx.toml that no resource handles.
function Weapons.open()
    local out = {}
    for id, def in pairs(Catalog.items) do
        if def.weapon and not def.use then out[#out + 1] = id end
    end
    return out
end

-- ------------------------------------------------------------ using one

local function use(ctx)
    local st = Players.get(ctx.source)
    if not st then return nil, { code = 'NOT_READY', message = 'no character' } end
    local item = Data.item({ slot = ctx.slot, itemId = ctx.itemId, quantity = ctx.quantity, label = ctx.label, metadata = ctx.metadata })
    local quality = tonumber(item.info.quality)
    st.hand = { itemId = ctx.itemId, instanceId = ctx.instanceId, name = item.name, info = item.info }
    TriggerClientEvent(USE, st.source, item, quality == nil or quality > 0)
    return { used = true }
end

local function same(a, b) return a & 0xFFFFFFFF == b & 0xFFFFFFFF end

--- The bag changed: the weapon that was used last may be gone.
function Weapons.changed(st)
    local hand = st.hand
    if not hand then return end
    for _, stack in pairs(st.stacks) do
        if stack.itemId == hand.itemId and stack.instanceId == hand.instanceId then return end
    end
    st.hand = nil
    local ped, hash = GetPlayerPed(st.source), GetHashKey(Catalog.items[hand.itemId].weapon.hash)
    local drawn = same(GetSelectedPedWeapon(ped), hash)
    RemoveWeaponFromPed(ped, hash)
    -- UseWeapon puts away what is drawn, but would draw what is not
    if drawn then return TriggerClientEvent(USE, st.source, { name = hand.name, info = hand.info }, false) end
    TriggerClientEvent(CHECK, st.source, hand.name)
end

-- ------------------------------------------------------------ at the start

local function hint()
    local open = Weapons.wanted() and #Weapons.open() or 0
    if open > 0 then
        Bridge.warn('weapons', ('%d weapons of fsx.toml cannot be used yet. Type %s setup in the console for the lines to add.'):format(open, Bridge.NAME))
    end
end

if Bridge.standsFor('qb-inventory') then
    Catalog.whenReady(function()
        for id, def in pairs(Catalog.items) do
            if def.weapon and def.use and def.use.handler == Bridge.NAME then
                local _, err = FSX.inventory.onUse(id, use)
                if err then Bridge.explain('inventory.onUse', err) end
            end
        end
        hint()
    end)
    AddEventHandler('onResourceStart', function(name)
        if name == SCRIPT then Catalog.whenReady(hint) end
    end)
end
