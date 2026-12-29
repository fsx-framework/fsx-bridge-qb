-- SPDX-License-Identifier: Apache-2.0
-- The accounts of jobs and gangs, as scripts ask qb-banking and
-- qb-management for them. The money is in the group's account of the core.

local TO_GROUP = 'the money of jobs and gangs'

--- The group with this account, or nil and a line for the console.
local function group(name)
    name = type(name) == 'string' and name:lower() or ''
    local def = Catalog.groups[name]
    if def and def.account ~= false then return name end
    Bridge.warn('account|' .. name, ('%s wants the account of "%s". It needs a group with account = true in fsx.toml.'):format(Bridge.caller(), Util.plain(name)))
    return nil
end

local function move(up)
    return function(name, amount, reason)
        local id, minor = group(name), Bridge.minor(amount)
        local call = up and FSX.money.payAny or FSX.money.chargeAny
        if not id or not minor or not call or not Bridge.canWait('the call that moves money') then return false end
        local receipt, err = Bridge.commit(nil, function(op) return call({ groupId = id, amount = minor, reason = Bridge.reason(reason) }, op) end)
        if not receipt then Bridge.explain(TO_GROUP, err) end
        return receipt ~= nil
    end
end

local function balance(name)
    local id = group(name)
    if not id or not FSX.money.balanceAny or not Bridge.canWait('the call that reads an account') then return 0 end
    local page, err = FSX.money.balanceAny({ groupId = id })
    if not page then
        Bridge.explain(TO_GROUP, err)
        return 0
    end
    return Bridge.major(tonumber(page.accounts[page.defaultAccount]) or 0)
end

local function account(name)
    local id = group(name)
    if not id then return nil end
    local kind = Catalog.groups[id].type == Config.GangType and 'gang' or 'job'
    return { account_name = id, account_balance = balance(id), account_type = kind }
end

--- An account that the core has already.
local function made(name) return group(name) ~= nil end

local add, remove = move(true), move(false)

Near.answer('qb-banking', {
    AddMoney = add, AddGangMoney = add, RemoveMoney = remove, RemoveGangMoney = remove,
    GetAccount = account, GetGangAccount = account, GetAccountBalance = balance,
    CreateJobAccount = made, CreateGangAccount = made,
    -- accounts of several players are the banking script's own
    CreatePlayerAccount = function() return false end,
    -- the core writes down every payment itself
    CreateBankStatement = function() return true end,
})
-- before qb-banking had them
Near.answer('qb-management', {
    AddMoney = add, AddGangMoney = add, RemoveMoney = remove, RemoveGangMoney = remove,
    GetAccount = balance, GetGangAccount = balance,
})
