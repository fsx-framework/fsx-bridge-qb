-- SPDX-License-Identifier: Apache-2.0
-- Money, jobs, gangs, duty and needs. Amounts are whole units. Functions
-- that change something wait for the core and return true or false.

Acts = {}

-- ------------------------------------------------------------ money

local PAYING, CHARGING = 'paying a player', 'charging a player'

--- The account in fsx.toml behind a script's money type, or nil.
function Acts.kind(moneyType)
    return type(moneyType) == 'string' and Config.Money[moneyType:lower()] or nil
end

-- where the money types of Config.OwnMoney are in the character's metadata
Acts.PURSE = 'money_more'
local MOST = 1e15

--- The name of a money type that the bridge keeps itself, or nil.
function Acts.own(moneyType)
    if type(moneyType) ~= 'string' or Acts.kind(moneyType) then return nil end
    moneyType = moneyType:lower()
    for _, name in ipairs(Config.OwnMoney or {}) do
        if name == moneyType then return name end
    end
    return nil
end

--- What is left of `now` after `change`, with 8 decimals, or nil when it
--- cannot be.
function Acts.sum(now, change)
    local value = tonumber(('%.8f'):format((tonumber(now) or 0) + change))
    if not value or value ~= value or value < 0 or value > MOST then return nil end
    return math.tointeger(value) or value
end

--- What the player has of a money type of Config.OwnMoney.
local function purse(st, name)
    return tonumber((st.meta[Acts.PURSE] or {})[name]) or 0
end

--- Give (or take, below 0) money that the bridge keeps. `set`: the script
--- asked for this amount.
local function turn(st, name, change, reason, set)
    if change ~= change or not Players.isCurrent(st) then return false end
    if change == 0 then return true end
    local value = Acts.sum(purse(st, name), change)
    if not value then return false end
    local all = Util.copy(st.meta[Acts.PURSE] or {})
    all[name] = value
    Players.moved(st, { name, change, type(reason) == 'string' and reason or nil, own = true, set = set })
    Players.setMeta(st, Acts.PURSE, all)
    return true
end

--- Minor units that the player can spend, or nil without the account.
--- What is being charged at this moment is gone already.
local function units(st, kind)
    local accounts, amount = Players.field(st, 'accounts'), nil
    if accounts then amount = accounts[kind] elseif kind == 'bank' then amount = Players.field(st, 'balance') end
    amount = tonumber(amount)
    return amount and math.max(math.min(amount, 0), amount - Players.heldMoney(st, kind)) or nil
end

--- What the player has of the account, or nil when there is none.
function Acts.balance(st, kind)
    local amount = units(st, kind)
    return amount and Bridge.major(amount)
end

--- What the player has of a script's money type, or nil.
function Acts.amount(st, moneyType)
    local own = Acts.own(moneyType)
    if own then return purse(st, own) end
    local kind = Acts.kind(moneyType)
    return kind and Acts.balance(st, kind)
end

--- The money types of the scripts with their amounts.
function Acts.money(st)
    local out = {}
    for _, moneyType in ipairs(Config.OwnMoney or {}) do out[moneyType] = purse(st, moneyType) end
    for moneyType, kind in pairs(Config.Money) do out[moneyType] = Acts.balance(st, kind) or 0 end
    return out
end

--- `set`: the script asked for this amount, not for a change.
local function move(st, moneyType, amount, reason, call, api, set)
    local kind = Acts.kind(moneyType)
    amount = tonumber(amount)
    if not kind and type(moneyType) == 'string' then
        Bridge.warn('kind|' .. moneyType, ('%s uses the money "%s", which is neither in Config.Money nor in Config.OwnMoney (docs/configuration.md).'):format(Bridge.caller(), moneyType))
    end
    if not kind or not amount or amount < 0 or not Players.isCurrent(st) then return false end
    if amount == 0 then return true end
    local minor = Bridge.minor(amount)
    if not minor or not Bridge.canWait('the call that moves money') then return false end
    local done, charge = nil, call == FSX.money.charge
    if charge then
        local now = units(st, kind)
        if now and now < tonumber(minor) then return false end
        done = Players.holdMoney(st, kind, tonumber(minor))
    end
    local ended = Players.asked(st, kind, (charge and -1 or 1) * tonumber(minor), reason, set)
    local ok, receipt, err = pcall(Bridge.commit, st.actor, function(id)
        return call(st.actor, { kind = kind, amount = minor, reason = Bridge.reason(reason) }, id)
    end)
    ended(ok and receipt ~= nil)
    if done then done() end
    if not ok then error(receipt, 0) end
    Players.touch(st, { 'accounts' })
    if not receipt then
        Bridge.explain(api, err)
        return false
    end
    return true
