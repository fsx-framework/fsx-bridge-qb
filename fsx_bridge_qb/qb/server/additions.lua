-- SPDX-License-Identifier: Apache-2.0
-- What scripts add to QBCore while the server runs, and what the core does
-- itself.

local F, P = QBCore.Functions, QBCore.Player

-- ------------------------------------------------------------ functions and values of a script

local function updated()
    TriggerEvent('QBCore:Server:UpdateObject')
    return true, 'success'
end

function F.SetMethod(name, handler)
    if type(name) ~= 'string' then return false, 'invalid_method_name' end
    if F[name] ~= nil then return false, 'method_exists' end
    F[name] = handler
    return updated()
end

function F.SetField(name, value)
    if type(name) ~= 'string' then return false, 'invalid_field_name' end
    if QBCore[name] ~= nil then return false, 'field_exists' end
    QBCore[name] = value
    return updated()
end

-- ------------------------------------------------------------ jobs, gangs and items

--- Scripts see the new entry at once, and players can get the job or gang
--- (qb/server/made.lua). The core knows it only from fsx.toml: `setup`
--- writes the lines.
local function add(list, word, entries)
    local names = {}
    for name, entry in pairs(entries) do
        if type(name) ~= 'string' or type(entry) ~= 'table' then return false, ('invalid_%s_name'):format(word), entry end
        if Shared[list][name] then return false, word .. '_exists', entry end
        names[#names + 1] = name
    end
    for name, entry in pairs(entries) do Owner.add(list, name, entry) end
    table.sort(names)
    Bridge.warn('added|' .. list .. '|' .. names[1], ('%s adds to QBCore.Shared.%s: %s. Type %s setup in the console for the lines that fsx.toml needs.'):format(
        Bridge.caller(), list, table.concat(names, ', '), Bridge.NAME))
    Tables.refresh()
    for _, st in ipairs(Players.all()) do TriggerClientEvent(Bridge.NAME .. ':added', st.source, { [list] = entries }) end
    Made.added(list, entries)
    return updated()
end

local WORDS = { Job = 'Jobs', Gang = 'Gangs', Item = 'Items' }
for word, list in pairs(WORDS) do
    F['Add' .. word] = function(name, entry)
        if type(name) ~= 'string' then return false, ('invalid_%s_name'):format(word:lower()) end
        return add(list, word:lower(), { [name] = entry })
    end
    F['Add' .. word .. 's'] = function(entries)
        if type(entries) ~= 'table' or next(entries) == nil then return false, ('invalid_%s_name'):format(word:lower()) end
        return add(list, word:lower(), entries)
    end
    for _, verb in ipairs({ 'Update', 'Remove' }) do
        F[verb .. word] = Bridge.refuse('QBCore.Functions.' .. verb .. word, 'change it in fsx.toml and restart the core')
    end
end

-- ------------------------------------------------------------ methods and values of a player

local function players(ids, fn)
    if type(ids) == 'table' then
        for _, id in ipairs(ids) do players(id, fn) end
    elseif ids == -1 then
        for _, st in ipairs(Players.all()) do fn(st) end
    else
        local st = Players.get(ids)
        if st then fn(st) end
    end
end

function F.AddPlayerMethod(ids, name, handler)
    players(ids, function(st) Act.AddMethod(st, name, handler) end)
end

function F.AddPlayerField(ids, name, value)
    players(ids, function(st) Act.AddField(st, name, value) end)
end

-- ------------------------------------------------------------ what the core does itself

for name, why in pairs({
    Login = 'players choose a character in the character screen', CreatePlayer = 'the core makes characters', CheckPlayerData = 'the core makes characters',
    DeleteCharacter = 'players delete a character in the character screen', ForceDeleteCharacter = 'use fsx-server characters delete',
}) do
    P[name] = Bridge.refuse('QBCore.Player.' .. name, why)
end

function F.IsWhitelisted() return true end

--- `{ exists, database }` with the name of the database of the scripts.
function F.GetDatabaseInfo()
    local name = Mirror.ready and Db.run('scalar', 'SELECT DATABASE()') or nil
    return { exists = name ~= nil, database = name or '' }
end

--- Whether the table `bans` has the player. Those of the core never get in.
function F.IsPlayerBanned(source)
    local row = Mirror.banned(F.GetIdentifier(source, 'license'))
    if not row then return false end
    return true, L('banned'):format(tostring(row.reason))
end
function F.IsLicenseInUse() return false end
function F.GetCoreVersion() return Config.CoreVersion end
function F.PrepForSQL(_, data, pattern) return tostring(data):match(pattern) ~= nil end

--- A script caught a player: they are removed, and banned by the core with
--- Config.ExploitBan.
function F.ExploitBan(source, origin)
    local src, script = Util.source(source), Bridge.caller()
    if not src then return end
    print(('[%s] %s reports player %d: %s'):format(Bridge.NAME, script, src, tostring(origin or 'exploit')))
    local st = Players.get(src)
    CreateThread(function()
        if Config.ExploitBan and st then
            local _, err = Bridge.commit(nil, function(id)
                return FSX.moderation.banAny({ characterId = st.characterId }, {
                    reason = 'exploit', durationMinutes = 0, evidence = ('%s: %s'):format(script, tostring(origin or 'exploit')):sub(1, 512),
                }, id)
            end)
            Bridge.explain('banning a player', err)
        end
        if GetPlayerName(src) then DropPlayer(tostring(src), L('kicked')) end
    end)
end

-- ------------------------------------------------------------ numbers and texts that scripts ask for

function F.CreateCitizenId() return ('%s%05d'):format(Shared.RandomStr(3):upper(), math.random(0, 99999)) end
function F.CreateAccountNumber() return ('US0%dFSX%04d%04d%02d'):format(math.random(1, 9), math.random(1111, 9999), math.random(1111, 9999), math.random(11, 99)) end
function F.CreatePhoneNumber() return ('%d%07d'):format(math.random(100, 999), math.random(0, 9999999)) end

P.CreateCitizenId = F.CreateCitizenId
function P.CreateFingerId()
    return Shared.RandomStr(2) .. Shared.RandomInt(3) .. Shared.RandomStr(1) .. Shared.RandomInt(2) .. Shared.RandomStr(3) .. Shared.RandomInt(4)
end
function P.CreateWalletId() return ('QB-%d'):format(math.random(11111111, 99999999)) end
function P.CreateSerialNumber() return math.random(11111111, 99999999) end

local BLOOD = { 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-' }

--- What each character has of its own from the first login on.
function Data.birthmarks(st)
    for key, make in pairs({ bloodtype = function() return BLOOD[math.random(#BLOOD)] end, fingerprint = P.CreateFingerId, walletid = P.CreateWalletId }) do
        if st.meta[key] == nil then Players.setMeta(st, key, make()) end
    end
    local phone = st.meta.phonedata
    if type(phone) ~= 'table' or not phone.SerialNumber then
        phone = Util.copy(phone) or {}
        phone.SerialNumber, phone.InstalledApps = P.CreateSerialNumber(), phone.InstalledApps or {}
        Players.setMeta(st, 'phonedata', phone)
    end
end

-- ------------------------------------------------------------ saving and leaving

function P.Save() return true end
function P.SaveOffline() return true end
function P.SaveInventory() return true end
function P.Logout(source)
    local st = Players.get(source)
    if st then Acts.logout(st) end
end

-- ------------------------------------------------------------ messages of the console

local function say(mark)
    return function(resource, text) print(('%s[%s] %s^7'):format(mark, tostring(resource), tostring(text))) end
end
QBCore.ShowError, QBCore.ShowSuccess = say('^1'), say('^2')

function QBCore.Debug(_, value)
    print(type(value) == 'table' and json.encode(value, { indent = true }) or tostring(value))
end
