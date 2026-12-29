-- SPDX-License-Identifier: Apache-2.0
-- Events of older versions of qb-inventory, which scripts send from a
-- player's side. The player's game names the stash then, so nothing of it
-- opens until Config.StashesFromClients is on.

local OWNER = 'qb-inventory'
local EVERY = 500      -- ms between two events of a player
local LONGEST = 100    -- letters in a name
local MOST_NEW = 20    -- stashes that the game of one character may make

local new = {} -- character ID -> how many it made

--- A name from a player's game, or nil.
local function text(value)
    if math.type(value) == 'integer' then value = tostring(value) end
    if type(value) ~= 'string' or value == '' or #value > LONGEST or value:find('%c') then return nil end
    return value
end

--- Whether the owner allows it. If not, the console names the setting.
local function allowed(kind, id)
    if Config.StashesFromClients then return true end
    Bridge.warn('fromclients', ('a client script opens the %s "%s", which is off. To allow it: setr fsx:%s:StashesFromClients "true" (docs/configuration.md).'):format(kind, Util.plain(id), Bridge.NAME))
    return false
end

--- Whether the name is one of a vehicle's: those open only near it.
local function ofVehicle(id)
    return id:lower():find('^trunk%-') ~= nil or id:lower():find('^glovebox%-') ~= nil or Boxes.find(id).kind == 'vehicle'
end

local OPEN = {}

--- One that is there opens as it is; a new one gets the size of the script.
function OPEN.stash(st, id, other)
    if ofVehicle(id) then return end
    local box, err = Boxes.peek(id)
    if not box then
        if not err or err.code ~= 'INVALID_ARGUMENT' then return Bridge.explain('reading stashes', err) end
        local made = new[st.characterId] or 0
        if made >= MOST_NEW then
            return Bridge.warn('newstashes', ('the game of one player asks for more than %d new stashes: the rest is not made.'):format(MOST_NEW))
        end
        new[st.characterId] = made + 1
    end
    if not Players.isCurrent(st) then return end
    other = type(other) == 'table' and other or {}
    local label = text(other.label)
    Stores.open(st, id, { there = box ~= nil, label = label and Util.cut(label, 48), slots = tonumber(other.slots), weight = tonumber(other.maxweight) })
end

function OPEN.trunk(st, plate) Trunks.open(st, plate, 'trunk') end
function OPEN.glovebox(st, plate) Trunks.open(st, plate, 'glovebox') end

--- Only a shop that a server script made, with its prices.
function OPEN.shop(st, id)
    if Config.StashesFromClients and Stores.shops[id] then return Stores.openShop(st, id) end
    Bridge.warn('oldshop', ('a client script asks for the shop "%s", which does nothing. If the shop does not open, make it on the server with CreateShop and OpenShop of qb-inventory.'):format(Util.plain(id)))
end

function OPEN.otherplayer(st, id) Ox.open(st, 'player', id, false) end

Near.on('inventory:server:OpenInventory', OWNER, EVERY, function(st, kind, id, other)
    if Near.bound(st) or Player(st.source).state.inv_busy then return end
    if kind == nil or id == nil then
        if GetResourceState('fsx_inventory') == 'started' then exports.fsx_inventory:open(st.source) end
        return
    end
    id = text(id)
    local open = type(kind) == 'string' and OPEN[kind]
    if not id or not open or kind ~= 'shop' and not allowed(kind, id) then return end
    open(st, id, other)
end)

-- the core keeps what is in a stash at every change
for _, name in ipairs({ 'SaveInventory', 'SetIsOpenState' }) do
    RegisterNetEvent('inventory:server:' .. name, function() end)
end

Bridge.callbacks['qb-inventory:server:GetStashItems'] = { resource = Bridge.NAME, fn = function(source, reply, id)
    local st, items = Players.get(source), {}
    id = text(id)
    if st and id and allowed('stash', id) and not ofVehicle(id) then
        for _, stack in ipairs(Stores.list(id) or {}) do items[stack.slot] = Data.item(stack) end
    end
    reply(items)
end }
