#!/bin/zsh
# Refaz docs/screenshots (em inglês, com dados de exemplo). Usa uma cópia do app com outro id: não toca nos ajustes nem nos sites da pessoa.
set -euo pipefail
cd "${0:A:h}/.."
T=$(mktemp -d); F=$T/fotos; I=docs/screenshots; mkdir -p "$F" "$T/dados"
APP="$T/Safari Sidebar.app"
# Com um app já compilado (scripts/prints.sh "build/Safari Sidebar.app"), não compila de novo.
if [[ -n "${1:-}" ]]; then ditto "$1" "$APP"; else BEIRA_SAIDA="$T" BEIRA_SEM_ASSINAR=1 ./build.sh >/dev/null; fi
plutil -replace CFBundleIdentifier -string "app.beira.vitrine.$RANDOM" "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP"
BEIRA_DATA_DIR="$T/dados" BEIRA_ICLOUD_DIR="$T/nuvem" "$APP/Contents/MacOS/Safari Sidebar" --snapshot "$F" --vitrine -idioma en -AppleLanguages '(en)'
swiftc -O scripts/capa.swift -o "$T/capa"
capa() { "$T/capa" "$@"; }
capa $I/hero.jpg "Safari Sidebar" "Vertical tabs for Safari on Mac. Hover to expand, or keep the full sidebar open." 2B3A67 7A4FA3 2400 1300 860 "$F/theme-8.png:1880:150:420" "$F/light.png:1480:100:420" "$F/dark.png:1080:60:420"
capa $I/themes.jpg "" "" E9ECF5 D8DCEC 2400 1850 0 "$F/theme-1.png:70:60:320" "$F/theme-3.png:460:60:320" "$F/theme-5.png:850:60:320" "$F/theme-6.png:1240:60:320" "$F/theme-8.png:1630:60:320" "$F/theme-10.png:2020:60:320" "$F/theme-13.png:70:945:320" "$F/theme-18.png:460:945:320" "$F/theme-19.png:850:945:320" "$F/theme-20.png:1240:945:320" "$F/theme-21.png:1630:945:320" "$F/theme-14.png:2020:945:320"
capa $I/spaces.jpg "A theme for each space" "Pink at home, midnight blue at work, forest green for study." F3E4F0 CFE0F2 2400 1300 780 "$F/space-personal.png:1000:90:410:Personal" "$F/space-work.png:1450:90:410:Work" "$F/space-study.png:1900:90:410:Study"
capa $I/tab-cleanup.jpg "Clean up your tabs" "Close duplicates, pick several tabs at once, and bring back the ones you closed." 173F5F 2F8F83 2400 1200 860 "$F/duplicates.png:1260:60:410:Close duplicates" "$F/select.png:1790:60:410:Pick several tabs"
capa $I/social-preview.jpg "Safari Sidebar" "Vertical tabs for Safari on Mac. Keep just the icons or the full list." 2B3A67 7A4FA3 2400 1200 860 "$F/theme-8.png:1920:130:380" "$F/light.png:1550:95:380" "$F/dark.png:1180:60:380"
sips -z 640 1280 $I/social-preview.jpg >/dev/null
capa $I/styles.jpg "Customize your sidebar" "Choose a style, then adjust icon size, borders and spacing." EDEFF5 DDE1EE 2400 1300 760 "$F/style-classico.png:850:150:350:Classic" "$F/style-limpo.png:1230:150:350:Clean" "$F/style-colorido.png:1610:150:350:Colorful" "$F/style-projetos.png:1990:150:350:Projects"
capa $I/folder-layouts.jpg "Keep tabs in reach" "Scroll inside a list, switch to icons or let every open folder use the full sidebar." 203854 337679 2400 1300 815 "$F/accordion.png:990:90:410:Compact lists" "$F/icon-grid.png:1440:90:410:Icons" "$F/all-folders.png:1890:90:410:Show All"
capa $I/favorites.jpg "Favorites that work like a space" "Your Safari folders with their own colors and icons." 1F4D45 3F7F8C 2400 1300 860 "$F/favorites-light.png:990:90:410:Favorites and space" "$F/favorites-only.png:1440:90:410:Favorites only" "$F/favorites-dark.png:1890:90:410:Dark"
capa $I/suspend.jpg "Suspend tabs on your own schedule" "Give each space and each folder its own suspend time." 24324F 4C6FA5 2400 1300 860 "$F/suspend-light.png:1270:90:410" "$F/suspend-dark.png:1790:90:410"
capa $I/folder-colors.jpg "Folder colors" "Keep the color on the header, use it behind icons or add a subtle background to saved sites." 273855 4B6785 2400 1300 815 "$F/color-header.png:990:90:410:Folder only" "$F/accordion.png:1440:90:410:Icons" "$F/color-background.png:1890:90:410:Background"
cp "$F/accordion.png" "$F/icon-grid.png" "$F/all-folders.png" "$I/"
cp "$F/settings-pastas.png" $I/folders.png; cp "$F/settings-aparencia.png" $I/appearance.png; cp "$F/settings-geral.png" $I/settings.png; cp "$F/settings-memoria.png" $I/light-memory.png; cp "$F/settings-atalhos.png" $I/shortcuts.png
cp "$F/google.png" $I/google.png; cp "$F/search.png" $I/search.png; cp "$F/light.png" $I/sidebar-light.png; cp "$F/dark.png" $I/sidebar-dark.png
# A vitrine termina com um tema claro. Cada idioma precisa partir de um perfil limpo.
mkdir -p "$T/en/perfil" "$T/pt-BR/perfil"
CFFIXED_USER_HOME="$T/en/perfil" BEIRA_DATA_DIR="$T/en" BEIRA_ICLOUD_DIR="$T/nuvem" "$APP/Contents/MacOS/Safari Sidebar" --snapshot "$F" --conferir -idioma en -AppleLanguages '(en)'
cp "$F/cores.png" "$I/folder-picker.png"
cp "$F/barra-escura.png" "$I/sidebar-settings-dark.png"; cp "$F/barra.png" "$I/sidebar-settings.png"; cp "$F/largura.png" "$I/sidebar-width.png"; cp "$F/borda.png" "$I/sidebar-border.png"
CFFIXED_USER_HOME="$T/pt-BR/perfil" BEIRA_DATA_DIR="$T/pt-BR" BEIRA_ICLOUD_DIR="$T/nuvem" "$APP/Contents/MacOS/Safari Sidebar" --snapshot "$F" --conferir -idioma pt-BR -AppleLanguages '(pt-BR)'
cp "$F/cores.png" "$I/folder-picker-pt-br.png"
cp "$F/pastas.png" "$I/folders-pt-br.png"
cp "$F/barra.png" "$I/sidebar-settings-pt-br.png"; cp "$F/barra-escura.png" "$I/sidebar-settings-dark-pt-br.png"
cp "$F/nova-aba.png" "$I/search-pt-br.png"; cp "$F/google.png" "$I/google-pt-br.png"
echo "Prints em $I; as telas soltas ficaram em $F"
