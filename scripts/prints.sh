#!/bin/zsh
# Refaz docs/screenshots (em inglês, com dados de exemplo). Usa uma cópia do app com outro id: não toca nos ajustes nem nos sites da pessoa.
set -euo pipefail
cd "${0:A:h}/.."
T=$(mktemp -d); F=$T/fotos; I=docs/screenshots; mkdir -p "$F" "$T/dados"
APP="$T/Safari Sidebar.app"
# Com um app já compilado (scripts/prints.sh "build/Safari Sidebar.app"), não compila de novo.
if [[ -n "${1:-}" ]]; then ditto "$1" "$APP"; else BEIRA_SAIDA="$T" BEIRA_SEM_ASSINAR=1 ./build.sh >/dev/null; fi
plutil -replace CFBundleIdentifier -string app.beira.vitrine "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP"
BEIRA_DATA_DIR="$T/dados" "$APP/Contents/MacOS/Safari Sidebar" --snapshot "$F" --vitrine -idioma en -AppleLanguages '(en)'
swiftc -O scripts/capa.swift -o "$T/capa"
capa() { "$T/capa" "$@"; }
capa $I/hero.jpg "Safari Sidebar" "Vertical tabs, folders, favorites and spaces for Safari on your Mac." 2B3A67 7A4FA3 2400 1300 860 "$F/theme-8.png:1880:150:420" "$F/light.png:1480:100:420" "$F/dark.png:1080:60:420"
capa $I/themes.jpg "" "" E9ECF5 D8DCEC 2400 1000 0 "$F/theme-1.png:70:75:320" "$F/theme-3.png:460:75:320" "$F/theme-5.png:850:75:320" "$F/theme-6.png:1240:75:320" "$F/theme-8.png:1630:75:320" "$F/theme-10.png:2020:75:320"
capa $I/spaces.jpg "A theme for each space" "Pink at home, midnight blue at work, forest green for study." F3E4F0 CFE0F2 2400 1300 780 "$F/space-personal.png:1000:90:410:Personal" "$F/space-work.png:1450:90:410:Work" "$F/space-study.png:1900:90:410:Study"
capa $I/tab-cleanup.jpg "Clean up your tabs" "Close duplicates, pick several tabs at once, and bring back the ones you closed." 173F5F 2F8F83 2400 1200 860 "$F/duplicates.png:1260:60:410:Close duplicates" "$F/select.png:1790:60:410:Pick several tabs"
capa $I/social-preview.jpg "Safari Sidebar" "Free vertical tabs, folders and spaces for Safari on Mac." 2B3A67 7A4FA3 2400 1200 860 "$F/theme-8.png:1920:130:380" "$F/light.png:1550:95:380" "$F/dark.png:1180:60:380"
sips -z 640 1280 $I/social-preview.jpg >/dev/null
cp "$F/settings-aparencia.png" $I/appearance.png; cp "$F/settings-geral.png" $I/settings.png; cp "$F/settings-memoria.png" $I/light-memory.png; cp "$F/settings-atalhos.png" $I/shortcuts.png
cp "$F/search.png" $I/search.png; cp "$F/light.png" $I/sidebar-light.png; cp "$F/dark.png" $I/sidebar-dark.png
echo "Prints em $I; as telas soltas ficaram em $F"
