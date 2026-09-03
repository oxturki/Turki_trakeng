fx_version 'cerulean'
game 'gta5'

author 'Turki Development'
description 'Turki Style Advanced Anklet Tracking System v3.0'
version '3.0.2'

client_scripts {
    'config.lua',
    'client/main.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'config.lua',
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
    'html/map.png'
}

dependencies {
    'pma-voice'
}

lua54 'yes'
