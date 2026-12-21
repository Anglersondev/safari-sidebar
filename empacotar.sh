#!/bin/zsh
# Monta build/Beira-Installer.dmg: o app, o instalador, o desinstalador e o README (e LEIA-ME em português).
set -euo pipefail
cd "${0:A:h}"
SAIDA="${BEIRA_SAIDA:-build}"
BEIRA_SEM_ASSINAR=1 ./build.sh >/dev/null
P=$(mktemp -d)/Beira
mkdir -p "$P"
ditto "$SAIDA/Beira.app" "$P/Beira.app"
cp "instalador/Install Beira.command" "instalador/Uninstall Beira.command" instalador/README.txt instalador/LEIA-ME.txt "$P/"
chmod +x "$P/"*.command
rm -f "$SAIDA/Beira-Installer.dmg"
hdiutil create -volname "Beira" -srcfolder "$P" -ov -format UDZO "$SAIDA/Beira-Installer.dmg" >/dev/null
rm -rf "${P:h}"
echo "Pronto: ${SAIDA:A}/Beira-Installer.dmg ($(du -sh "$SAIDA/Beira-Installer.dmg" | cut -f1))"
