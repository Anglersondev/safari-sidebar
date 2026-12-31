#!/bin/zsh
# Exercita os extremos de largura, idiomas longos e RTL com um perfil isolado.
set -euo pipefail
cd "${0:A:h}/.."
T=$(mktemp -d)
APP="$T/SidebarTest.app"
ditto "${1:-build/Safari Sidebar.app}" "$APP"
for idioma in en pt-BR de ar; do
  # O cfprefsd pode compartilhar os ajustes pelo identificador do app, mesmo com perfis diferentes.
  dominio="app.beira.snapshots.$(uuidgen)"
  plutil -replace CFBundleIdentifier -string "$dominio" "$APP/Contents/Info.plist"
  codesign --force --sign - "$APP"
  P="$T/$idioma"
  mkdir -p "$P"/{fotos,dados,perfil}
  CFFIXED_USER_HOME="$P/perfil" BEIRA_DATA_DIR="$P/dados" BEIRA_ICLOUD_DIR="$P/nuvem" "$APP/Contents/MacOS/Safari Sidebar" --snapshot "$P/fotos" --conferir -idioma "$idioma"
  defaults delete "$dominio" 2>/dev/null || true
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
  for caso in marca-traco marca-ponto marca-nenhuma marca-cor marca-clara marca-grade barra-oculta site-salvo site-nova-aba faixa-espaco faixa-pastas faixa-oculto faixa-atalhos acordeao sem-reabrir contraste-escuro sem-cor com-fundo fundo-escuro fundo-proprio cores pequena tudo grade lado painel pastas; do
    [[ -s "$P/fotos/$caso.png" ]]
  done
  ! cmp -s "$P/fotos/barra.png" "$P/fotos/barra-oculta.png" || exit 1
  ! cmp -s "$P/fotos/site-salvo.png" "$P/fotos/site-nova-aba.png" || exit 1
  [[ $(shasum -a 256 "$P"/fotos/faixa-*.png | cut -d' ' -f1 | sort -u | wc -l) -eq 4 ]]
  [[ $(shasum -a 256 "$P"/fotos/marca-{traco,ponto,nenhuma,cor}.png | cut -d' ' -f1 | sort -u | wc -l) -eq 4 ]]
  if cmp -s "$P/fotos/acordeao.png" "$P/fotos/sem-reabrir.png"; then
    echo "A opção Mostrar abas fechadas não mudou a barra" >&2
    exit 1
  fi
done
echo "164 telas em $T"
