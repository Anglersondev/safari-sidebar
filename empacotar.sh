#!/bin/zsh
# Monta build/Safari-Sidebar-Installer.dmg: um item só, o próprio app. Aberto fora de Aplicativos, ele se instala.
set -euo pipefail
cd "${0:A:h}"
SAIDA="${BEIRA_SAIDA:-build}"
BEIRA_SEM_ASSINAR=1 ./build.sh >/dev/null
P=$(mktemp -d)/dmg
mkdir -p "$P"
ditto "$SAIDA/Safari Sidebar.app" "$P/Install Safari Sidebar.app"
rm -f "$SAIDA/Safari-Sidebar-Installer.dmg"
hdiutil create -volname "Safari Sidebar" -srcfolder "$P" -ov -format UDZO "$SAIDA/Safari-Sidebar-Installer.dmg" >/dev/null
rm -rf "${P:h}"
echo "Pronto: ${SAIDA:A}/Safari-Sidebar-Installer.dmg ($(du -sh "$SAIDA/Safari-Sidebar-Installer.dmg" | cut -f1))"
