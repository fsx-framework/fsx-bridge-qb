# Configuration

- [Change a setting](#change-a-setting)
- [Settings](#settings)
- [config.lua](#configlua): [money](#money), [characters](#characters), [jobs and gangs](#jobs-and-gangs), [permissions](#permissions), [metadata](#metadata), [items](#items), [searching](#searching), [stashes from client scripts](#stashes-from-client-scripts), [shops](#shops), [vehicles](#vehicles), [database](#database)
- [Limits](#limits), [many changes at once](#many-changes-at-once)
- [Texts](#texts)

## Change a setting

Copy the line you want from [`settings.example.cfg`](../fsx_bridge_qb/settings.example.cfg) into your `settings.cfg` and change the value:

```cfg
setr fsx:fsx_bridge_qb:AllowSetJob "true"
```

Then run `exec settings.cfg` in the server console. The change applies at once.

If a value is wrong, the default stays and the server console names the setting.

## Settings

| Setting | Default | Values | Meaning |
|---|---|---|---|
| `AllowSetJob` | `false` | `true`, `false` | Scripts may change jobs and gangs |
| `OneJob` | `true` | `true`, `false` | A new job or gang from a script replaces the old one. `false`: the player keeps both |
| `DutyFromClients` | `true` | `true`, `false` | Players may go on and off duty with `QBCore:ToggleDuty` |
| `RealIdentifiers` | `true` | `true`, `false` | Scripts get the player's own license, Discord ID and IP address. `false`: scripts get a replacement for the license and nothing for the others |
| `ExploitBan` | `false` | `true`, `false` | `QBCore.Functions.ExploitBan` also bans the player in the core. For this, add `moderation.ban_any` to `fsx_grants` in `fxmanifest.lua` and to `grants` of the bridge in `fsx.toml`. `false`: the player is only kicked |
| `HideHudWhenDown` | `true` | `true`, `false` | Hide `fsx_hud` while the player is down. Scripts show their text in the same place |
| `ClothingFromClients` | `false` | `true`, `false` | Client scripts may open the whole clothing menu of `fsx_appearance` with `qb-clothing:client:openMenu`. A cheater can then change body and clothes for free. Staff can always open it, and so can server scripts that load `@qb-core/shared/locale.lua` or `@oxmysql/lib/MySQL.lua` |
| `BagAge` | `2000` | 250–60,000 ms | When a script reads a bag and the bridge's copy is older than this, the bridge reads the bag again for the next time. New amounts always arrive at once, so this is only about items that moved to another slot |
| `Stash.slots` | `40` | 1–64 | Slots of a stash for which the script sets no size |
| `Stash.weight` | `400000` | 1,000–1,000,000 g | Weight limit of such a stash |
| `StashesFromClients` | `false` | `true`, `false` | Client scripts may open stashes by name: [Stashes from client scripts](#stashes-from-client-scripts) |
| `Shop.distance` | `10` | 2–100 m | How far from the shop a player can buy, and how far from a stash of `ox_inventory` that has a position they can open it |
| `Vehicles.fromClients` | `true` | `true`, `false` | Client scripts may ask the server for vehicles |
| `Vehicles.distance` | `60` | 5–1,000 m | How far from the player such a vehicle may spawn |
| `Vehicles.interval` | `1000` | 0–60,000 ms | Time between two of these vehicles, for each player |
| `Vehicles.most` | `6` | 1–100 | How many of these vehicles each player can have at a time |
| `Vehicles.fuelFromClients` | `true` | `true`, `false` | Client scripts may set the fuel with `SetFuel`, for a vehicle that the player drives or that their game controls |
| `CallbackTimeout` | `15000` | 1,000–60,000 ms | How long a script waits for the answer to a callback |
| `SaveDelay` | `1000` | 0–30,000 ms | The first change of metadata is saved at once. Further changes are saved together after this time |

## config.lua

`config.lua` connects the names in QB scripts with those on your server. Restart the bridge and the scripts after a change. The settings in the table above are in this file too, but only `settings.cfg` changes them.

`Discord` is the invite for scripts that show `QBCore.Config.Server.Discord`.

### Money

```lua
Config.Money = { cash = 'cash', bank = 'bank' }
Config.OwnMoney = { 'crypto' }
```

`Money` has the money type in scripts on the left and the account in `fsx.toml` on the right. The core keeps these amounts with the decimals that `minor_digits` in `fsx.toml` sets, and records every change in its ledger.

`OwnMoney` lists money types without an account in the core. The bridge saves them with the character, with up to 8 decimals. They are not in the ledger, and only scripts can see them. Add the name of any other money type that your scripts use.

`MinorUnits` has as many zeros as `minor_digits` in `fsx.toml` says: 100 for 2, 1 for 0. `Reason` is the reason in the ledger when a script gives none.

### Characters

| | |
|---|---|
| `Numbers` | The numbers of `[identity.numbers]` that scripts see as `citizenid`, `phone` and `account`. Without a citizen number, `citizenid` is the ID of the character |
| `Gender` | The number that scripts read as `charinfo.gender` |
| `IdentifierPrefix` | The start of the replacement for a license, when `RealIdentifiers` is off |

### Jobs and gangs

| | |
|---|---|
| `JobType`, `GangType` | The `type` of the groups in `fsx.toml` that are jobs and gangs |
| `NoJob`, `NoGang` | What scripts read for a player without a job or gang |
| `JobTypes` | The type of a job for scripts, such as `police = 'leo'` |

`SetJob` and `SetGang` do nothing until `AllowSetJob` is on. After that, every script that uses the bridge can change any job, so turn it on only if you need it. The bridge needs the right `groups.manage_any` for it.

If a script names a grade that the job does not have in `fsx.toml`, the player gets the lowest grade, as in QB. The console names the script, the job and the grade.

Scripts can add jobs and gangs while the server runs, with `AddJob` and `AddGang`. `SetJob` and `SetGang` work with them at once, and the bridge remembers which character has them. The script has to add them again after each start of the server. The core pays no salary for such a job, and it has no account. To get both, add the lines that `fsx_bridge_qb setup` writes to `fsx.toml`. Players who have the job or gang then get it in the core too.

### Permissions

```lua
Config.Permissions = {
    god = 'fsx_bridge_qb.god',
    admin = 'fsx_bridge_qb.admin',
    mod = 'fsx_bridge_qb.mod',
}
```

The permission in scripts is on the left, the ACE it needs in `server.cfg` on the right. [Staff](installation.md#staff) has the lines to add. The ACE `qbcore.<permission>` works too.

`AddPermission` and `RemovePermission` are off by default, because with them any script can give staff permissions. If your admin menu needs them, add these lines to `server.cfg`:

```cfg
add_ace resource.fsx_bridge_qb command.add_principal allow
add_ace resource.fsx_bridge_qb command.remove_principal allow
add_ace qbcore.god fsx_bridge_qb.god allow
add_ace qbcore.admin fsx_bridge_qb.admin allow
add_ace qbcore.mod fsx_bridge_qb.mod allow
add_principal qbcore.god qbcore.admin
add_principal qbcore.admin qbcore.mod
```

The player keeps the permission until they leave, as in QB.

### Metadata

`Metadata` has the values of a new character. These come from the core instead:

| Metadata | From |
|---|---|
| `hunger`, `thirst`, `stress` | The needs in `[status]`, by `MetaStatus` |
| `isdead`, `inlaststand` | The state of the player, by `MetaState` |
| `armor` | The armor that the core has saved |
| `licences` | `[licenses]`, by `Licences`. Other licences keep the value that a script sets |

The bridge saves everything else for each character.

### Items

| | |
|---|---|
| `MoneyItems` | Money that scripts for `ox_inventory` use like an item: `money = 'cash'`. If `fsx.toml` has an item with this name, the item is used |
| `ItemNames` | Items that have another name in `fsx.toml`: `['name in scripts'] = 'name in fsx.toml'` |
| `ItemImage`, `PictureFolder` | The file name and folder of item pictures. `%s` is the name of the item in `fsx.toml`. A [picture folder of your own](other-resources.md#item-pictures) comes first |
| `ItemExports` | Items that call a function of a script, see below |

`QBCore.Shared.Items` has the items of `fsx.toml`. An item that scripts use needs `use.handler`: [Items that scripts use](installation.md#items-that-scripts-use).

With `ox_inventory`, the function of an item is in `data/items.lua`. Here it is in `ItemExports`:

```lua
Config.ItemExports = {
    radio = { client = 'my_radio.useRadio' },
    medikit = { server = 'my_medic.medikit', consume = 1 },
}
```

`client` is a function in a client script, `server` one in a server script, both as `resource.function`. `consume` is how many the bridge takes after a use. In `fsx.toml`, the item needs the bridge as its handler: [Items that scripts use](installation.md#items-that-scripts-use).

### Searching

`SearchGroups` lists the groups that may search any player with `openInventory('player', id)`, with their lowest grade. Everybody else can search only players who have their hands up or are down. The other player has to be within 3 m.

### Stashes from client scripts

Older scripts open a stash from the client:

```lua
TriggerServerEvent('inventory:server:OpenInventory', 'stash', 'locker_1', { maxweight = 100000, slots = 20 })
```

Here the player's game decides which stash opens. The bridge ignores this until `StashesFromClients` is on. With it on, a cheater can open any stash whose name they know, for example the evidence of the police. It is safer to [change the script](moving-a-script.md#what-to-change).

| Type | With `StashesFromClients` on |
|---|---|
| `stash` | Opens. An existing stash keeps its size. Each character can make 20 new ones this way until the bridge restarts |
| `trunk`, `glovebox` | Opens near the vehicle with this plate |
| `shop` | Opens if a server script made it with `CreateShop` |
| `otherplayer` | Opens for the players in [Searching](#searching) |

The callback `qb-inventory:server:GetStashItems` needs the setting too.

### Shops

`Shop.moneyTypes` lists what players can pay with in shops that scripts open. Each has to be in `Money`.

### Vehicles

`SharedVehicles` fills `QBCore.Shared.Vehicles`, for scripts that sell vehicles or show their names:

```lua
Config.SharedVehicles = {
    sultan = { name = 'Sultan', brand = 'Karin', price = 15000, category = 'sedans' },
}
```

`Garages` is for scripts whose garages have other names than those in `[vehicles]` of `fsx.toml`:

```lua
Config.Garages = { pillboxgarage = 'pillbox', default = 'legion' }
```

`default` is the garage for every name that `fsx.toml` does not have. Without it, the bridge picks a garage from the list in `fsx.toml`. The script still reads the name it has set.

You can also add the names of the scripts to `fsx.toml`. When a script has parked a vehicle in a garage that is missing there, `fsx_bridge_qb setup` writes the name into `setup/generated.toml`. Add it to `garages` in `[vehicles]`, then restart the core and the server. The list can have 64 names.

`SharedLocations` fills `QBCore.Shared.Locations`. `BareArms` lists the arms of the online characters that count as bare hands for `IsWearingGloves`.

`CoreVersion` is the answer of `GetCoreVersion`.

### Database

`Database` is the folder of the real `oxmysql`: [Database](installation.md#database). `false` turns the database part of the bridge off, and scripts use `oxmysql` directly. For this, also delete the `provide` lines for `oxmysql`, `mysql-async` and `ghmattimysql` in `fxmanifest.lua`.

## Limits

Money has no limit by default. You can set limits in `fsx.toml`, under `[resources.fsx_bridge_qb.budgets]`. The bridge has to be in this file for it, as after [Let scripts give items](installation.md#let-scripts-give-items). The limits apply to all scripts and players together:

| | |
|---|---|
| `pay_per_call` | Optional. The most that one payment can be, in cents |
| `pay_per_hour` | Optional. The most that all payments in an hour can be, in cents |
| `grant_items_per_hour` | The items that scripts may give, and how many of each in an hour |
| `vehicles_per_hour` | The vehicles that scripts may add, and how many of each in an hour. `"*"` stands for all models |

`clearing_floor` under `[economy]` is optional too. It limits the money on the whole server: with `"-500000000"`, scripts and the core can create 5,000,000 in total.

When a limit is reached, the function returns `false` and the console names it. While money has a limit here, payments are not [quick calls](installation.md#quick-calls).

Each player can send 60 callbacks at once, and 30 a second after that.

### Many changes at once

The core makes 20 changes for one player at once, and 10 a second after that. If a script gives 50 single items in a loop, the player gets all of them, but the last ones arrive about 3 seconds later. QB has no such limit, so raise it for QB scripts in `fsx.toml`, then restart the core:

```toml
[limits]
actor_mutations_per_s = 100
actor_mutation_burst = 400
```

## Texts

The texts of the bridge are in `locales/en.lua`. For another language, copy the file, for example to `locales/de.lua`, translate it, and set `setr fsx_locale "de"`. The texts of a script are in the script.
