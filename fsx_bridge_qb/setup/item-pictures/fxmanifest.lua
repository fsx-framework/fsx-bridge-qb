-- SPDX-License-Identifier: Apache-2.0
-- The pictures of your items, for scripts that show them from
-- nui://qb-inventory/html/images/. Copy this folder into `resources`, rename
-- the copy to `qb-inventory`, and put the pictures into html/images.
-- config/config.lua is for scripts that read the size of a bag from there.
fx_version 'cerulean'
game 'gta5'

-- some scripts ask for it to know how to talk to qb-inventory
version '2.0.0'

description 'Item pictures for scripts, beside the FSX bridge'
fsx_bridge 'name'

files {
    'config/config.lua',
    'html/images/*.png',
    'html/images/*.webp',
}
