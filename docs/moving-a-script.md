# Moving a script

- [Check the script](#check-the-script)
- [Install it](#install-it)
- [Add its items](#add-its-items)
- [Jobs and gangs](#jobs-and-gangs)
- [SQL](#sql)
- [What to change](#what-to-change)
- [Escrowed scripts](#escrowed-scripts)

To write a new script instead, read [Custom scripts](custom-scripts.md).

## Check the script

`tools/check_scripts.py` reads a script and lists what it uses. It changes nothing. It needs Python 3.11 or newer:

```sh
python3 tools/check_scripts.py path/to/qb-scrapyard --config path/to/fsx.toml
```

| Result | Meaning |
|---|---|
| `ready` | The bridge answers every call it found |
| `check` | The bridge answers some calls only in part, or the script reads `source` too late. The list has the details |
| `needs changes` | The script uses something that the bridge does not have |

Below the result are the calls to look at, the items that are not in your `fsx.toml`, and the other resources that the script needs. To check many scripts, give it their folder and add `--brief` for one line each.

The checker looks for the names of functions and events. It cannot see calls that a script puts together while it runs, and it cannot read escrowed files.

## Install it

1. Copy the script into `resources`.
2. Install the resources it needs, such as `PolyZone` or `oxmysql`. If it uses `qb-target`, start `fsx_target` before the bridge.
3. Add the script to `server.cfg` after `fsx_bridge_qb`.

`'@qb-core/shared/locale.lua'` and `dependency 'qb-core'` in its `fxmanifest.lua` work as they are.

If the checker says "loses the player after a call that waits", add `'@qb-core/shared/locale.lua'` as the first line of `server_scripts` in the script's `fxmanifest.lua`. Without it, a player can pay and get nothing. [Quick calls](installation.md#quick-calls) prevent this too, but only for the calls that they answer at once.

A script with `dependency 'ox_inventory'` needs one more line in `fsx_bridge_qb/fxmanifest.lua`:

```lua
provide 'ox_inventory'
```

Add it only when a script needs it. Some scripts check whether `ox_inventory` is there, and then behave differently.

## Add its items

Items are in `fsx.toml`, not in `qb-core/shared/items.lua`. Add each item of the script:

```toml
[items.cryptostick]
label = "Crypto stick"
mass_g = 50
stack_limit = 1
unique = true
```

| QB | FSX |
|---|---|
| `weight` | `mass_g`, in grams |
| `unique = true` | `unique = true` and `stack_limit = 1` |
| `useable = true` | [`use.handler`](installation.md#items-that-scripts-use) |
| `info` | Kept for `unique` items, up to 1 KiB for each item |

A name that starts with a number gets `i_` in front of it in `fsx.toml`: `9mm_ammo` becomes `i_9mm_ammo`. Scripts still use `9mm_ammo`.

If your server has the item under another name, set it in [`ItemNames`](configuration.md#items). The script stays as it is.

With many items, copy your old `items.lua` into the bridge and let it [write the lines](installation.md#your-qb-items-jobs-and-vehicles).

Then [let scripts give them](installation.md#let-scripts-give-items).

## Jobs and gangs

Jobs and gangs are groups in `fsx.toml`:

```toml
[groups.mechanic]
label = "Mechanic"
type = "job"

[groups.mechanic.grades]
"0" = "Trainee"
"1" = "Mechanic"
```

Scripts also read the type of a job, such as `leo`, `ems` or `mechanic`. Set it in [`JobTypes`](configuration.md#jobs-and-gangs).

## SQL

If a script has its own SQL tables, [set up the database](installation.md#database) and import the `.sql` file of the script. The `citizenid` in these tables is the citizen number of the character. Scripts can also read and change `players` and `player_vehicles`: [Database](installation.md#database).

Without the database part of the bridge, a script can still read players who are online with `QBCore.Functions.GetPlayerByCitizenId`.

## What to change

| The script does this | Change it to |
|---|---|
| `TriggerServerEvent('QBCore:Server:AddItem', …)` in a client script | An event of the script. Its server part checks the player and calls `Player.Functions.AddItem` |
| `TriggerServerEvent('inventory:server:OpenInventory', 'stash', …)` in a client script | An event of the script. Its server part checks the player and calls `exports['qb-inventory']:OpenInventory(source, name, { slots = 20, maxweight = 100000 })` |
| `Player.PlayerData.money.cash = 100` | `Player.Functions.SetMoney('cash', 100)` |
| Gives items to a player who is offline | Give them when the player is online. Money, jobs, gangs and metadata of offline players work with the [database](installation.md#database) |

Without [quick calls](installation.md#quick-calls), functions that change money, items or jobs wait for the core. Waiting works in events, commands, callbacks and threads, but not at the top of a file. Put such calls into `CreateThread`.

## Escrowed scripts

Escrowed scripts work if they use only what is in [Compatibility](compatibility.md) and [Other QB resources](other-resources.md).
