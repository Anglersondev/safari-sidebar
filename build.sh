#!/bin/zsh
# Compila em release e monta "build/Safari Sidebar.app" (Beira é o nome interno do projeto).
# BEIRA_SAIDA muda a pasta de saída; BEIRA_SEM_ASSINAR=1 deixa só a assinatura ad-hoc.
set -euo pipefail
cd "${0:A:h}"
swift build -c release --arch arm64 --arch x86_64
BIN=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Beira
APP="${BEIRA_SAIDA:-build}/Safari Sidebar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Safari Sidebar"
strip -x "$APP/Contents/MacOS/Safari Sidebar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[[ -f Resources/AppIcon.icns ]] || swift scripts/make-icon.swift Resources
cp Resources/AppIcon.icns Resources/emojis.txt "$APP/Contents/Resources/"
cp instalador/instalar.sh "$APP/Contents/Resources/"
python3 idiomas/conferir.py
python3 idiomas/gerar.py "$APP/Contents/Resources"
# Com a assinatura local do instalador (se já existir), o Mac mantém as permissões entre versões.
if [[ -z "${BEIRA_SEM_ASSINAR:-}" && -f "$HOME/Library/Application Support/Safari Sidebar/assinatura/safari-sidebar.keychain-db" ]]; then
  instalador/instalar.sh --so-assinar "$APP"
else
  codesign --force --sign - --options runtime --entitlements Resources/Beira.entitlements "$APP"
fi
echo "Pronto: ${APP:A} ($(du -sh "$APP" | cut -f1))"
