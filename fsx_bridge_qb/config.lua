-- SPDX-License-Identifier: Apache-2.0
-- Connects the names in QB scripts with those on your server. Set the values
-- that are in settings.json in your settings.cfg: a change of them here has no
-- effect (docs/configuration.md).

Config = {}

-- ------------------------------------------------------------ money

-- The money type in scripts = the account in fsx.toml ([economy.accounts]).
Config.Money = {
    cash = 'cash',
    bank = 'bank',
}

-- Money types without an account in the core. The bridge saves them with the
-- character, with up to 8 decimals.
Config.OwnMoney = { 'crypto' }

-- The smallest units in one unit of money: 100 with minor_digits = 2 in
-- fsx.toml, 1 with 0.
Config.MinorUnits = 100

-- The reason in the ledger when a script gives none.
Config.Reason = 'script'

-- ------------------------------------------------------------ characters

-- The public numbers of fsx.toml ([identity.numbers]) that scripts see as
-- citizenid, phone and bank account.
Config.Numbers = { citizen = 'citizen', phone = 'phone', account = 'account' }

-- The number that scripts read as charinfo.gender.
Config.Gender = { male = 0, female = 1, nonbinary = 0 }

-- With RealIdentifiers, scripts get the player's own license, Discord ID and
-- IP address, as in QB. Without it, they get a replacement for the license:
-- this prefix and a code that is the same for all characters of the player.
Config.IdentifierPrefix = 'license:fsx'
Config.RealIdentifiers = true

-- ------------------------------------------------------------ jobs and gangs

-- The group types in fsx.toml that are jobs and gangs.
Config.JobType = 'job'
Config.GangType = 'gang'

-- What scripts read for a player without a job or gang.
Config.NoJob = { name = 'unemployed', label = 'Civilian', grade = 'Freelancer' }
Config.NoGang = { name = 'none', label = 'No Gang Affiliation' }

-- The type of a job for scripts, such as 'leo', 'ems' or 'mechanic'.
Config.JobTypes = {
    police = 'leo',
    ambulance = 'ems',
    mechanic = 'mechanic',
}

-- Whether scripts may change jobs and gangs, and whether a new job replaces
-- the old one.
Config.AllowSetJob = false
Config.OneJob = true

-- Whether players may go on and off duty with QBCore:ToggleDuty.
Config.DutyFromClients = true

-- QBCore.Config.Server.Discord, for scripts that show your invite.
Config.Discord = ''

-- The permission in scripts = the ACE it needs. `qbcore.<permission>` works too.
Config.Permissions = {
    god = 'fsx_bridge_qb.god',
    admin = 'fsx_bridge_qb.admin',
    mod = 'fsx_bridge_qb.mod',
}

-- Whether QBCore.Functions.ExploitBan also bans the player in the core.
-- Without it, the player is only kicked.
Config.ExploitBan = false

-- Whether to hide fsx_hud while the player is down. Scripts show their text
-- at the bottom of the screen, where the HUD has its icons.
Config.HideHudWhenDown = true

-- ------------------------------------------------------------ metadata

-- The values of a new character.
Config.Metadata = {
    hunger = 100, thirst = 100, stress = 0, armor = 0,
    isdead = false, inlaststand = false, ishandcuffed = false, tracker = false,
    injail = 0, jailitems = {}, status = {}, phone = {}, rep = {}, commandbinds = {},
    jobrep = { tow = 0, trucker = 0, taxi = 0, hotdog = 0 },
    callsign = 'NO CALLSIGN', currentapartment = nil,
    criminalrecord = { hasRecord = false },
    licences = { driver = false, business = false, weapon = false, id = true },
    inside = { apartment = {} },
}

-- metadata = the need in fsx.toml ([status.<id>]).
Config.MetaStatus = { hunger = 'hunger', thirst = 'thirst', stress = 'stress' }

-- metadata = the state of the core.
Config.MetaState = { isdead = 'dead', inlaststand = 'lastStand' }

-- metadata.licences = the licence in fsx.toml ([licenses.<id>]).
Config.Licences = { driver = 'driver', weapon = 'weapon', business = 'business' }

-- How long the bridge waits before it saves metadata, in milliseconds.
Config.SaveDelay = 1000

-- ------------------------------------------------------------ items