end

function Acts.addMoney(st, moneyType, amount, reason)
    local own = Acts.own(moneyType)
    if own then
        amount = tonumber(amount)
        return amount ~= nil and amount >= 0 and turn(st, own, amount, reason)
    end
    return move(st, moneyType, amount, reason, FSX.money.pay, PAYING)
end

--- Take money. False when the player has too little.
function Acts.removeMoney(st, moneyType, amount, reason)
    local own = Acts.own(moneyType)
    if own then
        amount = tonumber(amount)
        return amount ~= nil and amount >= 0 and turn(st, own, -amount, reason)
    end
    return move(st, moneyType, amount, reason, FSX.money.charge, CHARGING)
end

--- Pay or charge the difference to `amount`.
function Acts.setMoney(st, moneyType, amount, reason)
    amount = tonumber(amount)
    local own = Acts.own(moneyType)
    if own then return amount ~= nil and amount >= 0 and turn(st, own, amount - purse(st, own), reason, amount) end
    local kind = Acts.kind(moneyType)
    if not kind or not amount or amount < 0 or not Bridge.canWait('the call that sets money') then return false end
    Players.touch(st, { 'accounts' })
    local now = Acts.balance(st, kind)
    if not now then return false end
    if amount > now then return move(st, moneyType, amount - now, reason, FSX.money.pay, PAYING, amount) end
    return move(st, moneyType, now - amount, reason, FSX.money.charge, CHARGING, amount)
end

-- ------------------------------------------------------------ jobs and gangs

--- `{ [group] = grade }` of all jobs and gangs of the player.
function Acts.groups(st)
    local out = {}
    for _, m in ipairs(Players.field(st, 'groups') or {}) do out[m.groupId] = m.grade end
    return out
end

--- The main group of a type with its grade, or nil.
function Acts.primary(st, kind)
    if kind == Config.JobType then
        local job = Players.field(st, 'job')
        if job and job.groupId then return job.groupId, job.grade end
        return nil
    end
    local held, primaries = Acts.groups(st), Players.field(st, 'primaries')
    local main = primaries and primaries[kind]
    if main and held[main] then return main, held[main] end
    for id, grade in pairs(held) do
        local def = Catalog.groups[id]
        if def and def.type == kind and (not main or id < main) then main = id end
    end
    if main and held[main] then return main, held[main] end
    return nil
end

--- Whether the player is in one of the groups: a name, a list, or a table
--- of name = lowest grade. `held` is `{ [group] = grade }`.
function Acts.inGroup(held, filter)
    if type(filter) == 'string' then return held[filter] ~= nil end
    for k, v in pairs(type(filter) == 'table' and filter or {}) do
        if type(k) == 'number' then
            if held[v] ~= nil then return true end
        elseif held[k] and held[k] >= (Util.int(v) or 0) then
            return true
        end
    end
    return false
end

--- Whether scripts may change jobs. The one that may not is told once.
function Acts.allowed(api)
    if Config.AllowSetJob then return true end
    local script = Bridge.caller()
    Bridge.warn(script .. '|setjob', ('%s wants to change a job or gang (%s). To let scripts do that: setr fsx:%s:AllowSetJob "true".'):format(script, api, Bridge.NAME))
    return false
end

local GROUPS = { 'groups', 'job', 'primaries' }

local function staffCall(st, api, call, input)
    input.targetId, input.reason = st.characterId, 'script'
    local receipt, err = Bridge.commit(nil, function(id) return call(input, id) end)
    Players.touch(st, GROUPS)
    if not receipt then Bridge.explain(api, err) end
    return receipt ~= nil
end

--- Put the player in a group at a grade.
function Acts.join(st, groupId, grade)
    if not Acts.allowed('joining') or not Bridge.canWait('the call that changes a job') or not Players.isCurrent(st) then return false end
    grade = Util.int(grade) or 0
    local def, g = Catalog.grade(groupId, grade)
    if not def or not g then return false end
    local held = Acts.groups(st)[groupId]
    if held == grade then return true end
    return staffCall(st, 'changing a job', FSX.groups.assignAny, { groupId = groupId, grade = grade, expectedGrade = held or 'absent' })
