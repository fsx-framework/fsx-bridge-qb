# Tested scripts

These scripts were played with the bridge by one player, in the version named here and without a change to their files. Parts that need a second player, such as trading or cuffing somebody, were not tried.

| In the notes | Meaning |
|---|---|
| **Not tried** | Larger parts of the script that one player could have played and that were left out |
| **Script bug** | The cause is in the script, not in the bridge |

An empty version means that the script does not name one. A script that is missing here may work too: [check it](moving-a-script.md#check-the-script).

- [QBCore](#qbcore)
- [Other authors](#other-authors)
- [Works in part](#works-in-part)

Before a script works, add its items, jobs and SQL tables: [Moving a script](moving-a-script.md).

## QBCore

From [github.com/qbcore-fivem](https://github.com/qbcore-fivem).

| Script | Version | Notes |
|---|---|---|
| `qb-adminmenu` | 1.2.0 | Needs a [staff role](installation.md#staff). Not tried: kick and ban |
| `qb-ambulancejob` | 1.2.4 | |
| `qb-apartments` | 2.2.1 | |
| `qb-banking` | 2.0.0 | |
| `qb-bankrobbery` | 1.3.0 | |
| `qb-busjob` | 1.2.0 | Script bug: misses some key presses at high frame rates |
| `qb-cityhall` | 2.2.0 | |
| `qb-crafting` | 1.0.0 | Not tried: attachments |
| `qb-crypto` | 1.2.1 | |
| `qb-diving` | 1.2.1 | |
| `qb-doorlock` | 2.0.0 | Not tried: making a door with `/newdoor` |
| `qb-drugs` | 1.3.0 | |
| `qb-garages` | 2.0.0 | |
| `qb-garbagejob` | 1.5.0 | |
| `qb-hotdogjob` | 1.5.0 | Script bug: a sale pays nothing |
| `qb-houserobbery`, `qb-interior` | 1.5.0, 1.2.0 | |
| `qb-houses` | 1.5.0 | Not tried: garage, wardrobe and furniture of a house |
| `qb-jewelery` | 1.5.0 | Not tried: the robbery itself, which needs two officers |
| `qb-lapraces` | 1.5.0 | Script bug: records are not saved |
| `qb-management` | 2.2.0 | |
| `qb-mechanicjob` | 3.0.0 | |
| `qb-minigames` | 1.0.0 | |
| `qb-newsjob` | 1.5.0 | Do not install `qb-vehiclekeys` beside it, or the van gets the wrong key. The [bridge has the keys](other-resources.md#what-the-bridge-answers-for) |
| `qb-pawnshop` | 1.5.0 | |
| `qb-phone` | 1.5.0 | Script bug: tweets are not saved with MariaDB |
| `qb-policejob` | 1.3.5 | |
| `qb-prison` | 2.3.0 | With `fsx_appearance`, do not install `qb-clothing`, or players do not get their own clothes back. Not tried: prison work and the escape |
| `qb-radialmenu` | 1.5.0 | Script bug: shows the entries of a new job only after the next login |
| `qb-radio` | 1.2.2 | |
| `qb-recyclejob` | 2.2.0 | |
| `qb-scoreboard` | 1.2.1 | |
| `qb-scrapyard` | 1.5.0 | Script bug: gives no materials |
| `qb-shops` | 1.5.0 | Gun shops ask for the [licence](installation.md#licences) `weapon` |
| `qb-smallresources` | 1.5.0 | Not tried: race seat belts, parachute, binoculars and fireworks |
| `qb-storerobbery` | 1.5.0 | Not tried: the safe with a dial |
| `qb-streetraces` | 1.5.0 | |
| `qb-taxijob` | 1.5.0 | |
| `qb-towjob` | 1.2.0 | |
| `qb-truckerjob` | 1.2.0 | Only van and deposit work. The deliveries need an older `qb-shops` |
| `qb-truckrobbery` | 1.5.0 | Not tried: the reward, which needs two officers |
| `qb-vehiclesales` | 1.5.0 | |
| `qb-vehicleshop` | 2.1.0 | Script bug: the test drive ends at once |
| `qb-vineyard` | 1.5.0 | |
| `qb-weapons` | 1.2.1 | |
| `qb-weed` | 1.5.0 | |

## Other authors

| Script | Version | Notes |
|---|---|---|
| [ac_radio](https://github.com/acscripts/ac_radio) | 2.1.0 | For the item, add `radio = { client = 'ac_radio.openRadio' }` to [`ItemExports`](configuration.md#items) |
| [aquel-crypto](https://github.com/Aquel32/aquel-crypto) | 1.0.0 | |
| [aquel-hideouts](https://github.com/Aquel32/aquel-hideouts) | 1.0.0 | Buying, bell and stash work. Its rooms are only in the author's own `qb-interior` |
| [Diesel-Safe](https://github.com/PT-Mohamed-Hussein/Diesel-Safe) | 1.0.0 | Needs [`StashesFromClients`](configuration.md#stashes-from-client-scripts). Not tried: the big safe |
| [gb-cigarettes](https://github.com/Djpowell23/gb-cigarettes) | 1.0.0 | |
| [hiype-cardelivery](https://github.com/Hiype/hiype-cardelivery) | 1.0.0 | Script bug: experience is not saved |
| [ir8-tickets](https://github.com/ir8scripts/ir8-tickets) | 1.1.1 | |
| [jim-chairs](https://github.com/jimathy/jim-chairs) | 2.0.02 | Script bug: the first use of a chair after joining does nothing |
| [jim-consumables](https://github.com/jimathy/jim-consumables) | 2.0.09 | Not tried: alcohol and drugs |
| [jim-payments](https://github.com/jimathy/jim-payments) | 3.0.05 | Add `setr jim_notifyScript "qb"` before `ensure jim_bridge`. With its default notifications, nobody can withdraw at an ATM |
| [k-consignment](https://github.com/Void-Beginnings/k-consignment) | | |
| [keep-companion](https://github.com/swkeep/keep-companion) | | Not tried: the police dog search |
| [md-drugs](https://github.com/Mustachedom/md-drugs) | 4.0.8 | Dealer, deliveries, mushrooms and coke work. Not tried: planting and the other drugs. Its SQL file deletes the table `dealers` of `qb-drugs`, so remove that line first |
| [mz-usbhacks](https://github.com/MrZainRP/mz-usbhacks) | 1.0 | Tried with replacements for `mz-skills`, `mhacking`, `qb-lock` and `okokNotify` |
| [nc-headbag](https://github.com/NaorNC/nc-headbag) | | |
| [nc-rental](https://github.com/NaorNC/nc-rental) | 1.2 | |
| [pl-atmrob](https://github.com/pulsepk/pl-atmrob) | 2.1.1 | Tried with a replacement for its hacking game. Not tried: drill and rope |
| [ps-adminmenu](https://github.com/Project-Sloth/ps-adminmenu) | 1.1.7 | Script bug: "Admin Car" is always refused. Not tried: kick, ban and clearing an inventory |
| [ps-dispatch](https://github.com/Project-Sloth/ps-dispatch) | 3.0.0 | Not tried: the buttons of the board |
| [qb-car-music](https://github.com/ALFAMAS/qb-car-music) | 2.0.0 | Not tried: songs from YouTube |
| [qb-dmv](https://github.com/bamablood94/qb-dmv) | | Change the position of its ped in the config. The default is inside a building |
| [qb-hostage](https://github.com/Ademo93/qb-hostage) | | Only the poses were tried. The rest needs a second player |
| [QBCore-Druglabs](https://github.com/Lionh34rt/QBCore-Druglabs) | | `qb-cokelab`, `qb-laundrette`, `qb-methlab` and `qb-weedlab`. Script bug: E at the exit of the laundrette takes a few presses |
| [qb-vault](https://github.com/Re2team/qb-vault) | 1.0.0 | Needs [`StashesFromClients`](configuration.md#stashes-from-client-scripts) |
| [qb-zipties](https://github.com/Crazy133/qb-zipties) | 1.0.0 | |
| [rw-rental](https://github.com/TheOldHook/rw-rental) | 1.0.0 | Four of its car models are not in the download |
| [SmartSpeedTrap](https://github.com/Blauerdrache87/SmartSpeedTrap) | | A fine above the bank balance takes nothing, because accounts in the core cannot go below 0 |
| [strez-tsunami](https://github.com/ActuallyStrez/strez-tsunami) | 4.5 | Countdown, messages and weather work. Not tried: the flood itself |
| [tr-lumberjack](https://github.com/trclassic92/tr-lumberjack) | 2.0.6 | Felling, planks and selling work. Not tried: the delivery truck, handles, firewood and toys |
| [um-idcard](https://github.com/alp1x/um-idcard) | 2.2.3 | |
| [wasabi_fishing](https://github.com/wasabirobby/wasabi_fishing) | 2.0.7 | |

## Works in part

| Script | Version | Works | Does not work |
|---|---|---|---|
| [jl-laptop](https://github.com/Ejiy/jl-laptop) | 1.0.0 | The laptop, its settings and the queue for car contracts | Script bug: a contract stops with an error on Windows. Paying at Bennys needs the table `stashitems` of an old `qb-inventory` |
| [qb-lift](https://github.com/DanielCoelh0/qb-lift) | 1.0.0 | The menu | The ride froze the game. Its config has `ExitHeading` as text, and the game needs a number |
| [qb-simplefarming](https://github.com/trclassic92/qb-simplefarming) | 1.1.3 | Juice, pig food, cooking and the seller | Script bug: nothing can be picked in the fields |
| [qb-territories](https://github.com/Ademo93/qb-territories) | | Zones and points, and a zone changes hands | The text on the screen needs the old `qb-drawtext` |
| [ren-businesses](https://github.com/Rencikas/ren-businesses) | | Making, deleting and paying a bill | The business gets no money, because that needs an old `qb-management`. Its stash and counter need [`StashesFromClients`](configuration.md#stashes-from-client-scripts) and were not tried |
