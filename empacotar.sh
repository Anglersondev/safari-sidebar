#!/bin/zsh
# Monta build/Beira-Installer.dmg: um item só, o próprio app. Aberto fora de Aplicativos, ele se instala.
set -euo pipefail
cd "${0:A:h}"
SAIDA="${BEIRA_SAIDA:-build}"
BEIRA_SEM_ASSINAR=1 ./build.sh >/dev/null
P=$(mktemp -d)/Beira
mkdir -p "$P"
ditto "$SAIDA/Beira.app" "$P/Install Beira.app"
rm -f "$SAIDA/Beira-Installer.dmg"
hdiutil create -volname "Beira" -srcfolder "$P" -ov -format UDZO "$SAIDA/Beira-Installer.dmg" >/dev/null
rm -rf "${P:h}"
echo "Pronto: ${SAIDA:A}/Beira-Installer.dmg ($(du -sh "$SAIDA/Beira-Installer.dmg" | cut -f1))"
