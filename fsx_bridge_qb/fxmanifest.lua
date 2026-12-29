-- SPDX-License-Identifier: Apache-2.0
-- fsx_bridge_qb: QB scripts on FSX. It answers for qb-core, qb-inventory,
-- qb-menu, qb-input, progressbar, qb-target and oxmysql.
fx_version 'cerulean'
game 'gta5'

version '0.1.0'
fsx_sdk '>=1.0.0 <2.0.0'
description 'FSX bridge for QB scripts'
fsx_bridge 'qb' -- how the bridge knows its own names below

-- Never start this beside the real qb-core or qb-inventory. To use your own
-- qb-menu, qb-input, progressbar or qb-target, delete its line here.
provide 'qb-core'
provide 'qb-inventory'
provide 'qb-menu'
provide 'qb-input'
provide 'progressbar'
provide 'qb-target'
-- the real oxmysql needs another name (docs/installation.md)
provide 'oxmysql'
provide 'mysql-async'
provide 'ghmattimysql'

-- What the bridge may do. `fsx_bridge_qb setup` writes these for fsx.toml,
-- with hourly limits. Leave out what your scripts do not need, for example:
--   groups.manage_any   scripts change jobs and gangs (AllowSetJob)
--   licenses.read       metadata.licences
--   stash.manage        stashes of scripts
fsx_requires { 'identity', 'groups', 'economy', 'inventory', 'status' }
fsx_grants {
    'profile.read', 'profile.lookup', 'operation.read', 'operation.resolve',
    'data.read', 'data.write', 'session.read', 'session.write', 'licenses.read', 'licenses.issue', 'licenses.manage',
    'groups.read', 'groups.read_any', 'groups.duty', 'groups.manage_any',
    'money.read', 'money.pay', 'money.charge', 'money.pay_any', 'money.charge_any', 'money.read_any',
    'vehicle.read', 'vehicle.register_any', 'vehicle.update', 'vehicle.update_any', 'vehicle.store', 'vehicle.store_any', 'vehicle.transfer_any', 'vehicle.plate', 'vehicle.deregister',
    'inventory.read', 'inventory.grant', 'inventory.take', 'inventory.use', 'inventory.metadata', 'inventory.move',
    'inventory.read_container', 'inventory.grant_container', 'inventory.take_container', 'stash.manage',
    'status.read', 'status.adjust', 'character.select',
}
fsx_budgets {
    'grant_items_per_hour.water=2000', 'grant_items_per_hour.bread=2000',
}

-- fsx_core is server only, so it cannot be a `dependency` of a resource with
-- client scripts. Ensure it before this one.
dependency 'fsx_lib'

fsx_settings 'settings.json'
shared_script 'config.lua'
shared_script '@fsx_lib/modules/options/shared.lua'
shared_script 'engine/util.lua'
shared_script 'engine/shared.lua'
shared_script 'engine/details.lua'
shared_script 'engine/text.lua'
shared_script 'qb/owner.lua'
shared_script 'qb/tables.lua'

server_script '@fsx_core/server/sdk.lua'
server_script 'engine/server/core.lua'
server_script 'engine/server/catalog.lua'
server_script 'engine/server/players.lua'
server_script 'engine/server/bag.lua'
server_script 'engine/server/meta.lua'
server_script 'engine/server/wire.lua'
server_script 'engine/server/items.lua'
server_script 'engine/server/acts.lua'
server_script 'engine/server/registry.lua'
server_script 'engine/server/commands.lua'
server_script 'engine/server/hooks.lua'
server_script 'engine/server/boxes.lua'
server_script 'engine/server/line.lua'
server_script 'engine/server/stores.lua'
server_script 'engine/server/trunks.lua'
server_script 'engine/server/vehicles.lua'
server_script 'engine/server/ox.lua'
server_script 'engine/server/admin.lua'
server_script 'engine/server/sql/query.lua'
server_script 'engine/server/sql/db.lua'
server_script 'engine/server/sql/door.lua'
server_script 'qb/server/data.lua'
server_script 'qb/server/given.lua'
server_script 'qb/server/made.lua'
server_script 'qb/server/player.lua'
server_script 'qb/server/functions.lua'
server_script 'qb/server/rights.lua'
server_script 'qb/server/commands.lua'
server_script 'qb/server/additions.lua'
server_script 'qb/server/hooks.lua'
server_script 'qb/server/companions.lua'
server_script 'qb/server/near.lua'
server_script 'qb/server/near_vehicles.lua'
server_script 'qb/server/near_money.lua'
server_script 'qb/server/old_inventory.lua'
server_script 'qb/server/weapons.lua'
server_script 'qb/server/setup.lua'
server_script 'qb/server/sql/props.lua'
server_script 'qb/server/sql/players.lua'
server_script 'qb/server/sql/offline.lua'
server_script 'qb/server/sql/vehicles.lua'
server_script 'qb/server/sql/boxes.lua'
server_script 'qb/server/sql/start.lua'
server_script 'qb/server/main.lua'

client_script '@fsx_core/client/sdk.lua'
client_script 'engine/client/core.lua'
client_script 'engine/client/world.lua'
client_script 'engine/client/props.lua'
client_script 'engine/client/ox.lua'
client_script 'qb/client/data.lua'
client_script 'qb/client/functions.lua'
client_script 'qb/client/companions.lua'
client_script 'qb/client/target.lua'
client_script 'qb/client/near.lua'
client_script 'qb/client/commands.lua'
client_script 'qb/client/main.lua'

files {
    'settings.json',
    'locales/*.lua',
    'qb/helpers.lua',
    -- loaded inside scripts: '@qb-core/shared/locale.lua'
    'shared/locale.lua',
    -- '@oxmysql/lib/MySQL.lua'
    'lib/MySQL.lua',
    'lib/source.lua',
    'lib/turns.lua',
    'lib/watch.lua',
    'link/client.lua',
    -- written by the bridge: the items and groups of the last start
    'setup/client/*.*',
    -- from the owner: the files of qb-core/shared
    'setup/shared/*.*',
}
-- read by scripts on the server only: link/server.lua
