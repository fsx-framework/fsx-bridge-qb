-- SPDX-License-Identifier: Apache-2.0
-- `mods` of player_vehicles (the names of QB scripts) <-> the props of a
-- vehicle in the core.

VehicleProps = {}

-- the game's number of a part -> its name in scripts
local MODS = {
    [0] = 'modSpoilers', 'modFrontBumper', 'modRearBumper', 'modSideSkirt', 'modExhaust', 'modFrame', 'modGrille', 'modHood',
    'modFender', 'modRightFender', 'modRoof', 'modEngine', 'modBrakes', 'modTransmission', 'modHorns', 'modSuspension', 'modArmor',
    [23] = 'modFrontWheels', [24] = 'modBackWheels', [25] = 'modPlateHolder', [26] = 'modVanityPlate', [27] = 'modTrimA', [28] = 'modOrnaments',
    [29] = 'modDashboard', [30] = 'modDial', [31] = 'modDoorSpeaker', [32] = 'modSeats', [33] = 'modSteeringWheel', [34] = 'modShifterLeavers',
    [35] = 'modAPlate', [36] = 'modSpeakers', [37] = 'modTrunk', [38] = 'modHydrolic', [39] = 'modEngineBlock', [40] = 'modAirFilter',
    [41] = 'modStruts', [42] = 'modArchCover', [43] = 'modAerials', [44] = 'modTrimB', [45] = 'modTank', [46] = 'modWindows',
}
local HEALTH = { bodyHealth = 'body', engineHealth = 'engine', tankHealth = 'tank', fuelLevel = 'fuel', dirtLevel = 'dirt' }
local MOST = { body = 1000, engine = 1000, tank = 1000, fuel = 1000, dirt = 15 }

local function whole(v, most)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    return math.floor(math.max(0, math.min(most, v)) + 0.5)
end

local function index(v)
    v = Util.int(v)
    return v and v >= 0 and v <= 255 and v or nil
end

local function rgb(v)
    if type(v) ~= 'table' then return nil end
    local r, g, b = v[1] or v.r or v['1'], v[2] or v.g or v['2'], v[3] or v.b or v['3']
    if not (tonumber(r) and tonumber(g) and tonumber(b)) then return nil end
    return { whole(r, 255), whole(g, 255), whole(b, 255) }
end

local function on(v) return v == true or v == 1 end

--- The props for the core, which knows the model and the plate itself.
function VehicleProps.toCore(mods)
    local p = { v = 1, mods = {}, extras = {} }
    p.plateIndex = index(mods.plateIndex)
    local primary, secondary = mods.color1, mods.color2
    p.rgb1, p.rgb2 = rgb(primary), rgb(secondary)
    p.colours = {
        index(primary) or false, index(secondary) or false, index(mods.pearlescentColor) or false,
        index(mods.wheelColor) or false, index(mods.interiorColor) or false, index(mods.dashboardColor) or false,
    }
    for id, name in pairs(MODS) do p.mods[tostring(id)] = index(mods[name]) end
    if mods.modTurbo ~= nil then p.turbo = on(mods.modTurbo) end
    if mods.modXenon ~= nil then p.xenon = on(mods.modXenon) and (index(mods.xenonColor) or true) or false end
    if mods.modSmokeEnabled ~= nil then p.smoke = on(mods.modSmokeEnabled) and rgb(mods.tyreSmokeColor) or false end
    p.livery, p.roofLivery = index(mods.modLivery), index(mods.liveryRoof)
    for id, state in pairs(type(mods.extras) == 'table' and mods.extras or {}) do
        local n = Util.int(id)
        if n and n >= 0 and n <= 20 then p.extras[tostring(n)] = on(state) end
    end
    if type(mods.neonEnabled) == 'table' then
        local bits = 0
        for i = 0, 3 do
            local lit = mods.neonEnabled[i + 1]
            if lit == nil then lit = mods.neonEnabled[tostring(i + 1)] end
            if on(lit) then bits = bits | (1 << i) end
        end
        p.neon = bits
    end
    p.neonRgb = rgb(mods.neonColor)
    local tint = index(mods.windowTint)
    p.tint, p.wheels = tint and tint <= 6 and tint or nil, index(mods.wheels)
    if mods.modCustomTiresF ~= nil then p.customTyres = on(mods.modCustomTiresF) end
    for theirs, ours in pairs(HEALTH) do p[ours] = whole(mods[theirs], MOST[ours]) end
    if next(p.mods) == nil then p.mods = nil end
    if next(p.extras) == nil then p.extras = nil end
    return p
end

-- what toCore can say; the rest of the props belongs to other scripts
local OURS = {}
for name in ('v mods extras plateIndex rgb1 rgb2 colours turbo xenon smoke livery roofLivery neon neonRgb tint wheels customTyres'):gmatch('%S+') do OURS[name] = true end

--- The props of `mods`, with what `now` has and scripts do not know.
function VehicleProps.merge(mods, now)
    local p = VehicleProps.toCore(mods)
    for key, value in pairs(now or {}) do
        if p[key] == nil and not OURS[key] then p[key] = value end
    end
    return p
end

--- `mods` with what is different in the core written into it. What only
--- scripts know stays.
function VehicleProps.toScript(p, mods, model, plate)
    local out, now = Util.copy(mods or {}), VehicleProps.toCore(mods or {})
    local function put(name, ours, value)
        if not Util.same(now[ours], p[ours]) then out[name] = value end
    end
    out.model, out.plate = GetHashKey(model), plate
    put('plateIndex', 'plateIndex', p.plateIndex)
    local c = p.colours or {}
    for i, name in ipairs({ 'color1', 'color2', 'pearlescentColor', 'wheelColor', 'interiorColor', 'dashboardColor' }) do
        if c[i] and c[i] ~= (now.colours or {})[i] then out[name] = c[i] end
    end
    if p.rgb1 then put('color1', 'rgb1', p.rgb1) end
    if p.rgb2 then put('color2', 'rgb2', p.rgb2) end
    for id, name in pairs(MODS) do
        local key = tostring(id)
        local v, old = (p.mods or {})[key], (now.mods or {})[key]
        if v ~= old or out[name] == nil then out[name] = v or -1 end
    end
    put('modTurbo', 'turbo', p.turbo == true)
    if not Util.same(now.xenon, p.xenon) then
        out.modXenon = p.xenon ~= nil and p.xenon ~= false
        if math.type(p.xenon) == 'integer' then out.xenonColor = p.xenon end
    end
    if not Util.same(now.smoke, p.smoke) then
        out.modSmokeEnabled = type(p.smoke) == 'table'
        out.tyreSmokeColor = type(p.smoke) == 'table' and p.smoke or out.tyreSmokeColor
    end
    put('modLivery', 'livery', p.livery or -1)
    put('liveryRoof', 'roofLivery', p.roofLivery or -1)
    put('extras', 'extras', p.extras or {})
    if not Util.same(now.neon, p.neon) then
        local bits = p.neon or 0
        out.neonEnabled = { bits & 1 ~= 0, bits & 2 ~= 0, bits & 4 ~= 0, bits & 8 ~= 0 }
    end
    put('neonColor', 'neonRgb', p.neonRgb)
    put('windowTint', 'tint', p.tint or -1)
    put('wheels', 'wheels', p.wheels)
    put('modCustomTiresF', 'customTyres', p.customTyres == true)
    for theirs, ours in pairs(HEALTH) do put(theirs, ours, p[ours]) end
    return out
end