-- Items that have another name in fsx.toml: ['name in scripts'] = 'name in fsx.toml'.
Config.ItemNames = {
    pistol_ammo = 'ammo_pistol', smg_ammo = 'ammo_smg', shotgun_ammo = 'ammo_shotgun', rifle_ammo = 'ammo_rifle',
}

-- Money that scripts for ox_inventory use like an item:
-- ['name of the item'] = 'money type in scripts'. If fsx.toml has an item
-- with this name, the item is used.
Config.MoneyItems = { money = 'cash', cash = 'cash' }

-- The file name and folder of item pictures. %s is the name in fsx.toml.
Config.ItemImage = '%s.png'
Config.PictureFolder = 'fsx_inventory/assets/items'

-- Items that call a function of a script, as in data/items.lua of
-- ox_inventory:
--   radio = { client = 'my_radio.useRadio' },
--   medikit = { server = 'my_medic.medikit', consume = 1 },
Config.ItemExports = {}

-- Groups that may search any player, also without their hands up:
-- group = lowest grade.
Config.SearchGroups = { police = 0 }

-- When a script reads slots and the bridge's copy of the bag is older than
-- this, in milliseconds, the bridge reads the bag again for the next time.
Config.BagAge = 2000

-- The size of a stash for which the script sets none.
Config.Stash = { slots = 40, weight = 400000 }

-- Whether client scripts may open stashes, trunks, shops and other players
-- with the events of older versions of qb-inventory. A cheater can then open
-- any stash whose name they know.
Config.StashesFromClients = false

-- Whether client scripts may open the whole clothing menu of fsx_appearance,
-- with body and face. A cheater can then change them for free. Staff can always
-- open it.
Config.ClothingFromClients = false

-- Shops that scripts open: what players can pay with, and how far they may
-- be from the shop, in metres.
Config.Shop = { moneyTypes = { 'cash', 'bank' }, distance = 10.0 }

-- ------------------------------------------------------------ vehicles

-- Vehicles that client scripts ask the server for.
Config.Vehicles = {
    fromClients = true,
    distance = 60.0, -- metres from the player
    interval = 1000, -- milliseconds between two
    most = 6,        -- at a time for each player
    fuelFromClients = true, -- LegacyFuel:SetFuel and qb-fuel:SetFuel
}

-- QBCore.Shared.Vehicles, for scripts that sell or name vehicles:
--   sultan = { name = 'Sultan', brand = 'Karin', price = 15000, category = 'sedans' },
Config.SharedVehicles = {}

-- QBCore.Shared.Locations.
Config.SharedLocations = {}

-- Arms (component 3) of the online characters that show bare hands.
Config.BareArms = {
    male = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true, [11] = true, [12] = true, [13] = true, [14] = true, [15] = true, [18] = true, [26] = true, [52] = true, [53] = true, [54] = true, [55] = true, [56] = true, [57] = true, [58] = true, [59] = true, [60] = true, [61] = true, [62] = true, [112] = true, [113] = true, [114] = true, [118] = true, [125] = true, [132] = true },
    female = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true, [11] = true, [12] = true, [13] = true, [14] = true, [15] = true, [19] = true, [59] = true, [60] = true, [61] = true, [62] = true, [63] = true, [64] = true, [65] = true, [66] = true, [67] = true, [68] = true, [69] = true, [70] = true, [71] = true, [129] = true, [130] = true, [131] = true, [135] = true, [142] = true, [149] = true, [153] = true, [157] = true, [161] = true, [165] = true },
}

-- The garage of a script = the garage in fsx.toml ([vehicles] garages), when
-- they have different names: ['pillboxgarage'] = 'pillbox'. `default` is for
-- every garage that fsx.toml does not have.
Config.Garages = {}

-- ------------------------------------------------------------ database

-- The folder of oxmysql. The bridge answers for `oxmysql`, so the real one
-- needs another name (docs/installation.md). false: no database part. Then
-- also delete the `provide` lines for databases in fxmanifest.lua.
Config.Database = 'oxmysql_db'

-- ------------------------------------------------------------ callbacks

-- How long a script waits for an answer, in milliseconds.
Config.CallbackTimeout = 15000

-- What GetCoreVersion answers.
Config.CoreVersion = '1.3.0'
