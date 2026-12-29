# Installation

- [Before you start](#before-you-start)
- [Install](#install)
- [Quick calls](#quick-calls)
- [Database](#database)
- [Your QB items, jobs and vehicles](#your-qb-items-jobs-and-vehicles)
- [Staff](#staff)
- [Let scripts give items](#let-scripts-give-items)
- [Items that scripts use](#items-that-scripts-use)
- [Licences](#licences)
- [Weapons](#weapons)
- [Stashes of scripts](#stashes-of-scripts)
- [Check that it works](#check-that-it-works)
- [Leave parts out](#leave-parts-out)
- [Update](#update)
- [Remove](#remove)

## Before you start

| You need | |
|---|---|
| [FSX Core](https://github.com/fsx-framework/fsx-core) | 1.2 or newer, with the modules `identity`, `groups`, `economy`, `inventory`, `status` and `vehicles` |
| [fsx_lib](https://github.com/fsx-framework/fsx-lib) | 0.2.0 or newer |
| [fsx_inventory](https://github.com/fsx-framework/fsx-inventory) | 0.2.0 or newer |
| [fsx_target](https://github.com/fsx-framework/fsx-target) | 0.2.0 or newer, only for scripts that use `qb-target` |
| [oxmysql](https://github.com/overextended/oxmysql) with MySQL or MariaDB | Only if one of your scripts uses a database |
| FXServer | The build FSX Core needs, with OneSync enabled |

`fsx.toml` needs this line, so that you can approve the bridge:

```toml
resource_policy = "resources.approved.toml"
```

Remove `qb-core`, `qb-inventory`, `ox_inventory` and `qb-multicharacter` from the server.

The bridge also replaces `qb-menu`, `qb-input`, `progressbar` and `qb-target`. Remove their folders too, because FXServer stops the bridge when one of them starts. To keep one of them, delete its `provide` line in `fsx_bridge_qb/fxmanifest.lua` and start that resource after the bridge.

The bridge does not import characters, money or vehicles from a QB server. Use a new, empty database.

## Install

1. Copy the `fsx_bridge_qb` folder into your server's `resources`. Keep the folder name.

2. Add it to `server.cfg`, after the FSX packages and before your scripts:

   ```cfg
   ensure fsx_core
   ensure fsx_lib
   set fsx_presentation fsx_lib
   ensure fsx_inventory
   ensure fsx_bridge_qb

   ensure my_qb_script
   ```

3. Approve the bridge:

   ```sh
   fsx-server resources sync --config fsx.toml --resources server-data/resources --apply --only fsx_bridge_qb
   ```

4. Check the file, then restart the core and the server:

   ```sh
   fsx-server check --config fsx.toml
   ```

5. The server console now says that the items and groups are new to scripts. Restart the server once more. The bridge keeps a copy of them in its `setup` folder, because many scripts read them while they start. The same message appears after you change items or groups in `fsx.toml`.

Scripts can now read players, move money and take items.

## Quick calls

In QB, `AddMoney` and `AddItem` are finished when they return, and many scripts rely on that. If such a call has to wait, the script can lose `source` or run the same event twice, and a player pays twice or gets nothing.

FSX Core answers these calls at once and saves the change right after. For items it needs to know what is in the bags. Add this to the tables in your `fsx.toml`, then restart the core and the server:

```toml
[adapter]
client_fields = ["inventory"] # and the ones you have

[resources.fsx_core]
grants = ["inventory.read"] # and the ones you have
```

| | |
|---|---|
| Quick | Money, items and item details of players who are online |
| Still waits | Jobs and gangs, stashes, players who are offline, giving an item into a certain slot, and payments while the bridge has a [limit for them](configuration.md#limits) |

If FXServer crashes or the machine loses power, changes of the last moment can be lost. [Quick calls](https://github.com/fsx-framework/fsx-core/blob/main/docs/scripting.md#quick-calls) in the guide of the core has the details.

## Database

Many QB scripts read the tables `players` and `player_vehicles` with their own SQL. The bridge keeps both up to date, and passes what a script changes in them on to the core. For this it has to take the place of `oxmysql`:

1. Rename the folder `oxmysql` to `oxmysql_db`.
2. Start it before the bridge. Nothing else may have the name `oxmysql`:

   ```cfg
   set mysql_connection_string "mysql://user:password@localhost/database"
   ensure oxmysql_db
   ensure fsx_bridge_qb
   ```

3. Restart the whole server. The `restart` command does not notice that a folder has a new name.

Scripts keep `@oxmysql/lib/MySQL.lua` and `exports.oxmysql`. The bridge answers for `mysql-async` and `ghmattimysql` as well.

Import the `.sql` file of each script as usual, but leave out the tables `players`, `player_vehicles`, `inventories` and `bans`. The bridge creates those.

| Table | |
|---|---|
| `players` | One row for each character that has played since you installed the bridge |
| `player_vehicles` | The vehicles of these characters. Columns such as finance, distance and status belong to the scripts |
| `inventories` | The contents of stashes, trunks and glove boxes. What a script writes here changes them |
| `bans` | A row with the `license` of a player keeps them out until it expires |
| `bridge_players`, `bridge_vehicles` | For the bridge itself. Do not change them |

Through these tables a script can change the money, job, gang, metadata and bag of a character, and everything about a vehicle except its model. Names, numbers and new characters come from your character script. When the core refuses a change, the bridge puts the old value back and names the script in the server console. If the change was part of a transaction, the whole transaction is undone.

Scripts can also add vehicles. Set how many in an hour in `fsx.toml`. The bridge has to be in this file for it, as after [Let scripts give items](#let-scripts-give-items):

```toml
[resources.fsx_bridge_qb.budgets.vehicles_per_hour]
"*" = 200
```

## Your QB items, jobs and vehicles

Copy the files you have from `qb-core/shared` into `fsx_bridge_qb/setup/shared`: `items.lua`, `jobs.lua`, `gangs.lua`, `vehicles.lua`, `weapons.lua` and `locations.lua`. Restart the server. Scripts then find the same names, prices and pictures as before.

Items, jobs and gangs must also be in `fsx.toml`. `fsx_bridge_qb setup` writes the lines for the missing ones into `setup/generated.toml`: [Let scripts give items](#let-scripts-give-items).

A bag holds 30 kg in `fsx_inventory` and 120 kg in QB, and some scripts have items heavier than 30 kg. To get the QB size, add this to `server.cfg` before `ensure fsx_inventory`:

```cfg
setr fsx:fsx_inventory:bag.mass "120"
```

## Staff

Staff roles are in `fsx.toml` under `[staff.<role>]`. They need `"moderation.read"` in `grants` of `[resources.fsx_core]`. In `server.cfg`, give each role its permission in scripts:

```cfg
add_ace fsx.staff.owner fsx_bridge_qb.god allow
add_ace fsx.staff.admin fsx_bridge_qb.admin allow
add_ace fsx.staff.mod fsx_bridge_qb.mod allow

# Each role may do what the next one may.
add_principal fsx.staff.owner fsx.staff.admin
add_principal fsx.staff.admin fsx.staff.mod
```

Replace `owner`, `admin` and `mod` with your own role names. `QBCore.Functions.HasPermission` and `QBCore.Commands.Add` use these permissions. More in [Permissions](configuration.md#permissions).

The bridge has these commands of `qb-core`. It leaves out a command that another resource already has:

| Command | Permission | What it does |
|---|---|---|
| `/setjob <id> <job> <grade>`, `/setgang <id> <gang> <grade>` | `admin` | Changes a player's job or gang. Needs [`AllowSetJob`](configuration.md#jobs-and-gangs) |
| `/givemoney <id> <type> <amount>`, `/setmoney <id> <type> <amount>` | `admin` | Gives a player money, or sets the amount |
| `/addpermission <id> <permission>`, `/removepermission <id> <permission>` | `god` | Changes what a player may do, until they leave. Needs [lines in `server.cfg`](configuration.md#permissions) |
| `/car <model>` | `admin` | Spawns a vehicle with a full tank and keys. The vehicle you sit in is deleted |
| `/dv` | `admin` | Deletes the vehicle you sit in. On foot, it deletes all vehicles within 5 m |
| `/dvall`, `/dvp`, `/dvo` | `admin` | Deletes all vehicles, all peds or all objects on the server |
| `/tp <id>`, `/tp <place>`, `/tp <x> <y> <z>` | `admin` | Takes you to a player, a place of `QBCore.Shared.Locations` or coordinates |
| `/tpm` | `admin` | Takes you to your waypoint |
| `/ooc <message>` | Everybody | Sends a message to players within 20 m, and to all players with the permission `admin`. `QBCore.Functions.ToggleOptin` turns that off for one of them |
| `/me <message>` | Everybody | Shows a text over your head for 5 seconds, to players within 20 m |
| `/job`, `/gang` | Everybody | Shows your own job or gang |

## Let scripts give items

In the core, a resource can give only the items on its list, each up to an hourly limit. The bridge writes this list for you:

1. Type this in the console of the running server:

   ```text
   fsx_bridge_qb setup
   ```

   It writes `fsx_bridge_qb/setup/generated.toml` with every item of your `fsx.toml`. The limit is 2,000 an hour for each item, and 100 for `unique` items.

2. Read the file. Delete items that no script gives, and change the limits if you want.
3. Copy the text to the end of `fsx.toml`. It replaces the tables that start with `[resources.fsx_bridge_qb`, if you have them. Keep your own lines for `vehicles_per_hour`, `pay_per_call` and `pay_per_hour`, because the file does not have them.
4. Delete the tables that start with `[resources.fsx_bridge_qb` from `resources.approved.toml`. The bridge may be in one of the two files only.
5. Run `fsx-server check --config fsx.toml`, then restart the core and the server.

Repeat this when you add items.

## Items that scripts use

An item that a script registers with `CreateUseableItem` needs the bridge as its handler in `fsx.toml`. Type `fsx_bridge_qb setup` while the script is running. `generated.toml` then has the lines for each of these items:

```toml
[items."lockpick".use]
consume = 0
handler = "fsx_bridge_qb"
```

Copy them to `fsx.toml`, then restart the core and the server. If an item already has a `use`, the file shows it as a comment. Change it in the table of the item:

```toml
[items.lockpick]
label = "Lockpick"
mass_g = 300
stack_limit = 10
use = { consume = 0, handler = "fsx_bridge_qb" }
```

`consume` is `0` because the script takes the item itself, with `RemoveItem`.

An item has only one `use`. With a handler, the core no longer applies hunger, thirst or armor effects of the item. The script does that.

## Licences

Scripts give and take the licences `driver`, `weapon` and `business`. The core knows a licence when it is in `fsx.toml`:

```toml
[licenses.weapon]
label = "Weapon licence"
```

`fsx_bridge_qb setup` writes these lines for licences that a script gave and `fsx.toml` does not have. Without them, only QB scripts know who has the licence. A licence that is suspended or has expired does not count.

## Weapons

`qb-weapons` expects the inventory to tell it which weapon a player uses. The bridge does this for every weapon that has the bridge as its handler. Start `qb-weapons`, type `fsx_bridge_qb setup` and copy the lines, as with [items](#items-that-scripts-use). Ammunition and attachments need the same lines.

When a weapon leaves the bag, the player no longer holds it.

## Stashes of scripts

Scripts open stashes with `exports['qb-inventory']:OpenInventory` or `exports.ox_inventory:RegisterStash`. `fsx_inventory` opens them once its `fxmanifest.lua` names the bridge. Add it to the list:

```lua
fsx_stashes { 'pier_locker', '@fsx_inventory', '@fsx_bridge_qb' }
```

Then approve `fsx_inventory` again, and restart the core and the server.

| | |
|---|---|
| **Size** | A stash can have 64 slots and 1,000 kg. A script that asks for more gets this size, and the console names the script |
| **Number** | All scripts together can have 64 stashes unless `stash_limit` in `fsx.toml` allows more. `generated.toml` sets it to 4,096, the maximum |
| **Items from scripts** | Scripts can add and remove items at any time, also when no player is near: `AddItem('police_evidence', 'water', 2)`. These items count towards the same hourly limit as items for players |
| **Vehicles of players** | `trunk-ABC123` and `glovebox-ABC123` are the trunk and glove box of the vehicle with this plate |
| **Vehicles of jobs** | For a vehicle that the core does not know, the bridge makes a stash. Players open it at the back of the vehicle with the inventory key. With more than 1,000 of these stashes, the bridge empties and removes the oldest whose vehicle is gone |

## Check that it works

1. Type `fsx_bridge_qb status` in the server console. It shows how many items and groups the bridge knows, and how many callbacks, commands and usable items each script has registered.
2. Join, choose a character and use one of your scripts.
3. Look at the server console. When a script asks for something it cannot get, the bridge says so once. [Troubleshooting](troubleshooting.md) explains the messages.

## Leave parts out

If no script needs a right, remove it from `grants` in `fsx.toml`. Before you have the bridge in `fsx.toml`, remove it from `fsx_grants` in `fxmanifest.lua` and approve the bridge again.

| Without | Remove |
|---|---|
| Changing jobs and gangs | `groups.manage_any` |
| Paying players | `money.pay` |
| Giving items | `inventory.grant` |
| Stashes of scripts | `stash.manage` |
| Scripts that read, fill or empty stashes and trunks | `inventory.read_container`, `inventory.grant_container`, `inventory.take_container` |
| `metadata.licences` from the core | `licenses.read` |
| Setting hunger, thirst and stress | `status.adjust` |
| Giving and taking licences | `licenses.issue`, `licenses.manage` |
| Money of offline characters, and of jobs and gangs | `money.pay_any`, `money.charge_any`, `money.read_any` |
| New vehicles from scripts | `vehicle.register_any` |

## Update

1. Read the [changelog](../CHANGELOG.md).
2. Note what you changed in `config.lua` and `fxmanifest.lua`, and keep your files in `setup/shared`.
3. Replace the folder and make those changes again. `settings.cfg` and `fsx.toml` stay as they are.
4. If the bridge is in `resources.approved.toml`, approve it again. If it is in `fsx.toml`, run `fsx_bridge_qb setup` and compare `grants` with yours.
5. Restart the core and the server.

## Remove

1. Remove the scripts that need the bridge, its `ensure` line and its folder.
2. Remove `@fsx_bridge_qb` from `fsx_stashes` in the `fxmanifest.lua` of `fsx_inventory`, and approve `fsx_inventory` again.
3. In `fsx.toml` and `resources.approved.toml`, delete the tables that start with `[resources.fsx_bridge_qb`, and each `use` with `handler = "fsx_bridge_qb"`.
4. Rename `oxmysql_db` back to `oxmysql` if you still need it.
5. Restart the core and the server.

Money, items, jobs and saved metadata stay in the core.
