-- SPDX-License-Identifier: Apache-2.0
-- Calls that wait for the core, and why it refused.

Bridge.players = {}   -- server ID -> the player's state (players.lua)
Bridge.callbacks = {} -- name -> { fn, resource }
Bridge.usable = {}    -- item -> { fn, resource, dispose }
Bridge.commands = {}  -- name -> { dispose, resource }
Bridge.missing = { grant = {}, use = {}, unique = {}, licence = {} } -- what fsx.toml lacks (admin.lua)

--- Say once why the core refused, where the owner can fix it.
function Bridge.explain(api, err, item)
    local code = type(err) == 'table' and err.code
    if code == 'FORBIDDEN' and item then
        Bridge.missing.grant[item] = true
        Bridge.warn('grant|' .. item, ('scripts may not give "%s" yet. Type %s setup in the console for the lines to add.'):format(item, Bridge.NAME))
    elseif code == 'FORBIDDEN' then
        Bridge.warn('forbidden|' .. api, ('%s is not allowed yet: approve the access of %s (docs/installation.md).'):format(api, Bridge.NAME))
    elseif code == 'BUDGET_EXCEEDED' and item then
        Bridge.warn('budget|' .. item, ('%s: the hourly limit of %s is used up for "%s" (docs/configuration.md).'):format(api, Bridge.NAME, item))
    elseif code == 'BUDGET_EXCEEDED' then
        Bridge.warn('budget|' .. api, ('%s: a limit in fsx.toml is used up: clearing_floor or the budgets of %s (docs/configuration.md).'):format(api, Bridge.NAME))
    end
end

--- Whether the caller can wait. If not, it is told once.
function Bridge.canWait(api)
    if coroutine.isyieldable() then
        Bridge.remember()
        return true
    end
    local script = Bridge.caller()
    Bridge.warn(script .. '|thread|' .. api, ('%s calls %s where it cannot wait. Call it in an event, a command or CreateThread.'):format(script, api))
    return false
end

local PATIENCE, PAUSE = 15000, 100 -- ms

--- `call(operationId)`, again while the core has no room for it: a script
--- may change more at once than its limits allow. The core has done nothing
--- then, so the same call is right a moment later.
local function patient(call, id)
    local last = GetGameTimer() + PATIENCE
    while true do
        local receipt, err = call(id)
        if receipt or not err or err.code ~= 'OVERLOADED' or GetGameTimer() >= last then return receipt, err end
        local script = Bridge.caller()
        Bridge.warn('rate|' .. script, ('%s changes more at once than the core allows, so it has to wait. Raise the rates in fsx.toml (docs/configuration.md#many-changes-at-once).'):format(script))
        Wait(math.max(50, math.min(tonumber(err.retryAfterMs) or PAUSE, 1000)))
    end
end

--- Run `call(operationId)` for `actor` (nil: for this resource) and wait
--- for the result. A lost answer is settled with the same ID. Returns the
--- receipt, or nil and an error with the reason in `code`.
function Bridge.commit(actor, call)
    local id, err = FSX.operation.new(actor)
    if not id then return nil, err end
    local receipt
    receipt, err = patient(call, id)
    if not receipt and err and err.code == 'OUTCOME_UNKNOWN' then
        receipt, err = FSX.operation.resolve(actor, id)
    end
    if not receipt then return nil, err end
    if receipt.status ~= 'committed' then
        return nil, { code = receipt.reason or 'CANCELLED', message = receipt.status }
    end
    return receipt
end

-- ------------------------------------------------------------ units

--- An amount in whole units as minor units, or nil unless it is above 0.
function Bridge.minor(amount)
    amount = tonumber(amount)
    if not amount or amount ~= amount or amount <= 0 or amount > 1e12 then return nil end
    local units = math.floor(amount * Config.MinorUnits + 0.5)
    return units > 0 and ('%d'):format(units) or nil
end

--- Any text as a reason for the core: a-z 0-9 . _ - and at most 48.
function Bridge.reason(text)
    if type(text) ~= 'string' then return Config.Reason end
    local r = text:lower():gsub('%s+', '-'):gsub('[^a-z0-9._%-]', ''):gsub('%-+', '-'):gsub('^%-', ''):sub(1, 48):gsub('%-$', '')
    return r ~= '' and r or Config.Reason
end

-- FXServer stops the bridge when somebody starts the other resource
CreateThread(function()
    local names = Bridge.folders()
    if #names == 0 then return end
    Bridge.warn('folders', ('%s answers for %s, and a folder of that name is on this server. Starting it stops the bridge. Take it out of resources, or see docs/installation.md to use it.'):format(Bridge.NAME, table.concat(names, ', ')))
end)
