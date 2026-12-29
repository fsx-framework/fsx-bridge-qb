# Troubleshooting

Look at the server console first. Messages of the bridge start with `[fsx_bridge_qb]`, and most of them appear only once. `fsx_bridge_qb status` shows how much each script has registered.

- [Starting](#starting)
- [Items and money](#items-and-money)
- [Database](#database)
- [Jobs and commands](#jobs-and-commands)
- [Stashes and shops](#stashes-and-shops)
- [Vehicles](#vehicles)
- [Menus and targets](#menus-and-targets)
- [Callbacks and events](#callbacks-and-events)

## Starting

| Problem | What to do |
|---|---|
| "No such export GetCoreObject in resource qb-core" | Start `fsx_bridge_qb` before the script |
| The bridge stops when another resource starts, or "a folder of that name is on this server" | [Remove the folder, or keep your own](installation.md#before-you-start) |
| "Could not find dependency ..." with the name of a QB resource | Add [an empty resource with that name](other-resources.md#what-the-bridge-answers-for) |
| `QBCore.Shared.Items` is empty | The bridge is not approved, or the core is not connected. See [Install](installation.md#install) |
| "... is not allowed yet: approve the access of fsx_bridge_qb" | [Approve the bridge](installation.md#install), then restart the core |
| "attempt to index a nil value" when a script starts, right after you added an item or a job | Restart the server once more. See step 5 of [Install](installation.md#install) |
| Scripts stop working after `restart fsx_bridge_qb` | Restart the scripts too. They have to register their callbacks, commands and items again |
| `fsx-server check`: "resources.fsx_bridge_qb is in both this file and the resource_policy file" | Delete the tables of the bridge from `resources.approved.toml` |

## Items and money

| Problem | What to do |
|---|---|
| "... uses the item "...", which is not in fsx.toml." | [Add the item](moving-a-script.md#add-its-items), or set its other name in [`ItemNames`](configuration.md#items) |
| "scripts may not give "..." yet." | [Let scripts give it](installation.md#let-scripts-give-items) |
| ""..." of ... cannot be used yet." | [Set the bridge as the handler of the item](installation.md#items-that-scripts-use) |
| "... weapons of fsx.toml cannot be used yet." | [Set the bridge as the handler of the weapons](installation.md#weapons) |
| Nothing happens when a player uses an item | The script may leave this to `ox_inventory`. Add the function of the item to [`ItemExports`](configuration.md#items) |
| A payment or fine above the balance takes nothing | An account in the core stops at 0, while the bank in QB can go down to -5,000. To allow it, set `allow_negative` and `floor` for the account in `fsx.toml` |
| Two items are gone after one use | The bridge and the script both take one. Remove `consume` from the item in [`ItemExports`](configuration.md#items) |
| "... gives "..." with details." | Only `unique` items keep details. Set `unique = true` and `stack_limit = 1` in `fsx.toml` |
| "the hourly limit of fsx_bridge_qb is used up", "a limit in fsx.toml is used up" | Raise the [limit](configuration.md#limits), or look for a script that gives too much |
| "... changes more at once than the core allows, so it has to wait." | The bridge tries for 15 seconds, and then the call returns `false`. [Raise the rates](configuration.md#many-changes-at-once) |
| A script takes money and gives nothing, or an event does not reach the player | The script reads `source` after a call that waits. The checker finds such scripts. Turn on [quick calls](installation.md#quick-calls) for items, or add `'@qb-core/shared/locale.lua'` as the first line of `server_scripts` in the script, or ask its author to add `local src = source` at the start of the event |
| A script pays twice when its event arrives many times at once | Turn on [quick calls](installation.md#quick-calls), or add `'@qb-core/shared/locale.lua'` as the first line of `server_scripts`. The script then handles the events of a player one after the other |
| Amounts are 100 times too large or too small | Set `MinorUnits` in [config.lua](configuration.md#money) |
| "... calls ... where it cannot wait." | The script calls it at the top of a file. Put the call into `CreateThread` |

## Database

| Problem | What to do |
|---|---|
| "oxmysql has its own name" | Rename its folder, then restart the server: [Database](installation.md#database) |
| "there is no database" | Start `oxmysql_db` before the bridge |
| "... changes ... in the table player_vehicles, which the core did not take." | The core refused the change, and the old value is back in the table. If a right is missing or a limit is used up, another message says so. The model of a vehicle cannot change, and a new owner must be a character |
| "the database refused a query of the bridge" | One of the bridge's tables probably comes from an old version of QB. Compare its columns with the message |

## Jobs and commands

| Problem | What to do |
|---|---|
| "... wants to change a job or gang" | Turn on [`AllowSetJob`](configuration.md#jobs-and-gangs) |
| "fsx.toml has no licence ..." | [Add the licence](installation.md#licences) |
| "... has no grade ... in fsx.toml" | Add the grade to the group in `fsx.toml`, or change it in the settings of the script |
| "fsx.toml has no job ..." | Add the job. If it is in your old `jobs.lua`, [the bridge writes the lines](installation.md#your-qb-items-jobs-and-vehicles) |
| `PlayerData.job.type` is `none` | Add the job to [`JobTypes`](configuration.md#jobs-and-gangs) |
| A player may not use a command | Give them the ACE of its [permission](configuration.md#permissions) |
| "server.cfg does not let fsx_bridge_qb use add_principal" | Add the lines for [`AddPermission`](configuration.md#permissions) |
| "/... of ... was not added" | The name of a command is one word of up to 32 letters. Change it in the script |

## Stashes and shops

| Problem | What to do |
|---|---|
| A player reads "That is not open to you here.", or the console "a script opens a stash, but fsx_inventory may not" | [Let `fsx_inventory` open the stashes](installation.md#stashes-of-scripts) |
| "the stash "..." was not made: LIMIT_EXCEEDED." | Raise `stash_limit`: [Stashes of scripts](installation.md#stashes-of-scripts) |
| "... uses the stash "...", which no script has made." | The script calls `AddItem` or `RemoveItem` before `CreateInventory` or `OpenInventory`. If another script makes the stash, start that one first |
| "... makes the stash "..." with ... slots" | A stash can have 64 slots and 1,000 kg, so this one is smaller than the script wants. Lower the numbers in the settings of the script, or use more than one stash |
| A stash keeps its old size | It holds more than the new size allows. The size changes when the items fit |
| "a client script opens the stash "...", which is off" | Change the script, or turn on [`StashesFromClients`](configuration.md#stashes-from-client-scripts) |
| "the shop "..." of ... leaves out what fsx.toml does not have" | [Add the items](moving-a-script.md#add-its-items), or set their other names in [`ItemNames`](configuration.md#items) |
| "a client script asks for the shop "..."" | Nothing if the shop opens. If it does not, [change the script](moving-a-script.md#what-to-change) |
| A player cannot be searched | Stand close to them. They must have their hands up or be down, or you need a group in [`SearchGroups`](configuration.md#searching) |

## Vehicles

| Problem | What to do |
|---|---|
| "Scripts park vehicles in garages that fsx.toml does not have" | Add the names that `fsx_bridge_qb setup` writes, or set [`Garages`](configuration.md#vehicles) |
| "... gives somebody the vehicle "...", which the core does not take now" | The vehicle is not lost. It is in the table, and the bridge tries again every minute. With `BUDGET_EXCEEDED`, raise `vehicles_per_hour`: [Database](installation.md#database) |
| "... gives somebody the vehicle "...", which the core did not take: FORBIDDEN" | Add `vehicles_per_hour`: [Database](installation.md#database) |
| The trunk of a job vehicle does not open | Stand at the back of the vehicle, which must be unlocked. The bridge must be in the [stashes of `fsx_inventory`](installation.md#stashes-of-scripts) |
| A player has no key for the vehicle of a job, or its trunk is empty | New versions of `qb-vehiclekeys` read the number plate too early and give the key for the old plate. Remove that resource. The bridge then gives the keys |
| "a client script asked for a vehicle, which is off" | Turn on [`Vehicles.fromClients`](configuration.md#settings) |

## Menus and targets

| Problem | What to do |
|---|---|
| "a script uses qb-target. Start fsx_target, or qb-target before the bridge." | Add `ensure fsx_target` before `ensure fsx_bridge_qb` |
| Options of a script do not show | `qb-target` and `fsx_target` are both running. Keep one of them. For a script that uses `ox_target`, add [one line](compatibility.md#qb-target) to `settings.cfg` |
| "a client script asks for the whole clothing menu, which is off" | Turn on [`ClothingFromClients`](configuration.md#settings) |
| A menu first shows as a line of text | The script opened it without the mouse. Press the key in the text to choose |
| Colors or HTML of a script are missing | Menus, forms and messages show plain text |

## Callbacks and events

| Problem | What to do |
|---|---|
| "no script on the server answers the callback "..."" | The script with this callback is not running, or it stopped with an error when it started |
| "the callback "..." has to wait" | Call it in a thread, or give it a function for the answer |
| "a player's game sent ..., which the bridge does not take." | With this event, players could give themselves items or money. [Change the script](moving-a-script.md#what-to-change) |
