-- SPDX-License-Identifier: Apache-2.0
-- `<bridge> setup` in the server console: writes what fsx.toml needs into
-- setup/generated.toml of this resource. `<bridge> status` shows what
-- scripts registered.

local function sorted(set)
    local out = {}
    for key in pairs(set) do out[#out + 1] = key end
    table.sort(out)
    return out
end

local function quoted(list)
    local out = {}
    for i, v in ipairs(list) do out[i] = '"' .. v .. '"' end
    return table.concat(out, ', ')
end

--- What the manifest lists under `key`. FXServer drops the last `s` of the
--- name of a list.
local function manifest(key)
    local out = {}
    if GetNumResourceMetadata(Bridge.NAME, key) == 0 then key = key:gsub('s$', '') end
    for i = 0, GetNumResourceMetadata(Bridge.NAME, key) - 1 do out[#out + 1] = GetResourceMetadata(Bridge.NAME, key, i) end
    return out
end

--- The framework's files add tables of their own to what setup writes.
--- Returns lines, more items that scripts may give (name -> unique), and
--- the items the bridge handles without a script that asked for them.
Bridge.moreSetup = nil

--- The `use` of items that scripts handle. An item without one gets a table
--- of its own; one that has a `use` can only be changed where it is.
local function addUses(lines, more)
    local ids, fresh, taken = {}, {}, {}
    for id in pairs(Bridge.missing.use) do ids[id] = true end
    for _, id in ipairs(more) do ids[id] = true end
    for _, id in ipairs(sorted(ids)) do
        local def = Catalog.items[id]
        local list = def and (def.use and taken or fresh)
        if list then list[#list + 1] = id end
    end
    if #fresh > 0 then
        lines[#lines + 1] = ''
        lines[#lines + 1] = '# Items that a script handles when they are used.'
        for _, id in ipairs(fresh) do
            lines[#lines + 1] = ('[items."%s".use]\nconsume = 0\nhandler = "%s"'):format(id, Bridge.NAME)
        end
    end
    if #taken > 0 then
        lines[#lines + 1] = ''
        lines[#lines + 1] = '# A script wants to handle these items too, and they have a `use` already.'
        lines[#lines + 1] = '# To let the script do it, put this in place of the `use` they have.'
        for _, id in ipairs(taken) do
            lines[#lines + 1] = ('# [items.%s]'):format(id)
            lines[#lines + 1] = ('# use = { consume = 0, handler = "%s" }'):format(Bridge.NAME)
        end
    end
    return #fresh + #taken
end

local function setup()
    if not Catalog.ready then return print('The core is not connected yet. Try again in a moment.') end
    local lines = {
        ('# For your fsx.toml: put this in place of the [resources.%s]'):format(Bridge.NAME),
        '# tables you have now, then restart the core. Keep your own lines for',
        '# vehicles_per_hour, pay_per_call and pay_per_hour. The bridge may be in',
        '# one file only, so delete it from resources.approved.toml.', '',
        ('[resources.%s]'):format(Bridge.NAME),
        ('requires = [%s]'):format(quoted(manifest('fsx_requires'))),
        ('grants = [%s]'):format(quoted(manifest('fsx_grants'))),
        'stash_limit = 4096', '',
        '# Items that scripts may give, with how many in an hour.',
        ('[resources.%s.budgets.grant_items_per_hour]'):format(Bridge.NAME),
    }
    local extra, unique, handled = nil, {}, {}
    if Bridge.moreSetup then extra, unique, handled = Bridge.moreSetup() end
    for id, def in pairs(Catalog.items) do unique[id] = def.unique == true end
    for _, id in ipairs(sorted(unique)) do lines[#lines + 1] = (id:find('.', 1, true) and '"%s" = %d' or '%s = %d'):format(id, unique[id] and 100 or 2000) end
    local uses = addUses(lines, handled or {})
    local details = sorted(Bridge.missing.unique)
    if #details > 0 then
        lines[#lines + 1] = ''
        lines[#lines + 1] = '# Items that scripts give with details of their own. To keep the details,'
        lines[#lines + 1] = '# put these two lines into the table each item has already.'
        for _, id in ipairs(details) do
            lines[#lines + 1] = ('# [items.%s]'):format(id)
            lines[#lines + 1] = '# stack_limit = 1'
            lines[#lines + 1] = '# unique = true'
        end
    end
    for _, line in ipairs(extra or {}) do lines[#lines + 1] = line end
    local text = table.concat(lines, '\n') .. '\n'
    if SaveResourceFile(Bridge.NAME, 'setup/generated.toml', text, #text) then
        print(('Written to %s/setup/generated.toml: %d items may be given, %d wait for a handler.'):format(Bridge.NAME, #sorted(unique), uses))
    else
        print(text)
    end
end

local function status()
    print(('%s: %d playing, %d items, %d groups.'):format(Bridge.NAME, #Players.all(), #sorted(Catalog.items), #sorted(Catalog.groups)))
    for label, list in pairs({ callbacks = Bridge.callbacks, ['usable items'] = Bridge.usable, commands = Bridge.commands }) do
        local by = {}
        for _, entry in pairs(list) do by[entry.resource] = (by[entry.resource] or 0) + 1 end
        for _, script in ipairs(sorted(by)) do print(('  %s: %d %s'):format(script, by[script], label)) end
    end
    if next(Bridge.missing.use) or next(Bridge.missing.grant) then
        print(('  fsx.toml lacks something for %s. Type %s setup.'):format(table.concat(sorted(next(Bridge.missing.use) and Bridge.missing.use or Bridge.missing.grant), ', '), Bridge.NAME))
    end
end

RegisterCommand(Bridge.NAME, function(source, args)
    if source ~= 0 then return end
    if args[1] == 'setup' then return setup() end
    if args[1] == 'status' then return status() end
    print(('%s setup    write what fsx.toml needs\n%s status   what scripts registered'):format(Bridge.NAME, Bridge.NAME))
end, true)
