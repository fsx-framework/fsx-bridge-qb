-- SPDX-License-Identifier: Apache-2.0
-- What scripts ask of other QB resources: police, jail, stress, clothing,
-- mail and the weather. Each name is left to the real resource when it
-- runs. What the bridge cannot do itself it says with an `fsx:` event.

Near = {}

local running = {}

--- Whether no resource of this name runs here.
function Near.free(name)
    if running[name] == nil then running[name] = Bridge.isRunning(name) end
    return not running[name]
end

for _, event in ipairs({ 'onResourceStart', 'onResourceStop' }) do
    AddEventHandler(event, function() running = {} end)
end

--- Answer the exports of a resource while it does not run.
function Near.answer(name, list)
    for fn, impl in pairs(list) do
        AddEventHandler(('__cfx_export_%s_%s'):format(name, fn), function(set)
            if Near.free(name) then set(impl) end
        end)
    end
end

local last = {} -- server ID -> name -> time

--- Whether player `src` may do `name` again after `ms`.
function Near.again(src, name, ms)
    local mine, now = last[src] or {}, GetGameTimer()
    last[src] = mine
    if mine[name] and now - mine[name] < ms then return false end
    mine[name] = now
    return true
end

AddEventHandler('playerDropped', function() last[source] = nil end)

--- An event of a player's game: `fn(st, ...)`, not more often than `ms`.
--- `owner` is the resource it belongs to.
function Near.on(name, owner, ms, fn)
    RegisterNetEvent(name, function(...)
        local st = Players.get(source)
        if st and Near.free(owner) and Near.again(st.source, name, ms) then fn(st, ...) end
    end)
end

local F = QBCore.Functions

-- ------------------------------------------------------------ what other resources see of a player

--- `fsx:down` is 'laststand', 'dead' or false, `fsx:cuffed` a boolean. Set
--- when a script says so in the metadata, and closes the bag.
function Near.show(st, meta)
    local shown = st.shown or { down = false, cuffed = false }
    local now = { down = meta.isdead == true and 'dead' or meta.inlaststand == true and 'laststand' or false, cuffed = meta.ishandcuffed == true }
    st.shown = now
    local state, bound = nil, false
    for key, value in pairs(now) do
        if value ~= shown[key] then
            state, bound = state or Player(st.source).state, bound or value ~= false
            state:set('fsx:' .. key, value, true)
        end
    end
    if bound then Stores.close(st) end
end

--- Whether the player lies on the ground or wears handcuffs.
function Near.bound(st) return st.shown ~= nil and (st.shown.down ~= false or st.shown.cuffed) end

-- ------------------------------------------------------------ police

local ALERT = Bridge.NAME .. ':alert'

--- Tell a dispatch script, or the officers on duty when there is none.
--- `job` is the kind of job that gets it.
local function alert(st, service, job, text)
    local at, taken = GetEntityCoords(GetPlayerPed(st.source)), false
    local call = {
        service = service, x = at.x, y = at.y, z = at.z, text = Util.cut(Util.plain(text), 160), source = st.source, package = Bridge.NAME,
        taken = function() taken = true end,
    }
    TriggerEvent('fsx_lib:alert', call)
    if taken then return end
    for _, src in ipairs((F.GetPlayersWithJobType(job, true))) do
        TriggerClientEvent(ALERT, src, { text = call.text, x = at.x, y = at.y, z = at.z, service = service })
    end
end

Near.on('police:server:policeAlert', 'qb-policejob', 5000, function(st, text)
    alert(st, 'police', 'leo', type(text) == 'string' and text or L('alert_police'))
end)
Near.on('hospital:server:ambulanceAlert', 'qb-ambulancejob', 5000, function(st, text)
    alert(st, 'ambulance', 'ems', type(text) == 'string' and text or L('alert_ambulance'))
end)

local cops = 0

--- Scripts on the player's side compare CurrentCops with what a robbery needs.
function Near.count()
    if not Near.free('qb-policejob') then return end
    local now = select(2, F.GetPlayersWithJobType('leo', true))
    if now == cops then return end
    cops = now
    for _, st in ipairs(Players.all()) do TriggerClientEvent('police:SetCopCount', st.source, cops) end
end

