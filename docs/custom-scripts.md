# Custom scripts

How to write your own script for the bridge, with an example that works from start to end.

- [Before you write one](#before-you-write-one)
- [A first script](#a-first-script)
- [Add its item](#add-its-item)
- [Start it](#start-it)
- [More parts](#more-parts)
- [What to keep in mind](#what-to-keep-in-mind)
- [Do the work of another resource](#do-the-work-of-another-resource)
- [Use FSX functions too](#use-fsx-functions-too)

## Before you write one

| Your script | What to do |
|---|---|
| Is finished and written for QBCore | [Move it](moving-a-script.md). Then compare it with [What to keep in mind](#what-to-keep-in-mind) |
| Is new, and should run on QBCore servers too | Follow this guide |
| Is new, and only for FSX | Use the functions of FSX: [Scripting](https://github.com/fsx-framework/fsx-core/blob/main/docs/scripting.md) and [Your first package](https://github.com/fsx-framework/fsx-lib/blob/main/docs/first-package.md). It does not need the bridge |

A script for the bridge calls the same functions as on a QBCore server. [Compatibility](compatibility.md) lists them.

## A first script

Players search a container in a scrapyard with the third eye, find metal scrap and sell it there. The example needs `fsx_target`.

Make a folder `my_recycling` in `resources` with these four files:

```lua
-- fxmanifest.lua
fx_version 'cerulean'
game 'gta5'

shared_script 'config.lua'
client_script 'client.lua'
server_scripts {
    '@qb-core/shared/locale.lua',
    'server.lua',
}

dependency 'qb-core'
```

```lua
-- config.lua
Config = {
    place = vector3(-500.0, -1723.7, 19.3),
    item = 'metalscrap',
    price = 15, -- dollars for each
    wait = 30,  -- seconds between two searches
}
```

```lua
-- client.lua
local QBCore = exports['qb-core']:GetCoreObject()

local function search()
    local blocked = { disableMovement = true, disableCarMovement = true, disableCombat = true }
    local animation = { animDict = 'amb@prop_human_bum_bin@base', anim = 'base', flags = 1 }
    QBCore.Functions.Progressbar('my_recycling', 'Searching', 5000, false, true, blocked, animation, {}, {}, function()
        TriggerServerEvent('my_recycling:search')
    end)
end

exports['qb-target']:AddCircleZone('my_recycling', Config.place, 1.5, { name = 'my_recycling', useZ = true }, {
    options = {
        { label = 'Search the container', icon = 'fas fa-magnifying-glass', action = search },
        { label = 'Sell your scrap', icon = 'fas fa-dollar-sign', type = 'server', event = 'my_recycling:sell', item = Config.item },
    },
    distance = 2.5,
})
```

```lua
-- server.lua
local QBCore = exports['qb-core']:GetCoreObject()
local nextSearch = {}

-- The player, if they have a character and stand at the container.
local function playerAtContainer(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if Player and #(GetEntityCoords(GetPlayerPed(src)) - Config.place) < 5.0 then return Player end
end

RegisterNetEvent('my_recycling:search', function()
    local src = source
    local Player = playerAtContainer(src)
    if not Player then return end
    if os.time() < (nextSearch[src] or 0) then
        return QBCore.Functions.Notify(src, 'There is nothing here right now.', 'error')
    end
    nextSearch[src] = os.time() + Config.wait

    local amount = math.random(1, 3)
    if Player.Functions.AddItem(Config.item, amount, false, false, 'recycling') then
        QBCore.Functions.Notify(src, ('You found %d metal scrap.'):format(amount), 'success')
    else
        QBCore.Functions.Notify(src, 'You cannot carry more.', 'error')
    end
end)

RegisterNetEvent('my_recycling:sell', function()
    local src = source
    local Player = playerAtContainer(src)
    if not Player then return end
    local amount = exports['qb-inventory']:GetItemCount(src, Config.item)
    if amount > 0 and Player.Functions.RemoveItem(Config.item, amount, false, 'recycling') then
        Player.Functions.AddMoney('cash', amount * Config.price, 'recycling')
        QBCore.Functions.Notify(src, ('You sold %d metal scrap.'):format(amount), 'success')
    end
end)

AddEventHandler('playerDropped', function() nextSearch[source] = nil end)
```

## Add its item

The core only knows the items in `fsx.toml`. Add the item there:

```toml
[items.metalscrap]
label = "Metal scrap"
mass_g = 100
stack_limit = 100
```

The bridge may give an item only if it is on its list. If you have not made this list yet, follow [Let scripts give items](installation.md#let-scripts-give-items). Otherwise add one line to the table that you have:

```toml
[resources.fsx_bridge_qb.budgets.grant_items_per_hour]
metalscrap = 2000 # how many in an hour, for all players together
```

Until then, `AddItem` returns `false`, and the server console says what is missing.

## Start it

1. Add the script to `server.cfg`, after the bridge. `fsx_target` starts before the bridge:

   ```cfg
   ensure fsx_target
   ensure fsx_bridge_qb
   ensure my_recycling
   ```

2. Check the file, then restart the core and the server:

   ```sh
   fsx-server check --config fsx.toml
   ```

3. Go to the green container at the scrapyard in La Puerta, open the third eye with Left Ctrl and choose **Search the container**. **Sell your scrap** shows once you have some.

If something does not work, read the server console first, then [Troubleshooting](troubleshooting.md). `fsx_bridge_qb status` shows how many callbacks, commands and usable items each script has registered. [The checker](moving-a-script.md#check-the-script) finds functions that the bridge does not have:

```sh
python3 tools/check_scripts.py path/to/my_recycling --config path/to/fsx.toml
```

After a change in the script, `ensure my_recycling` in the server console is enough. After a change in `fsx.toml`, restart the core and the server.

## More parts

Each of these goes into the script above.

### Ask the server for something

```lua
-- server.lua
QBCore.Functions.CreateCallback('my_recycling:price', function(source, cb)
    cb(Config.price)
end)
```

```lua
-- client.lua
QBCore.Functions.TriggerCallback('my_recycling:price', function(price)
    QBCore.Functions.Notify(('Scrap sells for $%d.'):format(price))
end)
```

### A command

```lua
-- server.lua
QBCore.Commands.Add('givescrap', 'Give a player metal scrap', {
    { name = 'id', help = 'Player ID' },
    { name = 'amount', help = 'How many' },
}, true, function(source, args)
    local Player = QBCore.Functions.GetPlayer(tonumber(args[1]))
    local amount = tonumber(args[2])
    local given = Player and amount and Player.Functions.AddItem(Config.item, amount)
    QBCore.Functions.Notify(source, given and 'Done.' or 'That did not work.', given and 'success' or 'error')
end, 'admin')
```

`'admin'` is the permission: [Staff](installation.md#staff). Without it, everybody can use the command.

### An item that players use

```lua
-- server.lua
QBCore.Functions.CreateUseableItem('energybar', function(source, item)
    local Player = QBCore.Functions.GetPlayer(source)
    if Player and Player.Functions.RemoveItem(item.name, 1, item.slot) then
        Player.Functions.SetMetaData('hunger', Player.PlayerData.metadata.hunger + 20)
    end
end)
```

In `fsx.toml`, the item names the bridge as its handler:

```toml
[items.energybar]
label = "Energy bar"
mass_g = 60
stack_limit = 20
use = { consume = 0, handler = "fsx_bridge_qb" }
```

`consume` is `0` because the script takes the item itself.

### Only for a job

The job is a group in `fsx.toml`: [Jobs and gangs](moving-a-script.md#jobs-and-gangs). In the options of the target, `job` hides the option from everybody else. A number is the lowest grade:

```lua
local option = { label = 'Open the office', type = 'server', event = 'my_recycling:office', job = { mechanic = 2 } }
```

The server has to check it as well, because a cheater can send the event without the target:

```lua
-- server.lua
RegisterNetEvent('my_recycling:office', function()
    local src = source
    local Player = playerAtContainer(src)
    if not Player then return end
    local job = Player.PlayerData.job
    if job.name ~= 'mechanic' or job.grade.level < 2 or not job.onduty then return end
    QBCore.Functions.Notify(src, 'The office is open.', 'success')
end)
```

### A stash

```lua
-- server.lua
RegisterNetEvent('my_recycling:locker', function()
    local src = source
    local Player = playerAtContainer(src)
    if not Player then return end
    local name = 'recycling_' .. Player.PlayerData.citizenid
    exports['qb-inventory']:OpenInventory(src, name, { label = 'Locker', slots = 20, maxweight = 50000 })
end)
```

With the citizen number in its name, each character has their own stash. For one that everybody shares, use the same name for all. `fsx_inventory` opens stashes of scripts after [one change to its manifest](installation.md#stashes-of-scripts).

### Save something

A number, a text or a small table can stay with the character:

```lua
-- server.lua
local function addToTotal(Player, amount)
    local total = (Player.Functions.GetMetaData('recycled') or 0) + amount
    Player.Functions.SetMetaData('recycled', total)
    return total
end
```

For lists, or for something that belongs to no character, use a table of your own with `oxmysql`: [Database](installation.md#database). Save `PlayerData.citizenid` in it, not the server ID.

### Players who join or leave

```lua
-- server.lua
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    print(('%s is here'):format(Player.PlayerData.citizenid))
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    print(('player %d left the character'):format(src))
end)
```

In client scripts, the events are `QBCore:Client:OnPlayerLoaded` and `QBCore:Client:OnPlayerUnload`. Players who are in the game already when your script starts do not trigger them. `QBCore.Functions.GetQBPlayers()` has those.

## What to keep in mind

| | |
|---|---|
| **The server decides** | A cheater can send any event with any values. Let the client only ask, and check on the server who asks, where they are and whether they may. Never take a price or an amount from the client |
| **Keep the player** | Write `local src = source` in the first line of an event, and use `src` after it |
| **Load the locale file** | `'@qb-core/shared/locale.lua'` as the first line of `server_scripts` lets the events of players run one after the other while a call waits for the core. Without it, a player who sends an event twice can be paid twice |
| **Check the answer** | `AddItem`, `RemoveItem`, `AddMoney` and `RemoveMoney` return `false` when nothing changed, for example because the bag is full or the money is not enough |
| **Take first, then give** | Remove the item or the money, and give the other side only if that returned `true` |
| **Use the functions** | A new value in `Player.PlayerData` changes nothing. Use `AddMoney`, `SetMetaData` and the others |
| **Ask for the player again** | Call `GetPlayer` in each event. An object that you kept from earlier has old values |
| **Nothing that waits at the top of a file** | Put calls that change money, items, jobs or stashes into an event, a command or `CreateThread` |
| **After `restart fsx_bridge_qb`** | Restart your script too, so that it registers its callbacks, commands and items again |

## Do the work of another resource

The bridge answers for keys, fuel, police calls, weather and more when scripts ask for them, and tells your scripts with an event. A fuel script of your own can take the level that other scripts set:

```lua
-- server.lua
AddEventHandler('fsx:setFuel', function(entity, level)
    Entity(entity).state:set('my_fuel', level, true)
end)
```

[Events for your own scripts](other-resources.md#events-for-your-own-scripts) lists all of them.

## Use FSX functions too

A script can call `qb-core` and FSX side by side, for example to show a menu of [fsx_lib](https://github.com/fsx-framework/fsx-lib) or to use something that QBCore does not have. Exports of FSX packages such as `fsx_lib` and `fsx_target` work without more.

For the functions of the core, load its file and say what the script needs:

```lua
-- fxmanifest.lua
server_scripts {
    '@fsx_core/server/sdk.lua',
    '@qb-core/shared/locale.lua',
    'server.lua',
}

fsx_requires { 'economy' }
fsx_grants { 'profile.read', 'money.read' }
```

Then approve the script like the bridge, and restart the core and the server:

```sh
fsx-server resources sync --config fsx.toml --resources server-data/resources --apply --only my_recycling
```

[Scripting](https://github.com/fsx-framework/fsx-core/blob/main/docs/scripting.md) in the guide of the core explains the functions.
