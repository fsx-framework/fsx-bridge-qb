-- SPDX-License-Identifier: Apache-2.0
-- Which bag a script has in hand. On QB nothing can change a bag between a
-- script's look at it and its SetInventory. Here that call waits for the
-- core, and meanwhile the player moves an item or another script gives one:
-- that must not be undone, only what the script itself changed counts.

Given = {}

-- A script that waited longer than MS had its copy on purpose, such as one
-- that gives a bag back: then the bag is to be what it says, as on QB.
local MS, KEEP, OLD = 500, 6, 2000

--- The bag as it is now, by its mark.
local function remember(st)
    local mark, now, list = Players.bagMark(st), GetGameTimer(), st.given or {}
    st.given = list
    if not list[1] or list[1].mark ~= mark then
        table.insert(list, 1, { mark = mark, stacks = st.stacks, amounts = Players.amounts(st) })
        for i = #list, 2, -1 do
            if i > KEEP or now - list[i].at > OLD then list[i] = nil end
        end
    end
    list[1].at = now
    return list[1]
end
Given.now = remember

local function reader(st, script)
    st.readers = st.readers or {}
    st.readers[script] = st.readers[script] or {}
    return st.readers[script]
end

--- The script that calls gets the bag. Returns its mark and the time.
function Given.give(st)
    local bag, mine = remember(st), reader(st, Bridge.caller())
    mine.mark, mine.at = bag.mark, bag.at
    return bag.mark, bag.at
end

--- The bag that the copy of the calling script was made from, or nil when
--- the copy is old. `mark` and `at` are those of Given.give; without them
--- it is what the script read last, and `mark` false is no copy at all.
function Given.find(st, mark, at)
    local mine = reader(st, Bridge.caller())
    if mark == false then return nil end
    if type(mark) ~= 'string' or type(at) ~= 'number' then mark, at = mine.mark, mine.at end
    if not mark or GetGameTimer() - math.max(at, mine.own or 0) > MS then return nil end
    -- it changed the bag itself after that look
    if mine.own and mine.own >= at then return remember(st) end
    for _, bag in ipairs(st.given or {}) do
        if bag.mark == mark then return bag end
    end
    return nil
end

--- The items of a bag: slot -> { id, name, amount, info }.
function Given.rows(bag)
    local out = {}
    for slot, amount in pairs(bag.amounts) do
        local stack = bag.stacks[slot]
        if amount > 0 then
            out[slot] = { id = stack.itemId, name = Items.name(stack.itemId), amount = amount, info = Items.info(stack.metadata, stack.itemId) }
        end
    end
    return out
end

--- Where the item from `slot` of that bag is now: a unique one goes by its
--- number and may be gone (nil), of others there are more.
function Given.slot(st, bag, slot)
    local instance = bag.stacks[slot] and bag.stacks[slot].instanceId
    if not instance then return slot end
    return Items.slotOf(st, instance)
end

for _, name in ipairs({ 'add', 'remove', 'set', 'setInfo', 'clear' }) do
    local fn = Items[name]
    Items[name] = function(st, ...)
        local mine = reader(st, Bridge.caller())
        local ok, why = fn(st, ...)
        mine.own = GetGameTimer()
        return ok, why
    end
end
