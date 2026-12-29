# fsx_bridge_qb

<p>
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/Version-0.1.0-CB0219?style=flat-square&labelColor=000000" alt="Version: 0.1.0"></a>
  <a href="https://github.com/fsx-framework/fsx-core"><img src="https://img.shields.io/badge/FSX_Core-1.2+-CB0219?style=flat-square&labelColor=000000" alt="FSX Core: 1.2+"></a>
  <a href="https://github.com/fsx-framework/fsx-lib"><img src="https://img.shields.io/badge/fsx__lib-0.2+-CB0219?style=flat-square&labelColor=000000" alt="fsx_lib: 0.2+"></a>
  <a href="https://docs.fivem.net/docs/"><img src="https://img.shields.io/badge/FiveM-cerulean-F40552?style=flat-square&labelColor=000000&logo=fivem&logoColor=white" alt="FiveM: cerulean"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache_2.0-555555?style=flat-square&labelColor=000000" alt="License: Apache 2.0"></a>
  <a href="https://discord.gg/6qzN7UUNaG"><img src="https://img.shields.io/badge/Discord-join-5865F2?style=flat-square&labelColor=000000&logo=discord&logoColor=white" alt="Discord: join"></a>
</p>

Run scripts written for QBCore on an FSX server. The scripts keep calling `qb-core`, and the bridge answers with the characters, money, jobs and items of FSX Core.

## Features

| | |
|---|---|
| **Players** | `GetPlayer`, `PlayerData`, metadata and permissions |
| **Money** | Cash and bank are accounts in the core, and its ledger records every change |
| **Jobs and gangs** | The groups of `fsx.toml`, with grades, bosses, pay and duty |
| **Items** | Scripts give, take and use items, and store details in them |
| **Stashes and shops** | Stashes open in `fsx_inventory`, shops in `fsx_lib` |
| **Callbacks and commands** | On the server and the client, with a limit on callbacks for each player |
| **Menus and messages** | Notifications, progress bars, menus and forms open in `fsx_lib` |
| **Targets** | `fsx_target` shows the zones, entities, models and peds of `qb-target` |
| **Database** | Scripts read and change `players` and `player_vehicles` with their own SQL |
| **ox_inventory** | Items, stashes, shops and hooks for scripts that use it |
| **Script checker** | Shows what a script uses before you install it |

The bridge replaces `qb-core`, `qb-inventory`, `qb-menu`, `qb-input`, `progressbar` and `qb-target`. [Compatibility](docs/compatibility.md) lists every function.

## Requirements

| | |
|---|---|
| [FSX Core](https://github.com/fsx-framework/fsx-core) | 1.2 or newer |
| [fsx_lib](https://github.com/fsx-framework/fsx-lib) | 0.2.0 or newer |
| [fsx_inventory](https://github.com/fsx-framework/fsx-inventory) | 0.2.0 or newer |
| [fsx_target](https://github.com/fsx-framework/fsx-target) | 0.2.0 or newer, only for scripts that use `qb-target` |
| FXServer | The build FSX Core needs, with OneSync enabled |

## Quick start

1. Remove `qb-core` and [the other resources that the bridge replaces](docs/installation.md#before-you-start). Copy the `fsx_bridge_qb` folder into `resources` and keep its name.
2. Add it to `server.cfg`, after the FSX packages and before your scripts:

   ```cfg
   ensure fsx_core
   ensure fsx_lib
   ensure fsx_inventory
   ensure fsx_bridge_qb

   ensure my_qb_script
   ```

3. Approve the bridge, then restart the core and the server. `fsx.toml` needs the line `resource_policy = "resources.approved.toml"` for this:

   ```sh
   fsx-server resources sync --config fsx.toml --resources server-data/resources --apply --only fsx_bridge_qb
   ```

4. [Let scripts give items](docs/installation.md#let-scripts-give-items).

[Installation](docs/installation.md) explains every step.

## Documentation

| Guide | What is in it |
|---|---|
| [Installation](docs/installation.md) | Install, database, staff, items, stashes, update, remove |
| [Custom scripts](docs/custom-scripts.md) | Write your own script, with an example from start to end |
| [Moving a script](docs/moving-a-script.md) | Check a script, add its items and jobs, change what does not work |
| [Configuration](docs/configuration.md) | Every setting, and how names in scripts match your server |
| [Other QB resources](docs/other-resources.md) | Keys, fuel, police calls, weather and mail for scripts |
| [Tested scripts](docs/tested-scripts.md) | Scripts that were played with the bridge, with notes |
| [Compatibility](docs/compatibility.md) | Every function and event, and what works differently |
| [Troubleshooting](docs/troubleshooting.md) | Common problems and how to fix them |

## Repository layout

| Path | Contents |
|---|---|
| `fsx_bridge_qb/` | The resource to install |
| `fsx_bridge_qb/settings.example.cfg` | Every setting, ready to copy |
| `tools/` | The script checker |
| `docs/` | The guides |

## Contributing and security

See [CONTRIBUTING.md](CONTRIBUTING.md). Report vulnerabilities privately, as described in [SECURITY.md](SECURITY.md). For questions, join the [Discord](https://discord.gg/6qzN7UUNaG).

## License

[Apache License 2.0](LICENSE).

FSX is an independent project. It is not affiliated with QBCore, Rockstar Games, Take-Two Interactive or Cfx.re.
