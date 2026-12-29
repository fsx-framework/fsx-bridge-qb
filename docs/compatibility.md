# Compatibility

What the bridge answers in scripts written for QB. Functions without a note work as in QB. To see what one of your scripts uses, [check it](moving-a-script.md#check-the-script).

- [QBCore.Functions, server](#qbcorefunctions-server)
- [Player.Functions](#playerfunctions)
- [QBCore.Player and QBCore.Commands](#qbcoreplayer-and-qbcorecommands)
- [QBCore.Functions, client](#qbcorefunctions-client)
- [QBCore.Shared](#qbcoreshared)
- [QBCore.Shared, client](#qbcoreshared-client)
- [exports['qb-core'], server](#exportsqb-core-server)
- [exports['qb-core'], client](#exportsqb-core-client)
- [qb-inventory](#qb-inventory)
- [qb-inventory, client](#qb-inventory-client)
- [qb-menu](#qb-menu)
- [qb-input](#qb-input)
- [progressbar](#progressbar)
- [qb-target](#qb-target)
- [ox_inventory, server](#ox_inventory-server)
- [ox_inventory, client](#ox_inventory-client)
- [Events on the server](#events-on-the-server)
- [Events on the client](#events-on-the-client)
- [Not in the bridge](#not-in-the-bridge)

## QBCore.Functions, server

`AddPlayerField`, `AddPlayerMethod`, `CanUseItem`, `CreateAccountNumber`, `CreateAutomobile`, `CreateCallback`, `CreateCitizenId`, `CreatePhoneNumber`, `CreateVehicle`, `GetBucketObjects`, `GetClosestObject`, `GetClosestPed`, `GetClosestPlayer`, `GetClosestVehicle`, `GetCoords`, `GetCoreVersion`, `GetDutyCount`, `GetEntitiesInBucket`, `GetPermission`, `GetPlate`, `GetPlayer`, `GetPlayerByAccount`, `GetPlayerByCharInfo`, `GetPlayerByCitizenId`, `GetPlayerByLicense`, `GetPlayerByPhone`, `GetPlayers`, `GetPlayersByJob`, `GetPlayersInBucket`, `GetPlayersOnDuty`, `GetPlayersWithJobType`, `GetQBPlayers`, `GetSource`, `HasItem`, `HasPermission`, `IsOptin`, `Kick`, `Notify`, `PrepForSQL`, `SetEntityBucket`, `SetField`, `SetMethod`, `SetPlayerBucket`, `SpawnVehicle`, `ToggleOptin`, `TriggerCallback`, `TriggerClientCallback`, `UseItem`

| Function | Note |
|---|---|
| `AddGang`, `AddGangs`, `AddJob`, `AddJobs` | `SetJob` and `SetGang` can use it at once. For a salary and an account, add it to `fsx.toml`: [Jobs and gangs](configuration.md#jobs-and-gangs). |
| `CreateUseableItem` | The item needs `use.handler` in `fsx.toml`: [Items that scripts use](installation.md#items-that-scripts-use). |
| `GetDatabaseInfo` | Returns only the name. |
| `GetIdentifier` | With `RealIdentifiers` off, scripts get a replacement for the license and nothing for the others. |
| `GetOfflinePlayerByCitizenId`, `GetOfflinePlayerByLicense` | Offline characters need the [database](installation.md#database). |
| `IsPlayerBanned` | Reads the table `bans`. Players who are banned in the core cannot join at all. |

| Function | Works in part |
|---|---|
| `AddItem`, `AddItems` | Scripts see the item at once. Players can have it when it is in `fsx.toml`. `fsx_bridge_qb setup` writes the lines. |
| `AddPermission`, `RemovePermission` | Off by default: [Permissions](configuration.md#permissions). |
| `ExploitBan` | Kicks the player. With the setting [`ExploitBan`](configuration.md#settings), the core also bans them. |
| `IsLicenseInUse` | Always `false`. The core allows only one session for each player. |
| `IsWhitelisted` | Always `true`. The core has its own allowlist. |

| Function | Not supported |
|---|---|
| `RemoveGang`, `RemoveItem`, `RemoveJob`, `UpdateGang`, `UpdateItem`, `UpdateJob` | Set it in `fsx.toml` and restart the core. |

## Player.Functions

`AddField`, `AddJobReputation`, `AddMethod`, `AddMoney`, `AddRep`, `ClearInventory`, `GetItemByName`, `GetItemBySlot`, `GetItemsByName`, `GetMetaData`, `GetMoney`, `GetName`, `GetPlayerData`, `GetRep`, `HasItem`, `Logout`, `Notify`, `RemoveItem`, `RemoveMoney`, `RemoveRep`, `Save`, `SetJobDuty`, `SetMetaData`, `SetMoney`, `UpdateClient`, `UpdatePlayerData`

| Function | Note |
|---|---|
| `AddItem` | Uses the slot that the script names if it has room for the whole amount, otherwise any slot with room. Each `unique` item takes its own slot. |
| `SetInventory` | Scripts must be [allowed to give the items](installation.md#let-scripts-give-items). The weight comes from `fsx.toml`. |

| Function | Works in part |
|---|---|
| `SetGang`, `SetJob` | Off by default: [Jobs and gangs](configuration.md#jobs-and-gangs). |
| `SetPlayerData` | Works for `metadata` and for values that a script adds. Use the functions for money, jobs, gangs and items. |

## QBCore.Player and QBCore.Commands

`Commands.Add`, `Commands.Refresh`, `Player.CreateCitizenId`, `Player.CreateFingerId`, `Player.CreateSerialNumber`, `Player.CreateWalletId`, `Player.GetPlayerByLicense`, `Player.Logout`, `Player.Save`, `Player.SaveInventory`, `Player.SaveOffline`

| Function | Note |
|---|---|
| `Player.GetOfflinePlayer`, `Player.GetOfflinePlayerByLicense` | Offline characters need the [database](installation.md#database). |

| Function | Not supported |
|---|---|
| `Player.CheckPlayerData`, `Player.CreatePlayer` | Characters are created in the character screen. |
| `Player.DeleteCharacter`, `Player.ForceDeleteCharacter` | Players delete characters in the character screen. Staff use `fsx-server characters delete`. |
| `Player.Login` | Players choose a character in the character screen. |

## QBCore.Functions, client

`AttachProp`, `CreateClientCallback`, `DeleteVehicle`, `DrawText`, `DrawText3D`, `GetBoneDistance`, `GetCardinalDirection`, `GetClosestBone`, `GetClosestObject`, `GetClosestPed`, `GetClosestPlayer`, `GetClosestVehicle`, `GetCoords`, `GetCurrentTime`, `GetGroundHash`, `GetGroundZCoord`, `GetName`, `GetObjects`, `GetPeds`, `GetPlate`, `GetPlayerData`, `GetPlayers`, `GetPlayersFromCoords`, `GetStreetNameAtCoords`, `GetStreetNametAtCoords`, `GetVehicleLabel`, `GetVehicleProperties`, `GetVehicles`, `GetZoneAtCoords`, `HasItem`, `IsWearingGloves`, `LoadAnimSet`, `LoadModel`, `LoadParticleDictionary`, `LookAtEntity`, `Notify`, `PlayAnim`, `Progressbar`, `RequestAnimDict`, `SetVehicleProperties`, `SpawnClear`, `SpawnVehicle`, `StartParticleAtCoord`, `StartParticleOnEntity`, `TriggerCallback`

| Function | Not supported |
|---|---|
| `SetPlayerData` | The server decides what a player has. |

## QBCore.Shared

`FirstToUpper`, `Gangs`, `IsFunction`, `Items`, `Jobs`, `RandomInt`, `RandomStr`, `Round`, `SplitStr`, `MaleNoGloves`, `FemaleNoGloves`, `Trim`, `Weapons`

| Function | Works in part |
|---|---|
| `ForceJobDefaultDutyAtLogin` | Always `false`. Set `default_duty` in `fsx.toml`. |
| `Locations` | From `Config.SharedLocations` and your [`locations.lua`](installation.md#your-qb-items-jobs-and-vehicles). |
| `QBJobsStatus` | Always `false`. |
| `StarterItems` | Always empty. Set `[identity.starter]` in `fsx.toml`. |
| `VehicleHashes`, `Vehicles` | From `Config.SharedVehicles` and your [`vehicles.lua`](installation.md#your-qb-items-jobs-and-vehicles). |

## QBCore.Shared, client

`ChangeVehicleExtra`, `SetDefaultVehicleExtras`

## exports['qb-core'], server

Every server function of `QBCore.Functions` is also an export, with the same notes: `exports['qb-core']:GetPlayer(source)`.

`GetCoreObject`, `GetCoreVersion`, `GetShared`, `GetSharedGangs`, `GetSharedItems`, `GetSharedJobs`, `GetSharedVehicles`, `GetSharedWeapons`

## exports['qb-core'], client

Every client function of `QBCore.Functions` is also an export.

`ChangeText`, `DrawText`, `GetCoreObject`, `GetShared`, `HideText`, `KeyPressed`

## qb-inventory

Only while no resource named `qb-inventory` runs.

`AddHook`, `AddListener`, `CanAddItem`, `ClearInventory`, `ClearStash`, `CloseInventory`, `CreateInventory`, `CreateShop`, `GetFirstSlotByItem`, `GetFreeWeight`, `GetItemByName`, `GetItemBySlot`, `GetItemCount`, `GetItemsByName`, `GetSlots`, `GetSlotsByItem`, `GetTotalWeight`, `HasItem`, `LoadInventory`, `RemoveHook`, `RemoveListener`, `SaveInventory`, `UseItem`

| Function | Note |
|---|---|
| `AddItem`, `RemoveItem` | For players, stashes that a script made, and `trunk-<plate>` and `glovebox-<plate>` of a vehicle. |
| `GetInventory` | Returns a copy. To change the inventory, use `AddItem`, `RemoveItem` or `SetInventory`. |
| `OpenInventory` | Opens the player's bag. For stashes, [change the manifest of `fsx_inventory`](installation.md#stashes-of-scripts) first. |
| `OpenInventoryById` | The other player must be close by, within `search.reach` of `fsx_inventory`. Staff can use `/tp <id>` first. |
| `RemoveInventory` | The items stay, as in QB. |
| `SetInventory` | Scripts must be [allowed to give the items](installation.md#let-scripts-give-items). The weight comes from `fsx.toml`. |

| Function | Works in part |
|---|---|
| `OpenShop` | Opens as a menu of `fsx_lib`. |
| `SetItemData` | Only for items with `unique = true` in `fsx.toml`. |

## qb-inventory, client

`HasItem`

## qb-menu

Only while no resource named `qb-menu` runs. The menus open in `fsx_lib` with up to 200 rows, as plain text.

`closeMenu`, `openMenu`, `showHeader`

## qb-input

Only while no resource named `qb-input` runs.

`CloseMenu`, `ShowInput`

## progressbar

Only while no resource named `progressbar` runs.

`Progress`, `ProgressWithStartAndTick`, `ProgressWithStartEvent`, `ProgressWithTickEvent`, `isDoingSomething`

## qb-target

Only while no resource named `qb-target` runs. Needs `fsx_target`, which shows the options. Colors of the eye and of zones come from its settings, not from scripts.

Some scripts use `ox_target` instead. `fsx_target` answers for it when `settings.cfg` has this line:

```cfg
setr fsx:fsx_target:names.also "ox_target"
```

`AddGlobalObject`, `AddGlobalPed`, `AddGlobalPlayer`, `AddGlobalType`, `AddGlobalVehicle`, `AddTargetBone`, `AddTargetEntity`, `AddTargetModel`, `AllowTargeting`, `CheckBones`, `CheckEntity`, `DeletePeds`, `DisableNUI`, `DisableTarget`, `GetGlobalObjectData`, `GetGlobalPedData`, `GetGlobalPlayerData`, `GetGlobalTypeData`, `GetGlobalVehicleData`, `GetPeds`, `GetTargetBoneData`, `GetTargetEntityData`, `GetTargetModelData`, `IsTargetActive`, `IsTargetSuccess`, `LeftTarget`, `RaycastCamera`, `RemoveGlobalObject`, `RemoveGlobalPed`, `RemoveGlobalPlayer`, `RemoveGlobalType`, `RemoveGlobalVehicle`, `RemoveSpawnedPed`, `RemoveTargetBone`, `RemoveTargetEntity`, `RemoveTargetModel`, `RemoveZone`, `SpawnPed`, `UpdateGlobalObjectData`, `UpdateGlobalPedData`, `UpdateGlobalPlayerData`, `UpdateGlobalTypeData`, `UpdateGlobalVehicleData`, `UpdatePedsData`, `UpdateTargetBoneData`, `UpdateTargetEntityData`, `UpdateTargetModelData`, `UpdateZoneData`

| Function | Works in part |
|---|---|
| `AddBoxZone`, `AddCircleZone`, `AddComboZone`, `AddEntityZone`, `AddPolyZone`, `GetZoneData` | Returns a table with the values of the zone, not a `PolyZone` object. |
| `DrawOutlineEntity` | For vehicles and objects, when `highlight.enabled` of `fsx_target` is on in `settings.cfg`. |
| `EnableNUI` | Shows the mouse. `fsx_target` decides which options are in the list. |

## ox_inventory, server

Only while no resource named `ox_inventory` runs. A player must be online for a change of their inventory. Scripts can add and remove items in stashes and in trunks of vehicles in the core at any time.

`CanCarryAmount`, `CanCarryItem`, `CanCarryWeight`, `CanSwapItem`, `ClearInventory`, `GetCurrentWeapon`, `GetEmptySlot`, `GetInventory`, `GetInventoryItems`, `GetItem`, `GetItemCount`, `GetItemSlots`, `GetSlot`, `GetSlotForItem`, `GetSlotIdWithItem`, `GetSlotIdsWithItem`, `GetSlotWithItem`, `GetSlotsWithItem`, `Inventory`, `ItemList`, `Items`, `RemoveItem`, `Search`, `SetItem`, `removeHooks`

| Function | Note |
|---|---|
| `AddItem` | For players, stashes and trunks of vehicles in the core. The slot that the script names is not used. |
| `CreateTemporaryStash` | [Change the manifest of `fsx_inventory`](installation.md#stashes-of-scripts) first. |
| `InspectInventory` | Opens the bag or the stash. |
| `RegisterStash` | With `owner = true`, each character has their own stash. [Change the manifest of `fsx_inventory`](installation.md#stashes-of-scripts) first. |
| `forceOpenInventory` | The bridge does not check who may open it. The script has to. |

| Function | Works in part |
|---|---|
| `RegisterShop` | Opens as a menu of `fsx_lib`. A `currency` can be any money type of `Config.Money` or `Config.OwnMoney`. Goods that cost items are left out. |
| `SetDurability` | Only for items of players, with `unique = true`. The value is in `metadata.durability`. |
| `SetMetadata` | Only for items of players, with `unique = true` in `fsx.toml`. |
| `registerHook` | `swapItems`, `usingItem`, `openShop` and `buyItem` work, and `openInventory` for stashes. `createItem` and `craftItem` do not. |

| Function | Not supported |
|---|---|
| `ConfiscateInventory`, `ReturnInventory` | Use `RemoveItem` and `AddItem`. |
| `CreateDropFromPlayer`, `CustomDrop` | Only players can put items on the ground. Give the items with `AddItem`. |
| `GetContainerFromSlot` | Set up bags in `fsx_inventory`. |
| `GetInventories` | Use `GetInventory` for one inventory. |
| `RemoveInventory` | The bridge does not remove stashes. |
| `SetMaxWeight`, `SetSlotCount` | Set the size of the bag in `fsx_inventory`. |
| `SwapSlots` | Only players can move items. |
| `UpdateVehicle` | The core connects each trunk with its vehicle. |
| `setPlayerInventory` | The core stores the bags. |

## ox_inventory, client

Only while no resource named `ox_inventory` runs.

`GetItemCount`, `GetPlayerItems`, `GetPlayerMaxWeight`, `GetPlayerWeight`, `GetSlotIdWithItem`, `GetSlotIdsWithItem`, `GetSlotWithItem`, `GetSlotsWithItem`, `ItemList`, `Items`, `Search`, `closeInventory`, `getCurrentWeapon`, `notify`, `openNearbyInventory`

| Function | Note |
|---|---|
| `openInventory` | For `stash`, `shop` and `player`. The server checks the distance and the group. A player can be searched if they have their hands up or are down, or if your group may [search anybody](configuration.md#searching). |

| Function | Works in part |
|---|---|
| `displayMetadata` | Does nothing. `fsx_inventory` shows the details of an item itself. |
| `setStashTarget`, `suppressItemNotifications`, `weaponWheel` | Does nothing. |
| `useItem` | Only for items in [`ItemExports`](configuration.md#items). |

## Events on the server

Events of resources such as `qb-vehiclekeys` or `qb-phone` are in [Other QB resources](other-resources.md).

`QBCore:CallCommand`, `QBCore:Server:CreateVehicle`, `QBCore:Server:OnGangUpdate`, `QBCore:Server:OnJobUpdate`, `QBCore:Server:OnMoneyChange`, `QBCore:GetObject`, `QBCore:Server:OnPlayerLoaded`, `QBCore:Server:OnPlayerUnload`, `QBCore:Server:OnPlayerUpdated`, `QBCore:Server:PlayerDropped`, `QBCore:Server:PlayerLoaded`, `QBCore:Server:SetDuty`, `QBCore:Server:SpawnVehicle`, `QBCore:Server:UpdateObject`, `QBCore:ToggleDuty`

| Event | Note |
|---|---|
| `QBCore:UpdatePlayer`, `inventory:server:SaveInventory`, `inventory:server:SetIsOpenState` | Does nothing. The core saves every change itself. |

| Event | Works in part |
|---|---|
| `inventory:server:OpenInventory`, `qb-inventory:server:GetStashItems` | Off by default: [Stashes from client scripts](configuration.md#stashes-from-client-scripts). |

| Event | Not supported |
|---|---|
| `QBCore:Server:AddItem`, `QBCore:Server:RemoveItem`, `QBCore:Server:SetMetaData`, `QBCore:Server:UseItem`, `inventory:server:addTrunkItems`, `inventory:server:CraftItems`, `inventory:server:CraftAttachment`, `inventory:server:combineItem`, `inventory:server:snowball`, `qb-inventory:server:SaveStashItems` | With this event, players could give themselves items or money. Do it in a server script. |
| `inventory:server:UseItem`, `inventory:server:UseItemSlot` | Use `UseItem` of `qb-inventory` on the server. |
| `inventory:server:GiveItem` | Players give items in `fsx_inventory`. |
| `inventory:server:SetInventoryData` | Players move items in `fsx_inventory`. |
| `inventory:server:GetCurrentDrops` | `fsx_inventory` shows items on the ground. |

## Events on the client

Events of resources such as `qb-vehiclekeys` or `qb-phone` are in [Other QB resources](other-resources.md).

`QBCore:Client:OnGangUpdate`, `QBCore:Client:OnJobUpdate`, `QBCore:Client:OnMoneyChange`, `QBCore:Client:OnPermissionUpdate`, `QBCore:Client:OnPlayerLoaded`, `QBCore:Client:OnPlayerUnload`, `QBCore:Client:OnPlayerUpdated`, `QBCore:Client:SetDuty`, `QBCore:Client:UpdateObject`, `QBCore:Command:DeleteVehicle`, `QBCore:Command:GoToMarker`, `QBCore:Command:ShowMe3D`, `QBCore:Command:SpawnVehicle`, `QBCore:Command:TeleportToCoords`, `QBCore:Command:TeleportToPlayer`, `QBCore:Notify`, `QBCore:Player:SetPlayerData`, `hud:client:OnMoneyChange`, `hud:client:UpdateNeeds`, `ox_inventory:closeInventory`, `ox_inventory:currentWeapon`, `ox_inventory:disarm`, `ox_inventory:itemCount`, `ox_inventory:notify`, `ox_inventory:openInventory`, `ox_inventory:updateInventory`, `progressbar:client:ProgressWithStartAndTick`, `progressbar:client:ProgressWithStartEvent`, `progressbar:client:ProgressWithTickEvent`, `progressbar:client:ToggleBusyness`, `progressbar:client:cancel`, `progressbar:client:progress`, `qb-core:client:ChangeText`, `qb-core:client:DrawText`, `qb-core:client:HideText`, `qb-core:client:KeyPressed`, `qb-inventory:client:requiredItems`, `qb-menu:client:closeMenu`, `qb-menu:client:menuClosed`, `qb-menu:client:openMenu`, `inventory:client:requiredItems`, `inventory:client:busy:status`, `qb-inventory:client:closeInv`, `qb-inventory:client:closeinv`

| Event | Note |
|---|---|
| `QBCore:Client:AbortVehicleEntering`, `QBCore:Client:EnteredVehicle`, `QBCore:Client:EnteringVehicle`, `QBCore:Client:LeftVehicle`, `QBCore:Client:VehicleInfo` | Needs the resource `baseevents`, as in QB. |
| `qb-inventory:client:ItemBox`, `inventory:client:ItemBox`, `inventory:client:SetCurrentStash`, `inventory:client:CheckOpenState`, `inventory:client:CheckWeapon`, `inventory:client:UpdatePlayerInventory` | Does nothing. `fsx_inventory` does this itself. |

| Event | Not supported |
|---|---|
| `ox_inventory:closedInventory`, `ox_inventory:openedInventory` | There is no such event. On the server, use `exports.fsx_inventory:isOpen(source)`. |
| `inventory:client:OpenInventory` | Use `OpenInventory` of `qb-inventory` on the server. |

## Not in the bridge

| | |
|---|---|
| New characters in the table `players` | Characters are created in the character screen. |
| The tables `stashitems`, `trunkitems` and `gloveboxitems` | They are from old versions of `qb-inventory`. The bridge has the table `inventories`, like QB now. |
| Money, items or jobs that a player's game asks for | Only server scripts can give them. |
| `PolyZone`, `menuv`, `interact-sound`, `qb-minigames`, `qb-interior` | They do not need a framework. Install them beside the bridge. |
| `qb-multicharacter`, `qb-spawn` | Use a character script made for FSX. |
