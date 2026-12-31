#!/bin/zsh
# Refaz docs/screenshots (em inglês, com dados de exemplo). Usa uma cópia do app com outro id: não toca nos ajustes nem nos sites da pessoa.
set -euo pipefail
cd "${0:A:h}/.."
T=$(mktemp -d); F=$T/fotos; I=docs/screenshots; mkdir -p "$F" "$T/dados"
APP="$T/Safari Sidebar.app"
# Com um app já compilado (scripts/prints.sh "build/Safari Sidebar.app"), não compila de novo.
if [[ -n "${1:-}" ]]; then ditto "$1" "$APP"; else BEIRA_SAIDA="$T" BEIRA_SEM_ASSINAR=1 ./build.sh >/dev/null; fi
novo_perfil() {
  dominio="app.beira.vitrine.$(uuidgen)"
  plutil -replace CFBundleIdentifier -string "$dominio" "$APP/Contents/Info.plist"
  codesign --force --deep --sign - "$APP"
}
novo_perfil
BEIRA_DATA_DIR="$T/dados" BEIRA_ICLOUD_DIR="$T/nuvem" "$APP/Contents/MacOS/Safari Sidebar" --snapshot "$F" --vitrine -idioma en -AppleLanguages '(en)'
defaults delete "$dominio" 2>/dev/null || true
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
cp "$F/settings-aparencia.png" $I/appearance.png; cp "$F/settings-geral.png" $I/settings.png; cp "$F/settings-memoria.png" $I/light-memory.png; cp "$F/settings-atalhos.png" $I/shortcuts.png
cp "$F/google.png" $I/google.png; cp "$F/search.png" $I/search.png; cp "$F/light.png" $I/sidebar-light.png; cp "$F/dark.png" $I/sidebar-dark.png
# O segundo argumento pode ser a pasta de saída de conferir-telas.sh para reaproveitar as imagens.
for idioma in en pt-BR; do
  if [[ -n "${2:-}" ]]; then
    fotos="$2/$idioma/fotos"
  else
    novo_perfil
    fotos="$T/$idioma/fotos"
    mkdir -p "$fotos" "$T/$idioma"/{perfil,dados}
    CFFIXED_USER_HOME="$T/$idioma/perfil" BEIRA_DATA_DIR="$T/$idioma/dados" BEIRA_ICLOUD_DIR="$T/$idioma/nuvem" "$APP/Contents/MacOS/Safari Sidebar" --snapshot "$fotos" --conferir -idioma "$idioma"
    defaults delete "$dominio" 2>/dev/null || true
  fi
  if [[ "$idioma" == "en" ]]; then
    sufixo=""
    cp "$fotos/largura.png" "$I/sidebar-width.png"
    cp "$fotos/borda.png" "$I/sidebar-border.png"
    cp "$fotos/faixa-espaco.png" "$I/space-icon.png"
    cp "$fotos/faixa-pastas.png" "$I/space-folders.png"
    cp "$fotos/faixa-oculto.png" "$I/space-hidden.png"
  else
    sufixo="-pt-br"
    cp "$fotos/nova-aba.png" "$I/search-pt-br.png"
    cp "$fotos/google.png" "$I/google-pt-br.png"
  fi
  cp "$fotos/marca-traco.png" "$I/open-line$sufixo.png"
  cp "$fotos/marca-ponto.png" "$I/open-dot$sufixo.png"
  cp "$fotos/marca-nenhuma.png" "$I/open-none$sufixo.png"
  cp "$fotos/marca-cor.png" "$I/open-color$sufixo.png"
  cp "$fotos/cores.png" "$I/folder-picker$sufixo.png"
  cp "$fotos/pastas.png" "$I/folders$sufixo.png"
  cp "$fotos/barra.png" "$I/sidebar-settings$sufixo.png"
  cp "$fotos/barra-escura.png" "$I/sidebar-settings-dark$sufixo.png"
  cp "$fotos/barra-oculta.png" "$I/sidebar-hidden$sufixo.png"
  cp "$fotos/site-salvo.png" "$I/space-grouped$sufixo.png"
  cp "$fotos/site-nova-aba.png" "$I/space-tab$sufixo.png"
done
echo "Prints em $I. As telas soltas ficaram em $F"