function Near.arrive(st)
    Near.count()
    if cops > 0 and Near.free('qb-policejob') then TriggerClientEvent('police:SetCopCount', st.source, cops) end
end

local function bossOnDuty()
    for _, src in ipairs((F.GetPlayersWithJobType('leo', true))) do
        if Data.part(Players.get(src), 'job').isboss then return true end
    end
    return false
end

for name, fn in pairs({
    ['police:GetCops'] = function(_, cb) cb(cops) end,
    ['police:server:IsPoliceForcePresent'] = function(_, cb) cb(bossOnDuty()) end,
    ['police:server:IsPlateFlagged'] = function(_, cb) cb(false) end,
    ['police:IsPlateFlagged'] = function(_, cb) cb(false) end,
    ['hospital:GetDoctors'] = function(_, cb) cb((select(2, F.GetPlayersWithJobType('ems', true)))) end,
}) do
    Bridge.callbacks[name] = { fn = fn, resource = Bridge.NAME }
end
Near.answer('qb-ambulancejob', { GetDoctorCount = function() return (select(2, F.GetPlayersWithJobType('ems', true))) end })

-- ------------------------------------------------------------ jail and health

-- A player's game can only ask for what is bad for the player.
Near.on(Bridge.NAME .. ':jail', 'qb-prison', 5000, function(st, minutes)
    minutes = Util.int(Util.round(minutes))
    if minutes and minutes >= 1 and minutes <= 10000 then TriggerEvent('fsx:jail', st.source, minutes) end
end)

-- What a script on the server sends to a player's game (lib/watch.lua).
local SENT = {
    ['hospital:client:Revive'] = { 'qb-ambulancejob', 'fsx:revive' },
    ['hospital:client:HealInjuries'] = { 'qb-ambulancejob', 'fsx:heal' },
    ['hospital:client:KillPlayer'] = { 'qb-ambulancejob', 'fsx:kill' },
    ['prison:client:UnjailPerson'] = { 'qb-prison', 'fsx:release' },
    ['qb-clothing:client:openMenu'] = { 'qb-clothing', Bridge.NAME .. ':mayEdit' },
}
AddEventHandler(Bridge.NAME .. ':sent', function(name, target)
    local what = SENT[name]
    if not what or not Near.free(what[1]) then return end
    for _, st in ipairs(tonumber(target) == -1 and Players.all() or { Players.get(Util.source(target)) }) do
        TriggerEvent(what[2], st.source)
    end
end)

-- ------------------------------------------------------------ stress

local MOST = 30 -- points at a time that a player gets; relief may take all

local function stress(sign, most)
    return function(st, points)
        points = Util.int(Util.round(points))
        if not points or points <= 0 then return end
        local now = tonumber(Data.part(st, 'metadata').stress) or 0
        Act.SetMetaData(st, 'stress', math.max(0, math.min(100, now + sign * math.min(points, most))))
    end
end
Near.on('hud:server:GainStress', 'qb-hud', 500, stress(1, MOST))
Near.on('hud:server:RelieveStress', 'qb-hud', 2000, stress(-1, 100))

-- ------------------------------------------------------------ clothing

local LOOKS = 'fsx_appearance'

AddEventHandler('onResourceStart', function(name)
    if (name == LOOKS or name == 'qb-clothing') and Bridge.isRunning(LOOKS) and Bridge.isRunning('qb-clothing') then
        Bridge.warn('clothing', ('qb-clothing and %s both run, and neither knows the clothes that the other saved. Keep one of them (docs/other-resources.md).'):format(LOOKS))
    end
end)

Near.on(Bridge.NAME .. ':wardrobe', 'qb-clothing', 2000, function(st)
    if GetResourceState(LOOKS) == 'started' then exports[LOOKS]:openWardrobe(st.source) end
end)

-- The whole look costs nothing here, so a player's game alone may not ask
-- for it: a script on the server has sent the event, or the player is staff.
local ALL = { 'body', 'parents', 'face', 'hair', 'makeup', 'skin', 'clothes', 'tattoos', 'outfits' }
local SOON = 10000 -- ms between the event and the question of the game
local may = {} -- server ID -> when a script sent the event

