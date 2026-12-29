-- SPDX-License-Identifier: Apache-2.0
-- qb-menu, qb-input, progressbar and the player's side of qb-inventory for
-- scripts, on fsx_lib. A real resource of that name keeps its name.

--- A prompt at the edge that is only taken away while it still shows.
local function hint(side)
    local mine
    local h = {}
    function h.show(text)
        Screen.prompt(Util.cut(Util.plain(text), 230), side)
        mine = select(2, exports.fsx_lib:isTextUIOpen())
    end
    function h.hide()
        if mine and select(2, exports.fsx_lib:isTextUIOpen()) == mine then Screen.hidePrompt() end
        mine = nil
    end
    return h
end

-- ------------------------------------------------------------ qb-menu

--- Whether a folder of that name runs, if only with files for scripts.
local function hasFiles(resource)
    return Bridge.isRunning(resource) or GetResourceMetadata(resource, 'fsx_bridge', 0) == 'name'
end

local QB_PICTURES = 'qb-inventory'

local function itemPicture(item)
    if hasFiles(QB_PICTURES) then return ('nui://%s/html/images/%s'):format(QB_PICTURES, item.image) end
    return ('nui://%s/%s'):format(Config.PictureFolder, Config.ItemImage:format(Items.id(item.name)))
end

--- The item that a picture file belongs to: water.png is the one of water.
local function itemOf(file)
    local item = Shared.Items[file:match('^(.+)%.%w+$') or file]
    if item then return item end
    for _, other in pairs(Shared.Items) do
        if other.image == file then return other end
    end
end

--- The picture of an item or an address, else the name of an icon.
local function picture(icon)
    if type(icon) ~= 'string' then return nil end
    if icon:find('^https://') then return icon end
    local resource, file = icon:match('^nui://([^/]+)/.-([^/]+)$')
    if resource then
        local item = not hasFiles(resource) and itemOf(file)
        return item and itemPicture(item) or icon
    end
    local item = Shared.Items[icon]
    if item then return itemPicture(item) end
    return nil, icon
end

--- What a row of qb-menu does when it is chosen.
local function pick(row)
    if Util.isFunction(row.action) then return row.action() end
    local p = row.params
    if type(p) ~= 'table' or not p.event then return end
    if p.isAction then return p.event(p.args) end
    if p.isServer then return TriggerServerEvent(p.event, p.args) end
    if p.isCommand then return ExecuteCommand(p.event) end
    if p.isQBCommand then return TriggerServerEvent('QBCore:CallCommand', p.event, p.args) end
    TriggerEvent(p.event, p.args)
end

--- The first row as the menu's title; a second line of it stays as a row.
local function heading(row, rows)
    local head, below = Screen.said(row.header), Screen.said(row.txt or row.text)
    if head and below then
        local short = #below <= 60
        rows[1] = { title = short and below or head, text = not short and below or nil, header = true }
    end
    return head or below or ''
end

local function row(r)
    local image, icon = picture(r.icon)
    return {
        title = r.header or r.txt, text = r.header and (r.txt or r.text) or nil, disabled = r.disabled, header = r.isMenuHeader,
        image = image, icon = icon, pick = not r.isMenuHeader and function() pick(r) end or nil,
    }
end

-- `rows`: what showHeader shows until the player takes the mouse
local waiting = { hint = hint('right') }

local function forget()
    waiting.rows, waiting.owner = nil, nil
    waiting.hint.hide()
end

