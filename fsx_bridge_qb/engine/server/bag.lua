-- SPDX-License-Identifier: Apache-2.0
-- What the bridge changed in a bag, from the receipt of the core: the copy
-- is right at once and nothing has to be read again. Each function returns
-- false when the copy does not fit to the receipt, because somebody else
-- changed the bag meanwhile: read it then.

Bag = {}

--- A copy of the stacks when the receipt's change is the next one of the
--- bag; true when the copy has it already; else false.
local function start(st, result)
    local new, have = tonumber(result.version), tonumber(st.bagVersion)
    if not new or not have then return false end
    if new <= have then return true end
    if new > have + 1 then return false end
    local out = {}
    for slot, stack in pairs(st.stacks) do out[slot] = stack end
    return out
end

local function finish(st, stacks, result)
    local now = GetGameTimer()
    st.stacks, st.bagVersion, st.readAt, st.changedAt, st.counts = stacks, result.version, now, now, nil
    Players.forget(st, 'items')
    if st.ready then Players.announce(st, { 'items' }) end
    return true
end

local function with(stack, field, value)
    local out = {}
    for k, v in pairs(stack) do out[k] = v end
    out[field] = value
    return out
end

--- `result.quantity` of an item came in. The core fills started stacks
--- first, then empty slots, from the first slot on.
function Bag.gave(st, def, result)
    local stacks = start(st, result)
    if type(stacks) ~= 'table' then return stacks end
    local left, ids = result.quantity, def.unique and result.instanceIds or nil
    if def.unique and (type(ids) ~= 'table' or #ids ~= left) then return false end
    local limit, slots = def.unique and 1 or def.stackLimit or 1, st.slotLimit or 0
    for slot = 1, def.unique and 0 or slots do
        local stack = stacks[slot]
        if left > 0 and stack and stack.itemId == def.id and stack.quantity < limit then
            local more = math.min(left, limit - stack.quantity)
            stacks[slot], left = with(stack, 'quantity', stack.quantity + more), left - more
        end
    end
    for slot = 1, slots do
        if left > 0 and not stacks[slot] then
            local more = math.min(left, limit)
            stacks[slot] = {
                slot = slot, itemId = def.id, label = def.label, quantity = more,
                instanceId = ids and ids[#ids - left + 1], metadata = ids and Util.copy(result.metadata or {}) or nil,
            }
            left = left - more
        end
    end
    return left == 0 and finish(st, stacks, result)
end

--- Some went out: `result.slots` says what is left in each slot.
function Bag.took(st, result)
    local stacks = start(st, result)
    if type(stacks) ~= 'table' then return stacks end
    if type(result.slots) ~= 'table' or #result.slots == 0 then return false end
    for _, now in ipairs(result.slots) do
        local stack = stacks[now.slot]
        if not stack or stack.itemId ~= now.itemId then return false end
        stacks[now.slot] = now.quantity > 0 and with(stack, 'quantity', now.quantity) or nil
    end
    return finish(st, stacks, result)
end

--- The unique item in `result.slot` has other details.
function Bag.detailed(st, result)
    local stacks = start(st, result)
    if type(stacks) ~= 'table' then return stacks end
    local stack = stacks[result.slot]
    if not stack or not stack.instanceId or stack.instanceId ~= result.instanceId or not result.metadata then return false end
    stacks[result.slot] = with(stack, 'metadata', result.metadata)
    return finish(st, stacks, result)
end

--- Whether the copy has as many slots and as much weight as the core says.
function Bag.fits(st)
    local now, used = FSX.player(st.actor, 'inventory'), 0
    for _ in pairs(st.stacks) do used = used + 1 end
    return type(now) == 'table' and now.slotsUsed == used and now.mass == Players.mass(st)
end
