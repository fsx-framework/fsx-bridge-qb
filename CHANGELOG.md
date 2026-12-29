# Changelog

## 0.1.0

First version. It needs FSX Core 1.2, fsx_lib 0.2.0 and fsx_inventory 0.2.0 or newer. Scripts that use `qb-target` also need fsx_target 0.2.0 or newer.

- **qb-core:** `QBCore.Functions`, `QBCore.Player`, `QBCore.Commands`, `QBCore.Shared`, the Player object, callbacks, events and `@qb-core/shared/locale.lua`.
- **Money, items and jobs:** stored in the core. Most changes of money and items are [quick calls](docs/installation.md#quick-calls).
- **Offline players:** `GetOfflinePlayerByCitizenId` with money, jobs, gangs and metadata.
- **qb-inventory and ox_inventory:** items, stashes, trunks, shops and hooks.
- **qb-target:** zones, entities, models, bones and peds in `fsx_target`.
- **qb-menu, qb-input and progressbar:** open in `fsx_lib`.
- **Database:** scripts read and change `players` and `player_vehicles` with their own SQL. [Database](docs/installation.md#database)
- **Other QB resources:** keys, fuel, police calls, stress, clothes, mail, weather and the accounts of jobs. [Other QB resources](docs/other-resources.md)
- **Jobs and gangs from scripts:** `AddJob` and `AddGang` work while the server runs. [Jobs and gangs](docs/configuration.md#jobs-and-gangs)
- **`fsx_bridge_qb setup`:** writes the lines that `fsx.toml` needs for items, jobs, gangs, licences and garages.
- **`fsx_bridge_qb status`:** shows how many callbacks, commands and usable items each script has registered.
- **Script checker:** `tools/check_scripts.py` shows what a script uses and what the bridge answers.
- **Tested scripts:** [the list](docs/tested-scripts.md), with notes.
