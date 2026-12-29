-- SPDX-License-Identifier: Apache-2.0
-- Starts the database part: the tables, and who is written when.

local TABLES = {
    [[CREATE TABLE IF NOT EXISTS players (
        id INT NOT NULL AUTO_INCREMENT, citizenid VARCHAR(50) NOT NULL, cid INT DEFAULT NULL, license VARCHAR(255) NOT NULL,
        name VARCHAR(255) NOT NULL, money TEXT NOT NULL, charinfo TEXT DEFAULT NULL, job TEXT NOT NULL, gang TEXT DEFAULT NULL,
        position TEXT NOT NULL, metadata LONGTEXT NOT NULL, inventory LONGTEXT DEFAULT NULL,
        last_updated TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (citizenid), KEY id (id), KEY last_updated (last_updated), KEY license (license))]],
    [[CREATE TABLE IF NOT EXISTS player_vehicles (
        id INT NOT NULL AUTO_INCREMENT, license VARCHAR(255) DEFAULT NULL, citizenid VARCHAR(50) DEFAULT NULL, vehicle VARCHAR(50) DEFAULT NULL,
        hash VARCHAR(50) DEFAULT NULL, mods LONGTEXT DEFAULT NULL, plate VARCHAR(15) NOT NULL, fakeplate VARCHAR(50) DEFAULT NULL,
        garage VARCHAR(50) DEFAULT NULL, fuel INT DEFAULT 100, engine FLOAT DEFAULT 1000, body FLOAT DEFAULT 1000, state INT DEFAULT 1,
        depotprice INT NOT NULL DEFAULT 0, drivingdistance INT DEFAULT NULL, status TEXT DEFAULT NULL, balance INT NOT NULL DEFAULT 0,
        paymentamount INT NOT NULL DEFAULT 0, paymentsleft INT NOT NULL DEFAULT 0, financetime INT NOT NULL DEFAULT 0,
        PRIMARY KEY (id), UNIQUE KEY plate (plate), KEY citizenid (citizenid), KEY license (license))]],
    [[CREATE TABLE IF NOT EXISTS inventories (
        id INT NOT NULL AUTO_INCREMENT, identifier VARCHAR(255) NOT NULL, items LONGTEXT DEFAULT NULL,
        PRIMARY KEY (identifier), KEY id (id))]],
    [[CREATE TABLE IF NOT EXISTS bans (
        id INT NOT NULL AUTO_INCREMENT, name VARCHAR(50) DEFAULT NULL, license VARCHAR(255) DEFAULT NULL, discord VARCHAR(50) DEFAULT NULL,
        ip VARCHAR(50) DEFAULT NULL, reason TEXT DEFAULT NULL, expire INT DEFAULT NULL, bannedby VARCHAR(255) NOT NULL DEFAULT 'FSX',
        PRIMARY KEY (id), KEY license (license))]],
    'CREATE TABLE IF NOT EXISTS bridge_players (citizenid VARCHAR(50) NOT NULL, later LONGTEXT DEFAULT NULL, PRIMARY KEY (citizenid))',
    [[CREATE TABLE IF NOT EXISTS bridge_vehicles (
        vehicle_id VARCHAR(64) NOT NULL, id INT NOT NULL, version VARCHAR(32) NOT NULL, stored VARCHAR(64) NOT NULL,
        PRIMARY KEY (vehicle_id), UNIQUE KEY id (id))]],
}

local EVERY = 60000 -- ms between two writes when no script asks

local function all()
    PlayerRows.flush()
    VehicleRows.flush()
    BoxRows.flush()
end

local function open()
    Mirror.off = not Db.find()
    if Mirror.off or not exports[Db.name]:awaitConnection() then return end
    for _, text in ipairs(TABLES) do
        if not Db.run('query', text) then return end
    end
    if not Db.catches then
        Bridge.warn('sql|name', ('oxmysql has its own name: scripts can read players and vehicles, but what they change there is lost. Rename its folder to %s (docs/installation.md).'):format(Config.Database))
    end
    Mirror.ready = true
    for _, st in ipairs(Players.all()) do Mirror.arrive(st) end
    BoxRows.open()
    Mirror.alone(all)
    while true do
        Wait(EVERY)
        Mirror.alone(VehicleRows.again)
        if PlayerRows.stale() or VehicleRows.stale() or BoxRows.stale() then Mirror.alone(all) end
    end
end

--- A character is ready.
function Mirror.arrive(st)
    if not Mirror.ready then return end
    PlayerRows.touch(st, true)
    CreateThread(function()
        VehicleRows.look({ characterId = st.characterId })
        Mirror.alone(all)
    end)
end

function Mirror.leave(st)
    if not Mirror.ready then return end
    PlayerRows.leave(st)
    CreateThread(function() Mirror.alone(all) end)
end

function Mirror.changed(st)
    if Mirror.ready then PlayerRows.touch(st) end
end

if Config.Database then
    Mirror.open()
    CreateThread(open)
    -- a database that starts after the bridge
    AddEventHandler('onResourceStart', function(name)
        if name == Config.Database and Mirror.off then CreateThread(open) end
    end)
end

-- ------------------------------------------------------------ bans that scripts write

--- The reason of a ban in the table `bans`, or nil.
function Mirror.banned(license)
    if not Mirror.ready or not license then return nil end
    local row = Db.run('single', 'SELECT * FROM bans WHERE license = ? ORDER BY expire DESC LIMIT 1', { license })
    if not row then return nil end
    if (tonumber(row.expire) or 0) > os.time() then return row end
    Db.run('query', 'DELETE FROM bans WHERE id = ?', { row.id })
    return nil
end

AddEventHandler('playerConnecting', function(_, _, deferrals)
    local source = source
    if not Mirror.ready then return end
    deferrals.defer()
    Wait(0)
    local row = Mirror.banned(GetPlayerIdentifierByType(tostring(source), 'license'))
    if row then return deferrals.done(L('banned'):format(tostring(row.reason))) end
    deferrals.done()
end)
