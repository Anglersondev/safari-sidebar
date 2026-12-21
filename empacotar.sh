#!/bin/zsh
# Monta build/Beira-Instalador.dmg: o app, o instalador, o desinstalador e o LEIA-ME (e README em inglês).
set -euo pipefail
cd "${0:A:h}"
SAIDA="${BEIRA_SAIDA:-build}"
BEIRA_SEM_ASSINAR=1 ./build.sh >/dev/null
P=$(mktemp -d)/Beira
mkdir -p "$P"
ditto "$SAIDA/Beira.app" "$P/Beira.app"
cp "instalador/Instalar Beira.command" "instalador/Desinstalar Beira.command" instalador/LEIA-ME.txt instalador/README.txt "$P/"
chmod +x "$P/"*.command
rm -f "$SAIDA/Beira-Instalador.dmg"
hdiutil create -volname "Beira" -srcfolder "$P" -ov -format UDZO "$SAIDA/Beira-Instalador.dmg" >/dev/null
rm -rf "${P:h}"
echo "Pronto: ${SAIDA:A}/Beira-Instalador.dmg ($(du -sh "$SAIDA/Beira-Instalador.dmg" | cut -f1))"
