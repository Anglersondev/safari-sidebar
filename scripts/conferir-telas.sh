#!/bin/zsh
# Exercita os extremos de largura, idiomas longos e RTL com um perfil isolado.
set -euo pipefail
cd "${0:A:h}/.."
T=$(mktemp -d)
APP="$T/SidebarTest.app"
ditto "${1:-build/Safari Sidebar.app}" "$APP"
plutil -replace CFBundleIdentifier -string "app.beira.snapshots.$RANDOM" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
for idioma in en pt-BR de ar; do
  P="$T/$idioma"
  mkdir -p "$P"/{fotos,dados,perfil}
  CFFIXED_USER_HOME="$P/perfil" BEIRA_DATA_DIR="$P/dados" BEIRA_ICLOUD_DIR="$P/nuvem" "$APP/Contents/MacOS/Safari Sidebar" --snapshot "$P/fotos" --conferir -idioma "$idioma"
  for n in 1 12; do
    for w in 220 248 380; do
      f="$P/fotos/sidebar-$n-$w.png"
      largura=$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}')
      (( largura == w || largura == 2*w ))
    done
  done
  [[ -s "$P/fotos/borda.png" && -s "$P/fotos/largura.png" ]]
  [[ -s "$P/fotos/barra-escura.png" && -s "$P/fotos/barra.png" && -s "$P/fotos/compacta.png" ]]
  [[ -s "$P/fotos/nova-aba.png" && -s "$P/fotos/google.png" && -s "$P/fotos/geral.png" ]]
  for caso in acordeao sem-reabrir contraste-escuro sem-cor com-fundo fundo-escuro fundo-proprio cores pequena tudo grade lado painel pastas; do
    [[ -s "$P/fotos/$caso.png" ]]
  done
  if cmp -s "$P/fotos/acordeao.png" "$P/fotos/sem-reabrir.png"; then
    echo "A opção Mostrar abas fechadas não mudou a barra" >&2
    exit 1
  fi
done
echo "112 telas em $T"
