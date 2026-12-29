-- SPDX-License-Identifier: Apache-2.0
-- Commands of scripts. They are registered here and not through
-- FSX.command, which has stricter rules for names than scripts follow.

local LONGEST = 32
local registered = {} -- names that FXServer knows as ours: they cannot be taken back

local function reply(source, text)
    if source == 0 then return print(text) end
    local st = Players.get(source)
    if st then FSX.notify(st.actor, tostring(text)) end
end

--- Whether the player (0: the console) has the right: an ACE, a function
--- that answers, or nil for everyone. `command` stands for all commands.
local function allowed(source, right)
    if source == 0 or right == nil then return true end
    if IsPlayerAceAllowed(tostring(source), 'command') then return true end
    if type(right) == 'function' then return right(source) == true end
    return IsPlayerAceAllowed(tostring(source), right)
end

-- ------------------------------------------------------------ what the chat suggests

local function suggestion(name, entry)
    return { name = '/' .. name, help = entry.help, params = entry.params }
end

local fresh -- names added since the last time players were told

--- Tell the player's chat every command that they may use, or those in
--- `only`.
function Registry.suggest(st, only)
    local list = {}
    for name in pairs(only or Bridge.commands) do
        local entry = Bridge.commands[name]
        if entry and allowed(st.source, entry.right) then list[#list + 1] = suggestion(name, entry) end
    end
    if #list > 0 then TriggerClientEvent('chat:addSuggestions', st.source, list) end
end

local function announce(name)
    if fresh then
        fresh[name] = true
        return
    end
    fresh = { [name] = true }
    SetTimeout(500, function()
        local names = fresh
        fresh = nil
        for _, st in ipairs(Players.all()) do Registry.suggest(st, names) end
    end)
end

-- ------------------------------------------------------------ adding and running

local function run(name, source, words, raw)
    local entry = Bridge.commands[name]
    if not entry then return end
    source = Util.source(source) or 0
    if source ~= 0 and not Players.get(source) then return end
    if not allowed(source, entry.right) then return reply(source, L('no_access')) end
    entry.run(source, words, raw, function(text) reply(source, text) end)
end

--- The other resource that has a command of this name, or nil.
local function taken(name)
    for _, c in ipairs(GetRegisteredCommands and GetRegisteredCommands() or {}) do
        if c.name == name and c.resource ~= Bridge.NAME then return c.resource end
    end
    return nil
end
Registry.commandOf = taken

--- Add `/name`. `right` is the ACE it needs, a function that answers for a
--- player, or nil for everyone. `usage` is a line, or { help, params }.
--- `run` gets the player, the words, the whole line and a function to answer.
function Registry.command(name, right, usage, fn)
    if type(name) ~= 'string' or not Util.isFunction(fn) then return false end
    name = name:lower()
    local script = Bridge.caller()
    if name == '' or #name > LONGEST or name:find('%s') then
        Bridge.warn('command|' .. name, ('/%s of %s was not added: a command is one word of at most %d letters.'):format(name, script, LONGEST))
        return false
    end
    local other = not registered[name] and taken(name)
    if other then Bridge.warn('command|' .. name, ('/%s is a command of %s and of %s: both answer.'):format(name, other, script)) end
    local o = type(usage) == 'table' and usage or { help = usage }
    local entry = { resource = script, right = right, run = fn, help = tostring(o.help or ''), params = o.params or {} }
    entry.dispose = function()
        for _, st in ipairs(Players.all()) do TriggerClientEvent('chat:removeSuggestion', st.source, '/' .. name) end
    end
    Bridge.commands[name] = entry
    if not registered[name] then
        registered[name] = true
        RegisterCommand(name, function(source, words, raw) run(name, source, words, raw) end, false)
    end
    announce(name)
    return true
end
