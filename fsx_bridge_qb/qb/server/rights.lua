-- SPDX-License-Identifier: Apache-2.0
-- Rights and commands of QB scripts. Rights come from server.cfg. Scripts
-- may give them only when server.cfg lets the bridge use add_principal.

local F = QBCore.Functions

-- ------------------------------------------------------------ rights

--- `admin` is any of the ACEs fsx_bridge_qb.admin, qbcore.admin and admin.
local function has(source, right)
    if right == 'user' or source == '0' then return true end
    right = tostring(right)
    local own = Config.Permissions[right]
    return own and IsPlayerAceAllowed(source, own) or IsPlayerAceAllowed(source, 'qbcore.' .. right) or IsPlayerAceAllowed(source, right)
end

function F.HasPermission(source, permission)
    source = tostring(source)
    for _, p in pairs(type(permission) == 'table' and permission or { permission }) do
        if has(source, p) then return true end
    end
    return false
end

function F.GetPermission(source)
    local out = {}
    for p in pairs(Config.Permissions) do
        if F.HasPermission(source, p) then out[p] = true end
    end
    return out
end

local given = {} -- server ID -> right -> true, what scripts gave

--- Put the player into `qbcore.<right>`, or take them out, until they leave.
local function principal(command, source, right)
    local src = Util.source(source)
    if not src or not Config.Permissions[right] then return false end
    if not IsPrincipalAceAllowed('resource.' .. Bridge.NAME, 'command.' .. command) then
        return Bridge.refuse('QBCore.Functions.AddPermission', ('server.cfg does not let %s use %s (docs/configuration.md)'):format(Bridge.NAME, command))()
    end
    ExecuteCommand(('%s player.%d qbcore.%s'):format(command, src, right))
    given[src] = given[src] or {}
    given[src][right] = command == 'add_principal' or nil
    TriggerClientEvent('QBCore:Client:OnPermissionUpdate', src, F.GetPermission(src))
    QBCore.Commands.Refresh(src)
    return true
end

function F.AddPermission(source, permission)
    if F.HasPermission(source, permission) then return end
    return principal('add_principal', source, permission)
end

function F.RemovePermission(source, permission)
    if permission then return principal('remove_principal', source, permission) end
    for right in pairs(Config.Permissions) do
        if F.HasPermission(source, right) then principal('remove_principal', source, right) end
    end
end

AddEventHandler('playerDropped', function()
    local src = Util.source(source) or 0
    for right in pairs(given[src] or {}) do ExecuteCommand(('remove_principal player.%d qbcore.%s'):format(src, right)) end
    given[src] = nil
end)

local out = {} -- staff who do not want reports

--- Whether a member of staff wants reports: yes, until they say no.
function F.IsOptin(source)
    return not out[Util.source(source) or 0] and F.HasPermission(source, 'admin')
end

function F.ToggleOptin(source)
    local src = Util.source(source)
    if not src or not F.HasPermission(src, 'admin') then return end
    out[src] = not out[src] or nil
end

--- PlayerData.optin.
function Data.optin(st) return not out[st.source] end

AddEventHandler('playerDropped', function() out[Util.source(source) or 0] = nil end)

-- ------------------------------------------------------------ commands

--- The words of a command: `{ name =, help = }`, `{ 'id', 'help' }` or a
--- name.
local function params(wanted)
    local list = {}
    for i, a in ipairs(wanted) do
        if type(a) ~= 'table' then a = { a } end
        list[i] = { name = tostring(a.name or a[1] or ''), help = tostring(a.help or a[2] or '') }
    end
    return list
end

function QBCore.Commands.Add(name, help, arguments, required, callback, permission, ...)
    if type(name) ~= 'string' or not Util.isFunction(callback) then return end
    local wanted = type(arguments) == 'table' and arguments or {}
    local rights = type(permission) == 'table' and permission or { permission or 'user', ... }
    local open = #rights == 0
    for i, p in ipairs(rights) do
        rights[i] = type(p) == 'string' and p:lower() or p
        open = open or rights[i] == 'user'
    end
    local usage, words = '/' .. name:lower(), params(wanted)
    for _, a in ipairs(words) do usage = usage .. ' <' .. a.name .. '>' end
    local right = not open and function(source) return F.HasPermission(source, rights) end or nil
    local script = Bridge.caller()
    local function execute(source, words, raw)
        TriggerEvent('QBCore:Server:PreCommandExecution', source, name, words, raw)
        if WasEventCanceled() then return end
        callback(source, words, raw)
    end
    local added = Registry.command(name, right, { help = help, params = words }, function(source, words, raw, reply)
        if required and #words < #wanted then return reply(usage) end
        Line.run(script, source, execute, source, words, raw)
    end)
    if not added then return end
    QBCore.Commands.List[name:lower()] = {
        name = name:lower(), permission = #rights > 1 and rights or rights[1], help = help, arguments = wanted, argsrequired = required, callback = callback,
    }
end

function QBCore.Commands.Refresh(source)
    local st = Players.get(source)
    if st then Registry.suggest(st) end
end

RegisterNetEvent('QBCore:CallCommand', function(name, args)
    local src = source
    if type(name) ~= 'string' or #name > 32 or not Bridge.commands[name:lower()] or name:find('[%s;"]') or not Near.again(src, 'command', 100) then return end
    local line = { name }
    for i = 1, type(args) == 'table' and 32 or 0 do
        local a = args[i]
        if type(a) == 'string' or type(a) == 'number' then line[#line + 1] = tostring(a):sub(1, 128):gsub('[\r\n;]', ' ') end
    end
    TriggerClientEvent(Bridge.NAME .. ':run', src, table.concat(line, ' '))
end)