AddEventHandler(Bridge.NAME .. ':mayEdit', function(src) may[src] = GetGameTimer() end)
AddEventHandler('playerDropped', function() may[source] = nil end)

Near.on(Bridge.NAME .. ':editor', 'qb-clothing', 1000, function(st)
    if GetResourceState(LOOKS) ~= 'started' then return end
    local src = st.source
    local sent = may[src] and GetGameTimer() - may[src] <= SOON
    may[src] = nil
    if not sent and not Config.ClothingFromClients and not F.HasPermission(src, 'admin') then
        return Bridge.warn('editor', ('a client script asks for the whole clothing menu, which is off. To allow it: setr fsx:%s:ClothingFromClients "true" (docs/configuration.md).'):format(Bridge.NAME))
    end
    exports[LOOKS]:openEditor(src, { tabs = ALL })
end)

local function look(st)
    local saved = GetResourceState(LOOKS) == 'started' and exports[LOOKS]:getPlayerAppearance(st.source)
    TriggerClientEvent(Bridge.NAME .. ':look', st.source, saved or false)
end
Near.on('qb-clothes:loadPlayerSkin', 'qb-clothing', 2000, look)
Near.on('qb-clothing:loadPlayerSkin', 'qb-clothing', 2000, look)

-- ------------------------------------------------------------ mail

local function mail(st, m)
    if type(m) ~= 'table' then return end
    local button = type(m.button) == 'table' and m.button.enabled and m.button or nil
    TriggerClientEvent(Bridge.NAME .. ':mail', st.source, {
        sender = Util.cut(Util.plain(m.sender or ''), 60), subject = Util.cut(Util.plain(m.subject or ''), 60), message = Util.cut(Util.plain(m.message or ''), 1500),
        event = button and type(button.buttonEvent) == 'string' and button.buttonEvent or nil, data = button and button.buttonData or nil,
    })
end
Near.on('qb-phone:server:sendNewMail', 'qb-phone', 500, mail)

local function mailTo(citizenid, m)
    local player = F.GetPlayerByCitizenId(citizenid)
    if player then mail(Players.get(player.PlayerData.source), m) end
end
Near.answer('qb-phone', { sendNewMailToOffline = mailTo })
AddEventHandler('qb-phone:server:sendNewMailToOffline', function(citizenid, m)
    if Near.free('qb-phone') then mailTo(citizenid, m) end
end)

-- ------------------------------------------------------------ time and weather

local KEYS = { weather = 'fsx:weather', time = 'fsx:time' }
local function sky(what) return GlobalState[KEYS[what]] or {} end

local W = {}
function W.setWeather(kind)
    if type(kind) ~= 'string' then return false end
    TriggerEvent('fsx:setWeather', kind:upper())
    return true
end
function W.setTime(hour, minute)
    hour, minute = Util.int(tonumber(hour)), Util.int(tonumber(minute)) or 0
    if not hour or hour < 0 or hour > 24 or minute < 0 or minute > 60 then return false end
    TriggerEvent('fsx:setTime', hour % 24, minute % 60)
    return true
end
function W.setBlackout(on)
    if on == nil then on = not sky('weather').blackout end
    TriggerEvent('fsx:setBlackout', on == true)
    return on == true
end
function W.setTimeFreeze(on)
    if on == nil then on = not sky('time').frozen end
    TriggerEvent('fsx:freezeTime', on == true)
    return on == true
end
function W.getBlackoutState() return sky('weather').blackout == true end
function W.getTimeFreezeState() return sky('time').frozen == true end
function W.getWeatherState() return sky('weather').type or 'CLEAR' end
function W.getDynamicWeather() return true end
function W.setDynamicWeather(on) return on == true end
function W.nextWeatherStage() end
function W.getTime()
    local now = sky('time')
    return now.hour or 12, now.minute or 0
end
Near.answer('qb-weathersync', W)

for event, fn in pairs({ setWeather = W.setWeather, setTime = W.setTime, toggleBlackout = W.setBlackout, toggleFreezeTime = W.setTimeFreeze }) do
    Near.on('qb-weathersync:server:' .. event, 'qb-weathersync', 250, function(st, ...)
        if F.HasPermission(st.source, 'admin') then fn(...) end
    end)
end
