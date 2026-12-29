-- SPDX-License-Identifier: Apache-2.0
-- What goes to a player's game: only what is different from what it has.

Wire = {}

local function row(slot, stack)
    return { slot, Items.name(stack.itemId), stack.quantity, stack.metadata and Items.info(stack.metadata, stack.itemId) or nil }
end

local function sameStack(a, b)
    return a == b or (a.itemId == b.itemId and a.quantity == b.quantity and Util.same(a.metadata, b.metadata))
end

--- The bag as { rows, massLimit, slotLimit }. Without `whole` only the
--- slots that changed, with a fourth part: the slots that are empty now.
--- Returns nil when nothing changed.
function Wire.bag(st, whole)
    local told = not whole and st.told or nil
    local rows, gone = {}, told and {} or nil
    for _, slot in ipairs(Players.slots(st)) do
        local stack, before = st.stacks[slot], told and told.stacks[slot]
        if not before or not sameStack(stack, before) then rows[#rows + 1] = row(slot, stack) end
    end
    if told then
        for slot in pairs(told.stacks) do
            if not st.stacks[slot] then gone[#gone + 1] = slot end
        end
        if #rows == 0 and #gone == 0 and told.mass == st.massLimit and told.slots == st.slotLimit then return nil end
    end
    st.told = { stacks = st.stacks, mass = st.massLimit, slots = st.slotLimit }
    return { rows, st.massLimit or 0, st.slotLimit or 0, gone }
end

--- What to change in the table `before` to have `now`: { set, unset }.
function Wire.change(before, now)
    local set, unset = {}, {}
    for k, v in pairs(now) do
        if not Util.same(v, before[k]) then set[k] = v end
    end
    for k in pairs(before) do
        if now[k] == nil then unset[#unset + 1] = k end
    end
    return { set, unset }
end

--- A game that starts after its player (the bridge was restarted) asks
--- once for everything.
RegisterNetEvent(Bridge.NAME .. ':hello', function()
    local st = Players.get(source)
    if not st or st.greeted then return end
    st.greeted = true
    Players.on.tell(st)
end)
