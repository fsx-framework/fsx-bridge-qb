-- SPDX-License-Identifier: Apache-2.0
-- Read by scripts that want to know how much a player carries. The numbers
-- are those of fsx_inventory: change them in server.cfg.
Config = {
    MaxWeight = GetConvar('fsx:fsx_inventory:bag.mass', '30') * 1000, -- grams
    MaxSlots = GetConvar('fsx:fsx_inventory:bag.slots', '50') + 0,
}
