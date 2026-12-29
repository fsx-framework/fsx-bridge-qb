# Other QB resources

QB scripts also call resources other than `qb-core`, for example for keys, fuel, police or weather. The bridge answers for the resources below as long as they are not running.

- [What the bridge answers for](#what-the-bridge-answers-for)
- [Item pictures](#item-pictures)
- [Events for your own scripts](#events-for-your-own-scripts)
- [What you still install](#what-you-still-install)

## What the bridge answers for

| Resource | What scripts get |
|---|---|
| `qb-vehiclekeys` | `GiveKeys`, `RemoveKeys` and `HasKeys`. Players also get keys for vehicles that a script spawns for them. For a vehicle that belongs to another character, only a server script or somebody with the key can give it |
| `LegacyFuel`, `qb-fuel`, `ps-fuel`, `lj-fuel`, `cdn-fuel` | `GetFuel` and `SetFuel` |
| `qb-banking`, `qb-management` | The accounts of jobs and gangs: `AddMoney`, `RemoveMoney` and `GetAccount`, and `GetAccountBalance` of `qb-banking`. The group needs `account = true` in `fsx.toml` |
| `qb-policejob` | The number of officers on duty, `IsHandcuffed`, and police calls. Officers on duty see a message, and a blip for a minute |
| `qb-ambulancejob` | The number of medics on duty, and calls for help |
| `qb-hud` | `GainStress`, up to 30 points at a time, and `RelieveStress` |
| `qb-clothing` | Outfits of scripts, and the wardrobe and clothing menu of [fsx_appearance](https://github.com/fsx-framework/fsx-appearance). Client scripts can open the whole menu only with [`ClothingFromClients`](configuration.md#settings) |
| `qb-phone` | Mail as a message on the screen. If the mail has a button, the player can accept it. Players who are offline do not get it |
| `qb-weathersync` | Weather, time and blackout, as [events](#events-for-your-own-scripts) for your weather script |
| Emote scripts | `animations:client:EmoteCommandStart` runs `/e` with the name of the emote |

Officers are players on duty in a job with the type `leo`. Medics have the type `ems`. Set the types in [`JobTypes`](configuration.md#jobs-and-gangs).

To use one of the real resources instead, start it after the bridge. Two of them need care:

- `qb-banking` keeps the money of jobs in its own table, apart from the accounts in `fsx.toml`.
- Use either `qb-clothing` or `fsx_appearance`, not both. They do not know each other's saved clothes, so a player who puts on a uniform does not get their own clothes back.

If a script does not start and the console says, for example, "Could not find dependency qb-weathersync", it needs a resource with that name. Copy `fsx_bridge_qb/setup/empty-resource` into `resources`, rename the copy to `qb-weathersync` and start it before the script.

## Item pictures

Many scripts load item pictures from `nui://qb-inventory/html/images/`. To give them this folder:

1. Copy `fsx_bridge_qb/setup/item-pictures` into `resources` and rename the copy to `qb-inventory`.
2. Copy the pictures from `html/images` of your old `qb-inventory` into its `html/images`.
3. Add `ensure qb-inventory` before `ensure fsx_bridge_qb`, and restart the server.

Menus of the bridge use this folder too. Without it, they show the pictures of `fsx_inventory`.

The folder also has a `config/config.lua` for scripts that read the size of a bag from `qb-inventory`. It uses your settings of `fsx_inventory`.

## Events for your own scripts

The bridge triggers these events on the server, so that your scripts can do the work. A player's game cannot send them itself, but some of them follow what a client script asks for: keys, fuel, a call for help, or jail for the player.

| Event | When |
|---|---|
| `fsx:vehicleKeys`, `source, plate, entity, give` | A script gives or takes keys |
| `fsx:hasVehicleKey`, `source, entity, answer` | A script asks whether a player has the key. Call `answer(true)` or `answer(false)` |
| `fsx:setFuel`, `entity, level` | A script sets the fuel of a vehicle, 0 to 100 |
| `fsx_lib:alert`, `call` | A call for the police or a medic, with `service`, `x`, `y`, `z`, `text` and `source`. Run `call.taken()` if your script shows it, and the bridge does not |
| `fsx:jail`, `source, minutes` | A script sends `prison:client:Enter` |
| `fsx:release`, `source` | A script sends `prison:client:UnjailPerson` |
| `fsx:revive`, `fsx:heal`, `fsx:kill`, `source` | A script sends `hospital:client:Revive`, `HealInjuries` or `KillPlayer` |
| `fsx:setWeather`, `kind` · `fsx:setTime`, `hour, minute` · `fsx:setBlackout`, `on` · `fsx:freezeTime`, `on` | A script uses an export of `qb-weathersync`, or staff with `admin` use one of its events |

On the client, `fsx:setSky` has `{ weather, hour, minute }` while the player is inside an interior of a script, and `false` when they leave.

`UnjailPerson`, `Revive`, `HealInjuries` and `KillPlayer` work only from server scripts that load `@qb-core/shared/locale.lua` or `@oxmysql/lib/MySQL.lua`. The bridge ignores them from a player's game.

## What you still install

`PolyZone`, `interact-sound`, `qb-minigames`, `qb-interior`, `safecracker`, `menuv` and `pma-voice` do not need a framework. Install them as the script describes.