local function openMenu(data, sort, skipFirst)
    if type(data) ~= 'table' or not next(data) then return end
    forget()
    local list = {}
    for _, row in pairs(data) do list[#list + 1] = row end
    if sort then
        local first = skipFirst and table.remove(list, 1) or nil
        table.sort(list, function(a, b) return tostring(a.header) < tostring(b.header) end)
        if first then table.insert(list, 1, first) end
    end
    local title, rows = '', {}
    for i, r in ipairs(list) do
        if not r.hidden then
            if i == 1 and r.isMenuHeader then title = heading(r, rows) else rows[#rows + 1] = row(r) end
        end
    end
    if #rows == 0 then rows[1] = { title = title, header = true } end
    Screen.menu(title, rows, function() TriggerEvent('qb-menu:client:menuClosed') end)
end

local function closeMenu()
    forget()
    Screen.closeMenu()
end

local FOCUS = 'playerfocus' -- the command behind the key, as qb-menu names it
local KEYS = { b_1000 = 'Left Shift', b_1002 = 'Tab', b_1013 = 'Left Ctrl', b_1015 = 'Left Alt', b_2000 = 'Space' }

--- The player's key for the menu, in words.
local function focusKey()
    local raw = GetControlInstructionalButton(2, GetHashKey(FOCUS) | 0x80000000, true)
    raw = type(raw) == 'string' and raw or ''
    return raw:match('^t_(.+)$') or KEYS[raw] or KEYS.b_1015
end

--- Show the first row without taking the mouse; a key opens the menu.
local function showHeader(data)
    if type(data) ~= 'table' or not next(data) then return end
    closeMenu()
    local _, first = next(data)
    local text = first.header or first.txt or ''
    if first.header and first.txt and first.txt ~= '' then text = ('%s: %s'):format(text, first.txt) end
    waiting.rows, waiting.owner = data, Bridge.caller()
    waiting.hint.show(('[%s] %s'):format(focusKey(), text ~= '' and text or '-'))
end

if Bridge.standsFor('qb-menu') then
    Bridge.answer('qb-menu', { openMenu = openMenu, closeMenu = closeMenu, showHeader = showHeader })
    RegisterNetEvent('qb-menu:client:openMenu', openMenu)
    RegisterNetEvent('qb-menu:client:closeMenu', closeMenu)
    RegisterCommand(FOCUS, function()
        if waiting.rows and not IsNuiFocused() then openMenu(waiting.rows) end
    end, false)
    RegisterKeyMapping(FOCUS, L('Open the menu in the hint'), 'keyboard', 'LMENU')
    AddEventHandler('onClientResourceStop', function(name)
        if waiting.owner == name then forget() end
    end)
end

-- ------------------------------------------------------------ qb-input

local MOST_CHOICES = 200

--- The choices of a field for fsx_lib. Their values are their numbers in the
--- list, so that scripts may use equal, empty and long ones.
local function choices(input)
    local out = {}
    for i, o in ipairs(input.options or {}) do
        if i > MOST_CHOICES then
            Bridge.warn('choices', ('a field of a form has more than %d choices: the rest is left out.'):format(MOST_CHOICES))
            break
        end
        local label = Util.cut(Util.plain(o.text or o.value), 60)
        out[i] = { value = i, label = label ~= '' and label or '-' }
    end
    if #out == 0 then out[1] = { value = 1, label = '-' } end
    return out
end

local function default(input)
    if input.default then return tostring(input.default) end
    return nil
end

local FIELD = {}
function FIELD.text(i) return { type = 'input', default = default(i) } end
function FIELD.password(i) return { type = 'input', password = true, default = default(i) } end
function FIELD.number(i) return { type = 'number', default = tonumber(i.default or nil), precision = 2 } end
function FIELD.color(i) return { type = 'color', default = default(i) } end
function FIELD.checkbox(i)
    local chosen = {}
    for k, o in ipairs(i.options or {}) do
        if o.checked and k <= MOST_CHOICES then chosen[#chosen + 1] = k end
    end
    return { type = 'multi-select', options = choices(i), default = chosen }
end
function FIELD.select(i)
    local list, first = choices(i), 1
    for k = #list, 1, -1 do
        local o = i.options and i.options[k]
        if o and default(i) == tostring(o.value) then first = k end
    end
    return { type = 'select', options = list, default = first }
end
FIELD.radio = FIELD.select

--- Put the answer `v` to a field into `out`, as qb-input names it.
local ANSWER = {}
function ANSWER.checkbox(input, v, out)
    local on = {}
    for _, k in ipairs(v or {}) do on[k] = true end
    for k, o in ipairs(input.options or {}) do out[o.value] = on[k] and 'true' or 'false' end
end
function ANSWER.select(input, v, out)
    local chosen = v and input.options and input.options[v]
    out[input.name] = chosen and tostring(chosen.value) or ''
end
ANSWER.radio = ANSWER.select
function ANSWER.text(input, v, out)
    out[input.name] = v ~= nil and tostring(math.type(v) == 'float' and math.tointeger(v) or v) or ''
end

--- A form. Returns `{ [name] = text }`, or nil when it was closed.
local function showInput(data)
    if type(data) ~= 'table' then return nil end
    local fields = {}
    for i, input in ipairs(data.inputs or {}) do
        local field = (FIELD[input.type] or FIELD.text)(input)
        field.label, field.required = Util.cut(Util.plain(input.text or input.name or ''), 60), input.isRequired == true
        if field.label == '' then field.label = '-' end
        fields[i] = field
    end
    local values
    if #fields == 0 then
        local answer = exports.fsx_lib:alertDialog({ header = Util.plain(data.header or ''), content = '', cancel = true, labels = { confirm = data.submitText } })
        return answer == 'confirm' and {} or nil
    end
    values = exports.fsx_lib:inputDialog(Util.cut(Util.plain(data.header or ''), 60), fields, { allowCancel = true, labels = { confirm = type(data.submitText) == 'string' and Util.cut(Util.plain(data.submitText), 32) or 'Submit' } })
    if not values then return nil end
    local out = {}
    for i, input in ipairs(data.inputs) do (ANSWER[input.type] or ANSWER.text)(input, values[i], out) end
    return out
end

if Bridge.standsFor('qb-input') then
    Bridge.answer('qb-input', { ShowInput = showInput, CloseMenu = function() exports.fsx_lib:closeInputDialog() end })
end

-- ------------------------------------------------------------ progressbar

local function progress(action, start, tick, finish)
    if type(action) ~= 'table' then return end
    local spec, what = ProgressSpec(action.label, action.duration, action.useWhileDead, action.canCancel, action.controlDisables, action.animation, action.prop, action.propTwo)
    Bar.run(spec, what, function(done)
        if finish then finish(not done) end
    end, start, tick)
end

-- each way to start a bar, for the exports and the events
local WAYS = {
    Progress = function(action, finish) progress(action, nil, nil, finish) end,
    ProgressWithStartEvent = function(action, start, finish) progress(action, start, nil, finish) end,
    ProgressWithTickEvent = function(action, tick, finish) progress(action, nil, tick, finish) end,
    ProgressWithStartAndTick = progress,
}

if Bridge.standsFor('progressbar') then
    Bridge.answer('progressbar', WAYS)
    Bridge.answer('progressbar', { isDoingSomething = function() return Bar.held or exports.fsx_lib:isProgressActive() end })
    RegisterNetEvent('progressbar:client:progress', WAYS.Progress)
    for _, name in ipairs({ 'ProgressWithStartEvent', 'ProgressWithTickEvent', 'ProgressWithStartAndTick' }) do
        RegisterNetEvent('progressbar:client:' .. name, WAYS[name])
    end
    RegisterNetEvent('progressbar:client:ToggleBusyness', function(on) Bar.held = on == true end)
    RegisterNetEvent('progressbar:client:cancel', function()
        Bar.held = false
        if not exports.fsx_lib:cancelProgress() then Bar.clear() end
    end)
end

-- ------------------------------------------------------------ qb-inventory

local needed = hint('right')

--- Say which items are needed, until `show` is false.
local function requiredItems(items, show)
    if not show then return needed.hide() end
    local names = {}
    for _, item in pairs(type(items) == 'table' and items or {}) do
        local name = type(item) == 'table' and item.name or item
        local def = Shared.Items[name]
        names[#names + 1] = def and def.label or type(item) == 'table' and item.label or tostring(name)
    end
    if #names > 0 then needed.show(L('Needed: %s', table.concat(names, ', '))) end
end

local function nothing() end

if Bridge.standsFor('qb-inventory') then
    Bridge.answer('qb-inventory', { HasItem = QBCore.Functions.HasItem })
    -- under `inventory:` in older versions
    for _, start in ipairs({ 'qb-inventory:client:', 'inventory:client:' }) do
        RegisterNetEvent(start .. 'requiredItems', requiredItems)
        -- fsx_inventory shows what was given and taken by itself
        RegisterNetEvent(start .. 'ItemBox', nothing)
    end
    -- fsx_inventory knows which stash is open, and what is in the bag
    for _, name in ipairs({ 'SetCurrentStash', 'CheckOpenState', 'UpdatePlayerInventory', 'CheckWeapon' }) do
        RegisterNetEvent('inventory:client:' .. name, nothing)
    end
    -- a script is busy with the player: the bag stays closed
    RegisterNetEvent('inventory:client:busy:status', function(on) LocalPlayer.state:set('inv_busy', on == true, true) end)
    for _, name in ipairs({ 'closeInv', 'closeinv' }) do
        RegisterNetEvent('qb-inventory:client:' .. name, function() TriggerServerEvent(Bridge.NAME .. ':ox:close') end)
    end
end
