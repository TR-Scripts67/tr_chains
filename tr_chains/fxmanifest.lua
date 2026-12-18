fx_version 'cerulean'
game 'gta5'
lua54 'yes'
use_experimental_fxv2_oal 'yes'

name 'tr_chains'
author 'TR Scripts'
description 'Chains, watches and bracelets as items, with snatching and a fence for stolen pieces'
version '1.4.1'

shared_scripts {
    '@tr_core/init.lua',
    'config.lua',
    'shared/chains.lua',
    'shared/grip.lua',
}

server_scripts {
    'server/config.lua',
    'server/discord.lua',
    'server/chains.lua',
    'server/snatch.lua',
    'server/fence.lua',
}

client_scripts {
    'client/chains.lua',
    'client/snatch.lua',
    'client/fence.lua',
}

-- Grip's screen (plain HTML/CSS/JS, nothing to build).
ui_page 'web/index.html'

files {
    'locales/*.json',
    'web/index.html',
    'web/style.css',
    'web/app.js',
}

tr_core_version '1.2.0'

-- tr_ui is optional: with it running, notifications use it.
dependencies {
    'tr_core',
    '/onesync',
}
