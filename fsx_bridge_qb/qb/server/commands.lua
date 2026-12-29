-- SPDX-License-Identifier: Apache-2.0
-- The commands of qb-core. Each is left out when another resource has one
-- of the same name.

local F = QBCore.Functions

local NEAR = 20.0      -- metres: who reads /ooc and /me
local AROUND = 5.0     -- metres: vehicles that /dv removes
local LONGEST = 256    -- letters in a message

local function own(name, arguments, right, fn, required)
    if Registry.commandOf(name) then return end
    QBCore.Commands.Add(name, L('command_' .. name), arguments, required == true, fn, right)
end

local function tell(source, note, kind)
    if Util.source(source) then return F.Notify(source, L(note), kind) end
    print(L(note))
end

--- For a player only, not for the console.
local function played(fn)
    return function(source, words)
        if Players.get(source) then return fn(source, words) end
    end
end

-- ------------------------------------------------------------ of a player with the ID in the first word

--- `change(player object, words)` answers whether it worked.
local function staff(name, arguments, change, right)
    own(name, arguments, right or 'admin', function(source, words)
        local player = F.GetPlayer(tonumber(words[1]))
        if not player then return tell(source, 'not_here', 'error') end
        local done = change(player, words)
        tell(source, done and 'staff_done' or 'staff_refused', done and 'success' or 'error')
    end, true)
end

local function setGroup(what)
    return function(player, words) return player.Functions[what](words[2], tonumber(words[3])) end
end
local function setMoney(what)
    return function(player, words) return player.Functions[what](words[2], tonumber(words[3]), 'staff') end
end
local function setRight(what, wanted)
    return function(player, words)
        local id, right = player.PlayerData.source, tostring(words[2]):lower()
        F[what](id, right)
        return Config.Permissions[right] ~= nil and F.HasPermission(id, right) == wanted
    end
end

-- ------------------------------------------------------------ places

--- A number out of a word such as `12.5,`.
local function number(word) return word and tonumber((word:gsub(',', ''))) end

--- Where `/tp` goes: x, y, z and perhaps a heading, or nil.
local function wanted(words)
    if words[2] then return number(words[1]), number(words[2]), number(words[3]), number(words[4]) end
    if not words[1] then return nil end
    local id = tonumber(words[1])
    if not id then return Util.point(Shared.Locations[words[1]]) end
    local ped = Players.get(id) and GetPlayerPed(id) or 0
    if ped == 0 then return nil end
    local at = GetEntityCoords(ped)
    return at.x, at.y, at.z
end

local function go(source, words)
    local x, y, z, h = wanted(words)
    if not x or not y or not z then return tell(source, 'no_place', 'error') end
    TriggerClientEvent('QBCore:Command:TeleportToCoords', source, x + 0.0, y + 0.0, z + 0.0, h and h + 0.0 or false)
end

-- ------------------------------------------------------------ vehicles, peds and objects

local function removeVehicle(source)
    local ped = GetPlayerPed(source)
    local mine = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
    if mine ~= 0 then return DeleteEntity(mine) end
    local here, bucket = GetEntityCoords(ped), GetPlayerRoutingBucket(source)
    for _, vehicle in ipairs(GetAllVehicles()) do
        if GetEntityRoutingBucket(vehicle) == bucket and #(GetEntityCoords(vehicle) - here) <= AROUND then DeleteEntity(vehicle) end
    end
end

local function removeAll(list)
    return function()
        for _, entity in ipairs(list()) do
            if DoesEntityExist(entity) and not (GetEntityType(entity) == 1 and IsPedAPlayer(entity)) then DeleteEntity(entity) end
        end
    end
end

-- ------------------------------------------------------------ messages

--- The players near `source`, itself among them, and the others.
local function around(source)
    local here, bucket, near, far = GetEntityCoords(GetPlayerPed(source)), GetPlayerRoutingBucket(source), {}, {}
    for _, st in ipairs(Players.all()) do
        local close = st.source == source or GetPlayerRoutingBucket(st.source) == bucket and #(GetEntityCoords(GetPlayerPed(st.source)) - here) < NEAR
        local list = close and near or far
        list[#list + 1] = st.source
    end
    return near, far
end

local function message(words)
    local text = Util.trim(Util.cut(Util.plain(table.concat(words, ' ')), LONGEST))
    return text ~= '' and text or nil
end

local function ooc(source, words)
    local text = message(words)
    if not text then return tell(source, 'no_text', 'error') end
    local name = GetPlayerName(source)
    local function say(to, title)
        TriggerClientEvent('chat:addMessage', to, { color = QBCore.Config.Commands.OOCColor, multiline = true, args = { title .. ' | ' .. name, text } })
    end
    local near, far = around(source)
    for _, to in ipairs(near) do say(to, 'OOC') end
    for _, to in ipairs(far) do
        if F.IsOptin(to) then say(to, 'Proximity OOC') end
    end
    TriggerEvent('qb-log:server:CreateLog', 'ooc', 'OOC', 'white', ('**%s** (CitizenID: %s | ID: %d) **Message:** %s'):format(name, Players.idFor(Players.get(source)), source, text), false)
end

local function me(source, words)
    local text = message(words)
    if not text then return tell(source, 'no_text', 'error') end
    for _, to in ipairs((around(source))) do TriggerClientEvent('QBCore:Command:ShowMe3D', to, source, text) end
end

-- ------------------------------------------------------------

CreateThread(function()
    Wait(1000) -- other resources first
    own('car', { { name = 'model' } }, 'admin', played(function(source, words) TriggerClientEvent('QBCore:Command:SpawnVehicle', source, words[1]) end), true)
    own('dv', {}, 'admin', played(removeVehicle))
    own('dvall', {}, 'admin', removeAll(GetAllVehicles))
    own('dvp', {}, 'admin', removeAll(GetAllPeds))
    own('dvo', {}, 'admin', removeAll(GetAllObjects))
    own('tp', { { name = 'id/place/x' }, { name = 'y' }, { name = 'z' } }, 'admin', played(go))
    own('tpm', {}, 'admin', played(function(source) TriggerClientEvent('QBCore:Command:GoToMarker', source) end))
    own('ooc', { { name = 'message' } }, 'user', played(ooc))
    own('me', { { name = 'message' } }, 'user', played(me))
    for _, kind in ipairs({ 'job', 'gang' }) do
        own(kind, {}, 'user', played(function(source)
            local g = Data.part(Players.get(source), kind)
            F.Notify(source, ('%s: %s'):format(g.label, g.grade.name))
        end))
    end
    staff('setjob', { { name = 'id' }, { name = 'job' }, { name = 'grade' } }, setGroup('SetJob'))
    staff('setgang', { { name = 'id' }, { name = 'gang' }, { name = 'grade' } }, setGroup('SetGang'))
    local money = { { name = 'id' }, { name = 'type' }, { name = 'amount' } }
    staff('givemoney', money, setMoney('AddMoney'))
    staff('setmoney', money, setMoney('SetMoney'))
    local right = { { name = 'id' }, { name = 'permission' } }
    staff('addpermission', right, setRight('AddPermission', true), 'god')
    staff('removepermission', right, setRight('RemovePermission', false), 'god')
end)
