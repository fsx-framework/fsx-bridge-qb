-- SPDX-License-Identifier: Apache-2.0
-- Runs inside a script on the server. A few events for a player's game mean
-- something here too, and only the sender proves that a server script sent
-- them: the bridge is told beside.

local NAMES = { ['hospital:client:Revive'] = true, ['hospital:client:HealInjuries'] = true, ['hospital:client:KillPlayer'] = true, ['prison:client:UnjailPerson'] = true, ['qb-clothing:client:openMenu'] = true }

return function(bridge)
    if __bridgeWatches then return end
    __bridgeWatches = true
    local send = TriggerClientEvent
    TriggerClientEvent = function(name, target, ...)
        if NAMES[name] then TriggerEvent(bridge .. ':sent', name, target) end
        return send(name, target, ...)
    end
end