end

function Acts.leave(st, groupId)
    if not Acts.allowed('leaving') or not Bridge.canWait('the call that changes a job') then return false end
    local held = Acts.groups(st)[groupId]
    if not held then return true end
    return staffCall(st, 'changing a job', FSX.groups.removeAny, { groupId = groupId, expectedGrade = held })
end

--- Make a group the player has their main one.
function Acts.setMain(st, groupId)
    if not Acts.allowed('choosing') or not Bridge.canWait('the call that changes a job') then return false end
    if Acts.groups(st)[groupId] == nil then return false end
    return staffCall(st, 'changing a job', FSX.groups.setPrimaryAny, { groupId = groupId })
end

--- Make `groupId` at `grade` the main group of its type. `nil` leaves the
--- current one. With Config.OneJob the one before it is left.
function Acts.setPrimary(st, kind, groupId, grade)
    local before = Acts.primary(st, kind)
    if not groupId then return before == nil or Acts.leave(st, before) end
    local def = Catalog.groups[groupId]
    if not def or def.type ~= kind then return false end
    if not Acts.join(st, groupId, grade) then return false end
    if before == groupId then return true end
    if not Acts.setMain(st, groupId) then return false end
    if before and Config.OneJob then Acts.leave(st, before) end
    return true
end

--- Go on or off duty. Does not wait.
function Acts.setDuty(st, on)
    local done = Players.expect(st, 'duty', on == true, 'job')
    local function try(n)
        local rev = Players.isCurrent(st) and FSX.player(st.actor, 'revision')
        if not rev then return done() end
        FSX.groups.setDuty(st.actor, on == true, rev, function(_, err)
            if err and err.code == 'STALE_VIEW' and n < 3 then return try(n + 1) end
            Bridge.explain('duty', err)
            done()
            if not err then Players.touch(st, { 'job' }) end
        end)
    end
    try(1)
end

-- ------------------------------------------------------------ needs and states

--- The points of a need now, or nil.
function Acts.status(st, statusId)
    local wanted = Players.expected(st, 'status.' .. statusId)
    if wanted then return wanted end
    local all = Players.field(st, 'status')
    local entry = all and all[statusId]
    if type(entry) ~= 'table' then return nil end
    local value = tonumber(entry.value) or 0
    if entry.active then
        local now = os.time() * 1000
        value = value - (tonumber(entry.decayPerHour) or 0) * math.max(0, now - (tonumber(entry.asOf) or now)) / 3600000
    end
    return Util.round(math.max(0, math.min(tonumber(entry.max) or value, value)) / 1000, 2)
end

--- Move a need by `points`. Does not wait.
function Acts.addStatus(st, statusId, points)
    local delta = math.floor((tonumber(points) or 0) * 1000 + 0.5)
    if delta == 0 or not Players.isCurrent(st) then return end
    local id, now = FSX.operation.new(st.actor), Acts.status(st, statusId)
    if not id or not now then return end
    local most = (tonumber(((Players.field(st, 'status') or {})[statusId] or {}).max) or 100000) / 1000
    local done = Players.expect(st, 'status.' .. statusId, math.max(0, math.min(most, now + delta / 1000)), 'status')
    FSX.status.adjust(st.actor, { statusId = statusId, delta = delta, reason = 'script' }, id, function(_, err)
        Bridge.explain('needs', err)
        done()
        Players.touch(st, { 'status' })
    end)
end

function Acts.setStatus(st, statusId, points)
    local now = Acts.status(st, statusId)
    points = tonumber(points)
    if not now or not points then return false end
    Acts.addStatus(st, statusId, points - now)
    return true
end

--- Set `dead` or `lastStand`. Does not wait.
function Acts.setState(st, flag, on)
    local id = Players.isCurrent(st) and FSX.operation.new(st.actor)
    if not id then return end
    local done = Players.expect(st, 'state.' .. flag, on == true, 'session')
    FSX.session.setState(st.actor, { [flag] = on == true }, id, function(_, err)
        Bridge.explain('session', err)
        done()
        Players.touch(st, { 'session' })
    end)
end

--- Back to the character screen. Does not wait.
function Acts.logout(st)
    CreateThread(function()
        Players.saveNow(st)
        if not Players.isCurrent(st) then return end
        local _, err = FSX.character.logout(st.actor)
        if err then Bridge.explain('logout', err) end
    end)
end
