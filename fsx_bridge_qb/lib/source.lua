-- SPDX-License-Identifier: Apache-2.0
-- Runs inside a script on the server. In QB most functions answer at once,
-- so scripts read `source` after them. Here they wait for the core, and
-- FXServer forgets `source` meanwhile: it is put back for the rest of that
-- handler, and gone again before anything else could take it for its own.

return function()
    if Citizen.KeepsSource then return end
    Citizen.KeepsSource = true
    local await, clearing = Citizen.Await, false
    local function clear()
        clearing, source = false, nil
    end
    function Citizen.Await(promise)
        local mine = source
        if not mine or mine == '' then return await(promise) end
        local value = await(promise)
        source = mine
        if not clearing then
            clearing = true
            SetTimeout(0, clear)
        end
        return value
    end
end
